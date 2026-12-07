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
-- Pendatang yang BUKAN dari room dipulangkan ke place lobby. Dua keadaan yang
-- memicunya, dan dua-duanya milik server, bukan milik pemain: server ini bukan
-- server privat (`game.PrivateServerId` kosong, artinya dia sampai lewat link
-- langsung atau join teman), atau match di sini sudah selesai. Pemeriksaannya
-- sengaja tidak menyentuh muatan teleport pemain sama sekali, supaya tidak ada
-- satu pun cara bagi pemain yang datang lewat alur yang benar untuk tersaring
-- -- termasuk saat dia rejoin setelah koneksinya putus.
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

-- Apakah server ini server privat yang dipesan sebuah room.
--
-- `game.PrivateServerId` diisi Roblox untuk server yang lahir dari
-- `ReserveServer`, dan KOSONG untuk server publik biasa. Itu yang membedakan
-- "server milik room" dari "server arena yang didatangi orang lewat jalan
-- lain" -- link langsung ke place arena, join teman, atau sisa server lama.
--
-- Pemeriksaannya sengaja di SERVER, bukan di pemain, dan itu inti
-- rancangannya: pemain yang datang lewat alur yang benar SELALU mendarat di
-- server privat, jadi dia tidak akan pernah bisa tersaring di sini -- apa pun
-- yang terjadi pada muatan teleportnya, dan termasuk saat dia rejoin setelah
-- koneksinya putus (rejoin tidak membawa muatan lagi, tapi server-nya tetap
-- server privat yang sama).
--
-- Kalau sebaliknya yang dipakai -- memeriksa muatan tiap pemain -- satu bug
-- kecil di pembacaan muatan akan memulangkan SEMUA ORANG, termasuk yang
-- datangnya benar, dan game-nya tidak bisa dimainkan sama sekali.
local isRoomServer = game.PrivateServerId ~= ""

-- Penjaga supaya kepulangan cuma dijalankan SEKALI.
--
-- Tanpa dia, cabang `Ended` di `tick` memanggil `returnToLobbyPlace()` tiap
-- 0,2 detik selamanya: timer sudah 0, dikurangi delta jadi negatif, dan
-- `timer <= 0` benar lagi di tiap putaran. Yang terlihat di Output warn
-- teleport gagal yang berulang tanpa henti; yang terjadi di belakangnya
-- TeleportAsync dipanggil lima kali per detik untuk pemain yang sama.
local returnedHome = false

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
-- Baca muatan teleport yang dibawa pemain. TIDAK yield, jadi aman dipanggil
-- di dalam handler `PlayerAdded` sebelum keputusan apa pun diambil soal dia.
--
-- Dipisah dari penerapannya di bawah justru karena itu: keputusan "dia boleh
-- di sini atau harus dipulangkan" harus diambil SEKARANG, sementara penerapan
-- senjatanya menunggu data pemain selesai dimuat dari DataStore.
local function readPayload(player: Player): RoomRules.TeleportPayload?
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return nil
	end
	return RoomRules.readTeleportPayload((joinData :: any).TeleportData)
end

local function applyTeleportPayload(player: Player, payload: RoomRules.TeleportPayload)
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

