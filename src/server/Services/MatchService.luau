--!strict
-- MatchService.luau — state machine match (docs/DEVELOPMENT_PLAN.md bagian 3.3).
--
--   Warmup (20 dtk) -> WaveActive <-> Intermission (20 dtk) -> Ended -> balik ke lobby
--                                          |
--                                          +-> Ended (core HP 0)
--
-- Server ini adalah SERVER PRIVAT yang dipesan satu room. Semua yang ada di
-- sini sudah memilih senjata dan sudah menekan siap di place lobby, lalu
-- di-teleport bersama-sama. Itu yang menghapus tiga fase lama sekaligus:
--
--   * `Lobby` -- tidak ada lagi lobby di place ini. Server ini lahir untuk
--     satu match dan mati setelahnya.
--   * `Loadout` -- senjata sudah dipilih sebelum berangkat. Pilihannya ikut
--     dalam muatan teleport, dibaca di `applyTeleportPayload` di bawah.
--   * `Countdown` -- `Warmup` sudah jadi satu-satunya jeda sebelum wave 1,
--     dan dua layar tunggu berurutan cuma membuat orang mengira game-nya
--     macet.
--
-- `Warmup` BUKAN sekadar nama baru untuk `Countdown`. Dia ada karena teleport
-- tidak menurunkan semua orang bersamaan: pemain terakhir bisa mendarat
-- beberapa detik setelah yang pertama, dan dia tetap butuh waktu melihat
-- arenanya. Panjangnya dipegang `RoomRules.WARMUP_SECONDS` supaya place lobby
-- bisa menampilkan angka yang SAMA sebelum pemain berangkat.
--
-- Loadout tetap TERKUNCI selama match, sama seperti dulu, tapi sekarang itu
-- gratis: tidak ada satu pun remote di place ini yang bisa menggantinya.
--
-- Service ini memegang state, nomor wave, kesulitan yang dikunci, dan
-- `participants`. Service lain TIDAK BOLEH mengubah state langsung; mereka
-- memanggil fungsi di sini (`onWaveCleared`, `requestReady`, ...) atau
-- mendengarkan `onStateChanged`. Itu bukan sekadar gaya: kalau WaveService dan
-- BossService sama-sama boleh men-set state, dua transisi bisa terjadi pada
-- frame yang sama dan tidak ada satu tempat pun untuk membaca urutannya.
--
-- Arah require-nya satu arah ke bawah: MatchService me-require CoreService dan
-- EnemyService, dan tidak pernah sebaliknya. Yang butuh memberi tahu
-- MatchService memanggil fungsinya; yang butuh diberi tahu mendengarkan
-- sinyalnya. Tidak ada lingkaran require.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage.Shared
local Balance = require(Shared.Modules.Balance)
local Config = require(Shared.Config)
local Difficulties = require(Shared.Modules.Difficulties)
local ProgressionRules = require(Shared.Modules.ProgressionRules)
local Remotes = require(Shared.Remotes)
local RoomRules = require(Shared.Modules.RoomRules)
local Signal = require(Shared.Modules.Signal)
local Types = require(Shared.Modules.Types)
local Waves = require(Shared.Modules.Waves)
local Weapons = require(Shared.Modules.Weapons)

local CoreService = require(script.Parent.CoreService)
local EnemyService = require(script.Parent.EnemyService)
local MapService = require(script.Parent.MapService)
local PlayerDataService = require(script.Parent.Parent.Common.PlayerDataService)

local MatchService = {}

export type State = "Warmup" | "WaveActive" | "Intermission" | "Ended"

-- Angkanya milik `RoomRules`, bukan file ini, dan itu bukan kerapian: place
-- lobby menampilkan "match mulai 20 detik setelah mendarat" sebelum pemain
-- menekan berangkat, dan dua angka yang ditulis di dua tempat akan berbeda
-- pada hari seseorang mengubah salah satunya.
MatchService.WARMUP_SECONDS = RoomRules.WARMUP_SECONDS
MatchService.INTERMISSION_SECONDS = 20
MatchService.ENDED_SECONDS = 10

-- (state baru, state lama). Dipakai WaveService, ShopService, EnemyService.
MatchService.onStateChanged = Signal.new() :: Signal.Signal<State, State>
-- Wave berikutnya siap dijalankan: (nomor wave).
MatchService.onWaveStarted = Signal.new() :: Signal.Signal<number>
-- (cash untuk TIAP peserta, nomor wave). Ditembakkan saat sebuah wave
-- selesai, termasuk wave terakhir.
--
-- Sinyal, bukan panggilan langsung ke ShopService: ShopService sudah
-- me-require MatchService untuk `getState()`, jadi arah sebaliknya akan jadi
-- lingkaran require -- hal yang dilarang eksplisit di header file ini. Jadi
-- MatchService tidak perlu tahu siapa yang memiliki kolam koin, dan yang
-- memiliki kolamnya tidak perlu tahu kapan wave selesai.
MatchService.onWaveReward = Signal.new() :: Signal.Signal<number, number>
-- Match selesai: (menang, wave yang dicapai, id kesulitan, daftar UserId peserta).
MatchService.onMatchEnded = Signal.new() :: Signal.Signal<boolean, number, string, { number }>

local state: State = "Warmup"
local wave = 0
local timer = MatchService.WARMUP_SECONDS

-- `participants` memakai UserId, BUKAN objek Player: objek Player hilang saat
-- pemain disconnect, jadi set yang berisi objek tidak bisa lagi dipakai untuk
-- mengenali pemain yang rejoin (bagian 3.3).
local participants: { [number]: boolean } = {}
local participantCount = 0

-- Kesulitan datang dari muatan teleport, dan dikunci oleh pemain PERTAMA yang
-- membawa muatan sah. Sesudah itu muatan pemain lain tidak lagi mengubahnya.
--
-- Kenapa yang pertama, bukan host: host bisa saja belum mendarat saat pemain
-- lain sudah di sini, dan menunggu dia berarti wave 1 bisa jalan dengan
-- kesulitan default kalau koneksinya lambat. Semua anggota room membawa
-- muatan yang SAMA (`RoomRules.buildTeleportPayload` membuatnya sekali untuk
-- seluruh room), jadi siapa pun yang sampai duluan membawa jawaban yang sama.
local difficultyId = "normal"
local difficultyLocked = false

local started = false
local ticker: thread? = nil

local function getDifficulty(): Types.DifficultyDef
	return Difficulties[difficultyId] or Difficulties.normal
end

local function broadcast()
	Remotes.Events.MatchState:FireAllClients({
		state = state,
		wave = wave,
		timer = math.max(0, timer),
		coreHp = CoreService.getHp(),
		coreMaxHp = CoreService.getMaxHp(),
	})
end

local function participantList(): { number }
	local list: { number } = {}
	for userId in participants do
		table.insert(list, userId)
	end
	table.sort(list)
	return list
end

local function clearParticipants()
	participants = {}
	participantCount = 0
end