-- Pulangkan SATU pemain ke place lobby.
--
-- Dipakai untuk pendatang yang tidak punya urusan di server ini: dia sampai ke
-- place arena lewat link langsung, lewat join teman, atau ke server sisa yang
-- match-nya sudah selesai. Tanpa ini dia berdiri di arena tanpa room, tanpa
-- kesulitan yang dipilih siapa pun, dan -- kalau match sudah selesai -- tanpa
-- satu pun kejadian yang akan terjadi lagi di server itu.
--
-- Mengembalikan `false` kalau dia TIDAK BISA dipulangkan, dan pemanggil di
-- bawah memperlakukan itu sebagai "biarkan dia main". Itu bukan kelonggaran
-- melainkan satu-satunya pilihan yang masuk akal saat `LOBBY_PLACE_ID` belum
-- diisi: memulangkan yang gagal akan mengurung dia di arena kosong, sementara
-- membiarkannya setidaknya memberi dia game yang bisa dimainkan.
local function sendHome(player: Player, reason: string): boolean
	if Config.LOBBY_PLACE_ID <= 0 then
		warn(
			string.format(
				"[MatchService] %s mendarat tanpa room (%s) tapi LOBBY_PLACE_ID belum diisi, "
					.. "dia dibiarkan main di sini",
				player.Name,
				reason
			)
		)
		return false
	end

	local ok, err = pcall(function()
		-- `TeleportAsync` dengan daftar berisi satu orang, bukan `Teleport`
		-- yang lama: satu API untuk semua kepulangan di file ini, dan yang ini
		-- yang punya penanganan error yang benar.
		TeleportService:TeleportAsync(Config.LOBBY_PLACE_ID, { player })
	end)
	if not ok then
		warn(string.format("[MatchService] gagal memulangkan %s: %s", player.Name, tostring(err)))
		return false
	end

	print(string.format("[MatchService] %s dipulangkan ke lobby (%s)", player.Name, reason))
	return true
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

	-- Core diisi penuh setiap wave baru dimulai.
	--
	-- Kenapa `heal` dan bukan `reset`: `reset` juga membersihkan flag
	-- `destroyed`, dan Core yang sudah hancur berarti match sudah kalah --
	-- menghidupkannya kembali dari sini akan membatalkan kekalahan yang sudah
	-- diumumkan. `heal` menolak Core yang hancur, jadi jalur itu tertutup
	-- sendiri.
	--
	-- HUD tidak perlu diberi tahu secara khusus: `broadcast()` di ticker
	-- mengirim `coreHp` tiap 0,2 detik, jadi bar Core ikut naik sendiri.
	--
	-- Jumlahnya `getMaxHp()` dan bukan selisihnya: `heal` menjepit ke maxHp,
	-- jadi satu angka ini sudah berarti "penuh" tanpa perlu dihitung dulu --
	-- dan tidak ada celah untuk salah hitung kalau maxHp suatu hari berubah
	-- di tengah match.
	--
	-- Di wave 1 ini tidak melakukan apa-apa: `beginMatch` baru saja memanggil
	-- `reset`. Dibiarkan tetap dipanggil supaya aturannya satu baris di satu
	-- tempat, bukan satu baris plus satu pengecualian.
	CoreService.heal(CoreService.getMaxHp())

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
		-- Hitung mundur DITAHAN selama belum ada satu pun pemain.
		--
		-- Tanpa penahan ini, server arena yang baru naik tapi belum kedatangan
		-- siapa pun tetap menghabiskan 20 detiknya, lalu menjalankan wave 1,
		-- lalu seluruh match, sendirian: musuh berjalan, Core hancur, dan
		-- `abandonMatch` tidak pernah menyelamatkannya karena syaratnya
		-- `participantCount > 0` sementara tidak ada peserta sama sekali.
		-- Server itu berakhir di `Ended` selamanya, dan siapa pun yang masuk
		-- belakangan mendarat di match yang sudah usai.
		--
		-- Ditahan, bukan di-reset: pemain pertama yang mendarat mendapat 20
		-- detik penuh, dan yang menyusul beberapa detik kemudian ikut sisa
		-- waktu yang sama -- persis yang dimaksud fase ini.
		if #Players:GetPlayers() == 0 then
			return
		end

		-- Tidak ada syarat lain yang bisa membatalkan fase ini, dan itu
		-- disengaja. Dulu `Loadout` dan `Countdown` dibatalkan kalau ada yang
		-- mencabut Ready; di sini tidak ada Ready untuk dicabut, karena semua
		-- orang sudah menyatakan siap sebelum berangkat.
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
		if returnedHome then
			return
		end
		timer -= delta
		if timer <= 0 then
			timer = 0
			returnedHome = true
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

		-- Dua keadaan yang membuat pemain ini TIDAK punya urusan di sini, dan
		-- dua-duanya milik SERVER, bukan milik dia:
		--
		--   1. server ini bukan server privat milik room mana pun -- dia
		--      sampai lewat link langsung ke place arena atau lewat join
		--      teman, dan tidak ada room yang pernah memberangkatkannya;
		--   2. match di server ini sudah selesai -- yang tersisa cuma layar
		--      hasil milik orang lain, dan tidak akan ada kejadian apa pun
		--      lagi di sini.
		--
		-- Peserta yang rejoin ke match yang MASIH BERJALAN tidak kena
		-- dua-duanya: server-nya tetap server privat, dan state-nya belum
		-- `Ended`.
		if not isRoomServer or state == "Ended" then
			local reason = if not isRoomServer
				then "server arena publik, bukan milik room"
				else "match di server ini sudah selesai"
			if sendHome(player, reason) then
				return
			end
			-- `sendHome` gagal -- `LOBBY_PLACE_ID` belum diisi, atau teleport
			-- ditolak. Dia dibiarkan main di sini daripada dikurung di arena
			-- yang tidak bisa dia tinggalkan. Jalur inilah yang juga dipakai
			-- saat menguji place arena sendirian di Studio.
		end

		-- Siapa pun yang mendarat di server privat ini adalah peserta. Tidak
		-- ada penonton: satu-satunya cara sampai ke sini lewat alur yang benar
		-- adalah ikut room yang berangkat bersama.
		--
		-- Kecuali setelah match selesai. Pemain yang masuk saat layar hasil
		-- sudah tampil tidak didaftarkan, supaya dia tidak ikut dihitung
		-- sebagai peserta yang berhak atas reward match yang tidak dia mainkan.
		if state ~= "Ended" then
			enroll(player)
		end

		-- Muatan teleport dibaca SEKARANG (tidak yield), tapi diterapkan di
		-- thread terpisah: `applyTeleportPayload` memanggil
		-- `PlayerDataService.waitFor` yang YIELD, dan menahannya di sini akan
		-- menunda `broadcast()` di bawah untuk pemain itu -- HUD-nya kosong
		-- selama datanya dimuat.
		--
		-- Muatan yang tidak terbaca TIDAK memulangkan siapa pun. Dia cuma
		-- berarti pemain ini memakai senjata yang tersimpan di datanya dan
		-- kesulitan yang sudah dikunci pemain lain -- degradasi yang halus,
		-- bukan pintu yang ditutup.
		local payload = readPayload(player)
		if payload ~= nil then
			task.spawn(applyTeleportPayload, player, payload)
		end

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
	-- Jenis server disebut di Output sejak baris pertama. Tanpa ini, "kenapa
	-- saya dilempar balik ke lobby" dan "kenapa match-nya tidak mulai" cuma
	-- bisa ditebak; dengan ini dua-duanya terjawab sebelum pertanyaannya
	-- sempat muncul.
	if isRoomServer then
		print(string.format("[MatchService] server privat room (%s)", game.PrivateServerId))
	else
		warn(
			"[MatchService] server arena PUBLIK, bukan milik room. Pemain yang mendarat di sini "
				.. "dipulangkan ke lobby. Pastikan place LOBBY yang jadi start place universe-nya."
		)
	end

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