-- Pemain yang sedang terhubung DAN termasuk peserta match. Beda dari
-- participantCount, yang tetap menghitung peserta yang sedang disconnect.
local function connectedParticipants(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if participants[player.UserId] then
			count += 1
		end
	end
	return count
end

local function setState(next: State)
	if state == next then
		return
	end
	local previous: State = state
	state = next
	MatchService.onStateChanged:Fire(next, previous)
	broadcast()
end

local function spawnPoint(): Vector3?
	local arena = MapService.getArena()
	if arena ~= nil and arena.playerSpawn ~= nil then
		return arena.playerSpawn.Position + Vector3.new(0, 5, 0)
	end
	return nil
end

local function lobbyPoint(): Vector3?
	local lobby = MapService.getLobby()
	if lobby ~= nil and lobby.spawn ~= nil then
		return lobby.spawn.Position + Vector3.new(0, 5, 0)
	end
	return nil
end

-- Tempatkan karakter di arena.
--
-- Cabang "ditahan di lobby" yang dulu ada di sini SUDAH TIDAK BERLAKU: place
-- ini server privat milik satu room, jadi tidak ada pemain yang bukan peserta
-- dan tidak ada lobby untuk menahannya. Titik lobby tetap dipakai sebagai
-- CADANGAN kalau arena gagal dibangun -- lebih baik berdiri di petak kosong
-- daripada jatuh tanpa henti.
function MatchService.placeCharacter(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	if character:FindFirstChild("HumanoidRootPart") == nil then
		if character:WaitForChild("HumanoidRootPart", 5) == nil then
			return
		end
	end

	local target = spawnPoint() or lobbyPoint()
	if target ~= nil then
		character:PivotTo(CFrame.new(target))
	end
end

-- Terapkan muatan teleport yang dibawa satu pemain.
--
-- Dipanggil per pemain yang masuk, bukan sekali untuk server, karena tiap
-- pemain datang dengan muatannya sendiri dan datangnya tidak bersamaan.
--
-- Senjata TETAP DIVALIDASI di sini walaupun muatannya dibuat server kita
-- sendiri. Bukan karena curiga pada server lobby, melainkan karena pemain bisa
-- sampai ke place ini lewat jalan yang tidak lewat sana sama sekali: link
-- langsung, rejoin ke server yang reservasinya sudah basi, atau muatan yang
-- dibuat untuk match lain. Yang tidak lolos jatuh ke senjata yang tersimpan di
-- datanya -- diam-diam dan tanpa menghalangi dia bermain, karena di titik ini
-- dia sudah berdiri di arena dan tidak punya layar lain untuk dikirimi pesan.
local function applyTeleportPayload(player: Player)
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return
	end

	local payload = RoomRules.readTeleportPayload((joinData :: any).TeleportData)
	if payload == nil then
		return
	end

	if not difficultyLocked and Difficulties[payload.difficultyId] ~= nil then
		difficultyId = payload.difficultyId
		difficultyLocked = true
		print(string.format("[MatchService] room %s, kesulitan %s", payload.roomCode, difficultyId))
	end

	local weaponId = payload.loadout[tostring(player.UserId)]
	if weaponId == nil then
		return
	end

	-- `waitFor`, bukan `get`: data pemain dimuat lewat DataStore yang yield,
	-- dan pemain yang baru teleport hampir selalu sampai di sini lebih dulu.
	local data = PlayerDataService.waitFor(player)
	if data == nil then
		return
	end

	-- Pintu yang sama dengan yang dipakai CombatService saat menghitung
	-- damage. Senjata yang lolos di sini dijamin tidak jatuh ke starter nanti.
	local owned = ProgressionRules.ownedWeapons(data, Weapons, Config.DEV_ALL_WEAPONS)
	if Weapons[weaponId] == nil or owned[weaponId] == nil then
		warn(
			string.format(
				"[MatchService] %s membawa senjata %s yang tidak dia miliki, dipakai senjata tersimpannya",
				player.Name,
				tostring(weaponId)
			)
		)
		return
	end

	PlayerDataService.update(player, function(d)
		d.equippedWeapon = weaponId
	end)
end

-- Pemain ini ikut match. Dipanggil saat dia masuk, bukan saat Warmup habis:
-- teleport menurunkan orang satu per satu, dan `beginMatch` yang dulu menyapu
-- `Players:GetPlayers()` sekali akan melewatkan siapa pun yang mendarat
-- setelahnya.
local function enroll(player: Player)
	if participants[player.UserId] then
		return
	end
	participants[player.UserId] = true
	participantCount += 1
end

local function beginMatch()
	-- `clearParticipants()` yang dulu ada di sini DIBUANG: peserta sudah
	-- didaftarkan satu per satu saat mereka mendarat (`enroll`), dan menyapu
	-- ulang di sini akan menghapus siapa pun yang teleportnya masih di jalan.
	for _, player in Players:GetPlayers() do
		enroll(player)
	end

	CoreService.reset()
	EnemyService.clearAll()
	wave = 0

	for _, player in Players:GetPlayers() do
		MatchService.placeCharacter(player)
	end
end

local function startNextWave()
	wave += 1
	EnemyService.setContext(wave, getDifficulty(), math.max(1, participantCount))
	setState("WaveActive")
	MatchService.onWaveStarted:Fire(wave)
end

local function endMatch(won: boolean)
	local reached = math.max(1, wave)
	local list = participantList()

	EnemyService.setRunning(false)
	EnemyService.clearAll()

	timer = MatchService.ENDED_SECONDS
	setState("Ended")
	MatchService.onMatchEnded:Fire(won, reached, difficultyId, list)

	print(
		string.format(
			"[MatchService] match selesai: %s di wave %d (%s), %d peserta",
			if won then "menang" else "kalah",
			reached,
			difficultyId,
			#list
		)
	)
end

-- Pulang ke place lobby.
--
-- Server ini tidak punya state `Lobby` untuk dituju: dia server privat milik
-- satu room, dan sesudah layar hasil tidak ada lagi yang bisa dilakukan di
-- sini. Jadi yang terjadi bukan reset melainkan teleport balik, dan server ini
-- ditinggal kosong sampai Roblox menutupnya sendiri.
--
-- Gagal teleport TIDAK dibiarkan diam. Pemain yang gagal akan berdiri di arena
-- kosong tanpa tahu kenapa, jadi dia diberi tahu lewat `ActionResult` -- jalur
-- yang sudah ada dan sudah ditampilkan client.
local function returnToLobbyPlace()
	-- participants baru dikosongkan di sini, bukan saat Ended: RewardService
	-- dan layar hasil masih membutuhkannya selama state Ended (bagian 3.3).
	clearParticipants()
	EnemyService.setRunning(false)
	EnemyService.clearAll()

	local players = Players:GetPlayers()
	if #players == 0 then
		return
	end

	if Config.LOBBY_PLACE_ID <= 0 then
		warn(
			"[MatchService] Config.LOBBY_PLACE_ID belum diisi, pemain tidak bisa dipulangkan. "
				.. "Isi ID place lobby sesudah publish (lihat src/shared/Config.luau)."
		)
		return
	end

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.LOBBY_PLACE_ID, players)
	end)
	if not ok then
		warn(string.format("[MatchService] teleport pulang gagal: %s", tostring(err)))
		for _, player in players do
			Remotes.Events.ActionResult:FireClient(player, {
				action = "ReturnToLobby",
				ok = false,
				reason = "Gagal kembali ke lobby. Keluar lalu masuk lagi dari menu utama.",
			})
		end
	end
end

-- Semua peserta keluar di tengah match. Tanpa pembatalan, server nyangkut di
-- WaveActive tanpa pemain, musuh terus berjalan, dan Core akhirnya hancur
-- tanpa ada yang menontonnya -- lalu match "selesai kalah" untuk peserta yang
-- sudah tidak ada.
--
-- Pembatalan BUKAN kekalahan: `onMatchEnded` tidak ditembakkan, jadi tidak ada
-- reward yang dihitung di sini. Reward peserta yang keluar sudah dibayar satu
-- per satu saat dia keluar (lihat RewardService dan bagian 3.3).
--
-- Yang berubah sejak alurnya dipecah dua place: tidak ada lagi `Lobby` untuk
-- dituju. Server privat yang sudah ditinggal semua orang tidak punya guna, dan
-- Roblox menutupnya sendiri begitu pemain terakhir pergi. Jadi yang dilakukan
-- di sini cuma membereskan supaya musuh tidak terus berjalan di server yang
-- sedang menunggu ditutup.
local function abandonMatch()
	warn("[MatchService] semua peserta keluar, match dibatalkan")
	wave = 0
	timer = 0
	clearParticipants()
	EnemyService.setRunning(false)
	EnemyService.clearAll()
	setState("Ended")
end

local function tick(delta: number)
	if state == "Warmup" then
		-- Tidak ada syarat yang bisa membatalkan fase ini, dan itu disengaja.
		-- Dulu `Loadout` dan `Countdown` dibatalkan kalau ada yang mencabut
		-- Ready; di sini tidak ada Ready untuk dicabut, karena semua orang
		-- sudah menyatakan siap sebelum berangkat. Satu-satunya jalan keluar
		-- adalah pergi dari server.
		timer -= delta
		if timer <= 0 then
			timer = 0
			beginMatch()
			startNextWave()
		end
	elseif state == "Intermission" then
		if participantCount > 0 and connectedParticipants() == 0 then
			abandonMatch()
			return
		end
		timer -= delta
		if timer <= 0 then
			timer = 0
			startNextWave()
		end
	elseif state == "WaveActive" then
		if participantCount > 0 and connectedParticipants() == 0 then
			abandonMatch()
			return
		end
	elseif state == "Ended" then
		timer -= delta
		if timer <= 0 then
			timer = 0
			returnToLobbyPlace()
		end
	end
end

-- --------------------------------------------------------------------------
-- API untuk service lain
-- --------------------------------------------------------------------------

function MatchService.getState(): State
	return state
end

function MatchService.getWave(): number
	return wave
end

function MatchService.getTimer(): number
	return math.max(0, timer)
end

function MatchService.getDifficultyId(): string
	return difficultyId
end

function MatchService.getDifficulty(): Types.DifficultyDef
	return getDifficulty()
end

function MatchService.getParticipants(): { number }
	return participantList()
end

function MatchService.getParticipantCount(): number
	return participantCount
end

function MatchService.isParticipant(player: Player): boolean
	return participants[player.UserId] == true
end

-- Gerbang untuk CombatService (bagian 3.6: `Attack` hanya saat state
-- `WaveActive` dan pemain ada di `participants`).
function MatchService.canAttack(player: Player): boolean
	return state == "WaveActive"
		and participants[player.UserId] == true
		and not CoreService.isDestroyed()
end

-- Dipanggil WaveService saat semua musuh wave ini habis. Satu-satunya cara
-- service lain memindahkan state.
function MatchService.onWaveCleared()
	if state ~= "WaveActive" then
		return
	end

	-- Hadiah diberikan SEBELUM pengecekan wave terakhir, dan urutannya bukan
	-- selera. Cabang di bawah memanggil endMatch(true) lalu `return`, jadi
	-- hadiah yang ditaruh sesudahnya tidak akan pernah diberikan untuk wave
	-- terakhir -- justru hadiah terbesar di seluruh match (wave boss, x2).
	--
	-- Wave boss dikenali dari `Waves`, bukan dari daftar nomor wave di sini:
	-- menambah boss baru nanti cukup mengisi `bossId` di komposisi wave-nya.
	local def = Waves.get(wave)
	local isBossWave = def ~= nil and def.bossId ~= nil
	-- Angkanya PER PEMAIN sekarang, bukan satu kolam yang dibagi: jumlah
	-- peserta tidak lagi ikut menghitung, dan yang menerimanya ShopService
	-- membayarkannya ke tiap peserta.
	MatchService.onWaveReward:Fire(Balance.waveCash(wave, isBossWave), wave)

	if wave >= Waves.LAST_WAVE then
		endMatch(true)
		return
	end

	EnemyService.setRunning(false)
	timer = MatchService.INTERMISSION_SECONDS
	setState("Intermission")
end

-- --------------------------------------------------------------------------
-- Remote
-- --------------------------------------------------------------------------
--
-- KOSONG, dan itu hasil yang disengaja. Dulu di sini ada `SetReady` dan
-- `SelectLoadout`, dua-duanya remote C -> S yang harus divalidasi, di-rate
-- limit, dan dijaga supaya tidak bisa dipanggil di state yang salah.
--
-- Keduanya pindah ke place lobby bersama layarnya. Yang tertinggal di place
-- ini nol remote C -> S milik MatchService -- jadi nol permukaan serang: tidak
-- ada satu pun cara bagi client untuk menggeser state match, mengganti
-- senjata, atau mengubah kesulitan setelah dia mendarat di arena. Kunci
-- loadout yang dulu ditegakkan `MatchRules.canSelectLoadout` sekarang
-- ditegakkan oleh ketiadaan jalurnya.

function MatchService.start()
	if started then
		return
	end
	started = true

	-- Kalah: Core hancur. Satu-satunya jalan ke Ended selain menang di wave
	-- terakhir.
	CoreService.onDestroyed:Connect(function()
		if state == "WaveActive" or state == "Intermission" then
			endMatch(false)
		end
	end)

	-- Pemain sekarang benar-benar bisa mati, jadi waktu respawn jadi angka
	-- gameplay dan bukan lagi detail yang tidak pernah terpakai. Disetel sekali
	-- di sini, bukan per pemain: ini properti layanan, dan menyetelnya di
	-- CharacterAdded berarti menyetelnya ulang puluhan kali tanpa guna.
	Players.RespawnTime = Balance.RESPAWN_SECONDS

	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			MatchService.placeCharacter(player)
		end)
		if player.Character ~= nil then
			MatchService.placeCharacter(player)
		end

		-- Siapa pun yang mendarat di server privat ini adalah peserta. Tidak
		-- ada penonton: satu-satunya cara sampai ke sini adalah ikut room yang
		-- berangkat bersama.
		--
		-- Kecuali setelah match selesai. Pemain yang masuk saat layar hasil
		-- sudah tampil tidak didaftarkan, supaya dia tidak ikut dihitung
		-- sebagai peserta yang berhak atas reward match yang tidak dia mainkan.
		if state ~= "Ended" then
			enroll(player)
		end

		-- Muatan teleport dibaca di thread terpisah: `applyTeleportPayload`
		-- memanggil `PlayerDataService.waitFor` yang YIELD, dan menahannya di
		-- sini akan menunda `broadcast()` di bawah untuk pemain itu -- HUD-nya
		-- kosong selama datanya dimuat.
		task.spawn(applyTeleportPayload, player)

		broadcast()
	end

	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	-- `participants` sengaja TIDAK dihapus saat pemain keluar: peserta yang
	-- disconnect boleh rejoin dan melanjutkan (bagian 3.3), jadi UserId-nya
	-- harus tetap ada sampai match selesai. Tidak ada lagi yang perlu
	-- dibereskan di sini sejak `ready` dan `selectedDifficulty` hilang bersama
	-- remote-nya, jadi handler-nya pun tidak lagi dipasang.

	-- Satu loop, bukan satu task per state. State machine yang tiap
	-- transisinya memulai task.delay sendiri akan punya beberapa timer hidup
	-- bersamaan setelah satu transisi dibatalkan, dan yang lama tetap menyala.
	ticker = task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.2)
			local now = os.clock()
			local delta = now - last
			last = now
			tick(delta)
			broadcast()
		end
	end)

	broadcast()
	print(
		string.format(
			"[MatchService] siap, %d wave, warmup %ds, intermission %ds",
			Config.LAST_WAVE,
			MatchService.WARMUP_SECONDS,
			MatchService.INTERMISSION_SECONDS
		)
	)
end

function MatchService.stop()
	local thread = ticker
	if thread ~= nil then
		task.cancel(thread)
		ticker = nil
	end
	started = false
end

return MatchService
