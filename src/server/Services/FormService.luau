--!strict
-- FormService.luau — lima pilihan stat, dan bentuk senjata yang lahir darinya.
--
-- Aturannya ada di `FormRules` sebagai fungsi murni yang bisa dites; di sini
-- cuma waktunya, pembukuannya, dan penerapannya ke tubuh pemain.
--
-- JADWALNYA
--
--   Warmup          pilihan 1
--   jeda sesudah 1  pilihan 2
--   jeda sesudah 2  pilihan 3
--   jeda sesudah 3  pilihan 4
--   jeda sesudah 4  pilihan 5, lalu bentuk senjatanya terkunci
--   jeda 5 s/d 9    hadiah merata, tanpa pilihan
--
-- Nomor wave selama Intermission masih nomor wave yang BARU SAJA selesai, dan
-- itu yang dipakai di sini. Jadi "jeda sesudah wave 4" adalah Intermission
-- dengan `getWave() == 4`, dan pilihan terakhir memang jatuh tepat sebelum
-- wave 5 dimulai.
--
-- KENAPA WAKTUNYA TETAP BERJALAN
--
-- Pemain yang tidak memilih mendapat HP, dan wave tetap dimulai. Menunggu
-- tanpa batas berarti satu orang yang AFK menyandera tiga temannya di layar
-- yang tidak bisa mereka tutup -- dan karena aturannya menjamin SEMUA orang
-- sampai ke sebuah bentuk di wave 5, pemain yang diam pun harus tetap maju.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local Config = require(Shared.Config)
local Families = require(Shared.Modules.Families)
local FormRules = require(Shared.Modules.FormRules)
local RateLimit = require(Shared.Modules.RateLimit)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Modules.Signal)

local MatchService = require(script.Parent.MatchService)

local FormService = {}

-- Ditembakkan sekali per pemain saat bentuknya terkunci di wave 5:
-- (player, weaponId).
FormService.onFormLocked = Signal.new() :: Signal.Signal<Player, string>

-- HP dasar pemain Roblox. Ditulis sebagai konstanta, bukan dibaca dari
-- `Humanoid.MaxHealth` saat menambahkan bonus: membaca lalu menambah berarti
-- bonus yang sama ditimpakan berkali-kali tiap karakter lahir, dan HP pemain
-- akan tumbuh sendiri sepanjang match.
local BASE_HP = 100

type Entry = {
	picks: FormRules.Picks,
	grants: number,
	formId: string?,
	-- Pilihan keberapa yang sedang ditawarkan, dan sampai kapan. Nil berarti
	-- tidak ada panel yang terbuka sekarang.
	pendingIndex: number?,
	deadline: number?,
}

local entries: { [number]: Entry } = {}
local started = false

-- Keluarga senjata pemain, dari pilihan loadout-nya di lobby.
--
-- Disuntik dari `init.server.luau`, bukan di-require dari PlayerDataService,
-- dengan alasan yang sama dengan suntikan di CombatService: service ini sudah
-- bergantung ke MatchService, dan menambahkan ketergantungan ke data pemain
-- akan menutup lingkaran require-nya.
--
-- Bawaannya keluarga default, bukan nil: pemain yang datanya belum termuat
-- tetap harus lahir memegang senjata, dan "belum tahu keluarganya" adalah
-- keadaan normal selama beberapa detik pertama, bukan kesalahan.
local familySource: (number) -> string = function(_userId: number)
	return Families.DEFAULT
end

function FormService.setFamilySource(fn: (number) -> string)
	familySource = fn
end

function FormService.familyOf(userId: number): string
	return familySource(userId)
end

-- Dua panggilan `ChooseStat` per detik sudah jauh di atas kebutuhan manusia
-- yang menekan satu dari tiga tombol sekali per wave.
local limiter = RateLimit.newRegistry({ ChooseStat = 2 }, 2)

local function entryFor(userId: number): Entry
	local existing = entries[userId]
	if existing ~= nil then
		return existing
	end
	local fresh: Entry = {
		picks = FormRules.empty(),
		grants = 0,
		formId = nil,
		pendingIndex = nil,
		deadline = nil,
	}
	entries[userId] = fresh
	return fresh
end

-- Bentuk senjata yang berlaku untuk pemain ini SEKARANG.
--
-- Sebelum wave 5 jawabannya selalu PANGKAL KELUARGA yang dia bawa dari
-- lobby -- Patch Wrench, Packet Rifle, atau Fork Bomb -- walaupun pilihannya
-- sudah menentukan bentuk apa yang akan dia dapat. Itu disengaja: pilihan ketiga
-- yang langsung mengganti senjata di tengah wave 3 akan membuat dua pemain
-- dengan pilihan sama memegang senjata berbeda cuma karena yang satu memilih
-- lebih cepat.
function FormService.weaponIdFor(userId: number): string
	local entry = entries[userId]
	if entry == nil then
		return Families.starterOf(familySource(userId))
	end
	return entry.formId or Families.starterOf(familySource(userId))
end

function FormService.bonusesFor(userId: number): FormRules.Bonuses
	local entry = entries[userId]
	if entry == nil then
		return FormRules.bonuses(FormRules.empty(), 0)
	end
	return FormRules.bonuses(entry.picks, entry.grants)
end

function FormService.picksOf(userId: number): FormRules.Picks
	local entry = entries[userId]
	if entry == nil then
		return FormRules.empty()
	end
	return entry.picks
end

-- Kecepatan jalan dikalikan ini. Dibaca MovementService tiap frame, jadi
-- sengaja tidak menghitung apa pun selain yang sudah tersimpan.
function FormService.speedMultFor(userId: number): number
	return FormService.bonusesFor(userId).speedMult
end

function FormService.damageMultFor(userId: number): number
	return FormService.bonusesFor(userId).damageMult
end

-- HP maksimum dipasang ke tubuh, dan HP sekarang ikut naik sebanyak
-- tambahannya.
--
-- Ikut naik, bukan dibiarkan: pemain yang memilih HP saat sedang terluka
-- seharusnya merasa pilihannya menolong SEKARANG. Kalau cuma batas atasnya
-- yang naik, pilihan itu tidak terasa apa-apa sampai dia sempat sembuh -- dan
-- di tengah wave, dia tidak akan sempat.
local function applyHealth(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end

	local target = BASE_HP + FormService.bonusesFor(player.UserId).hpBonus
	local added = target - humanoid.MaxHealth
	humanoid.MaxHealth = target
	if added > 0 and humanoid.Health > 0 then
		humanoid.Health = math.min(target, humanoid.Health + added)
	end
end

local function broadcastTo(player: Player)
	local entry = entryFor(player.UserId)
	local remaining = 0
	local deadline = entry.deadline
	if deadline ~= nil then
		remaining = math.max(0, deadline - os.clock())
	end

	Remotes.Events.FormState:FireClient(player, {
		picks = entry.picks,
		-- Dikirim sebagai daftar, bukan dihitung ulang client: aturan mana
		-- yang boleh dipilih ada di server, dan client yang menghitungnya
		-- sendiri adalah client yang bisa salah hitung -- lalu menggambar
		-- tombol yang pasti ditolak.
		available = FormRules.available(entry.picks),
		pending = entry.pendingIndex ~= nil,
		pickIndex = entry.pendingIndex,
		picksTotal = FormRules.PICKS_TOTAL,
		seconds = remaining,
		-- Bentuk yang sedang dia tuju, SEBELUM dia sampai ke sana. Bukan
		-- kebocoran: pilihan permanen yang akibatnya disembunyikan bukan
		-- pilihan, itu undian.
		headingTo = Families.headingTo(familySource(player.UserId), entry.picks),
		formId = entry.formId,
		-- Senjata yang BERLAKU sekarang: bentuk yang sudah terkunci, atau
		-- pangkal keluarganya selama belum. Dikirim walaupun client bisa
		-- menebaknya, karena tebakan itulah yang dulu salah: tanpa field ini
		-- `AbilityBarController` jatuh ke `weapon_starter` untuk semua orang,
		-- dan pemain Granat membaca empat kemampuan Wrench di layarnya
		-- sementara server menjalankan kemampuan Granat yang benar.
		weaponId = FormService.weaponIdFor(player.UserId),
		grants = entry.grants,
	})
end

local function broadcastAll()
	for _, player in Players:GetPlayers() do
		broadcastTo(player)
	end
end

-- Kirim ulang keadaan pemain ini apa adanya.
--
-- Ada karena KELUARGA SENJATA BELUM DIKETAHUI SAAT PEMAIN MENDARAT. Keluarga
-- dibaca dari `data.equippedWeapon`, dan data itu datang dari DataStore yang
-- yield; muatan teleport pun baru menuliskannya beberapa saat setelah
-- `PlayerAdded`. Jadi siaran pertama untuk pemain yang baru masuk hampir
-- selalu menyebut pangkal keluarga yang SALAH, yaitu Patch Wrench bawaan,
-- dan tanpa siaran susulan angka itu tidak pernah diperbaiki: pemain Granat
-- membaca empat kemampuan Wrench di bar bawah layarnya sepanjang match.
--
-- Disambungkan ke `PlayerDataService.onLoaded` dan `onUpdated` di
-- `init.server.luau`, bukan di sini: service ini tidak mengenal DataStore,
-- dan keluarga senjata pun masuk ke sini lewat `setFamilySource`.
function FormService.refresh(player: Player)
	if not started then
		return
	end
	broadcastTo(player)
end

local function choose(player: Player, stat: FormRules.Stat): boolean
	local entry = entryFor(player.UserId)
	if entry.pendingIndex == nil then
		return false
	end
	local ok = FormRules.canPick(entry.picks, stat)
	if not ok then
		return false
	end

	entry.picks = FormRules.apply(entry.picks, stat)
	entry.pendingIndex = nil
	entry.deadline = nil

	applyHealth(player)
	broadcastTo(player)
	return true
end

-- Pilihan yang diambilkan untuk pemain yang diam sampai waktunya habis.
local function autoChoose(player: Player)
	local entry = entryFor(player.UserId)
	if entry.pendingIndex == nil then
		return
	end
	local stat = FormRules.fallbackStat(entry.picks)
	if stat == nil then
		-- Tidak mungkin terjadi selama `PICKS_TOTAL` dan `MAX_PER_STAT` masih
		-- 5 dan 3 -- ada unit test yang menelusuri seluruh pohon pilihan untuk
		-- memastikannya. Kalau toh terjadi, panelnya ditutup, karena panel
		-- yang menggantung selamanya lebih buruk daripada satu pilihan hilang.
		entry.pendingIndex = nil
		entry.deadline = nil
		broadcastTo(player)
		return
	end
	choose(player, stat)
end

local function openPick(player: Player, index: number)
	local entry = entryFor(player.UserId)
	if FormRules.total(entry.picks) >= FormRules.PICKS_TOTAL then
		return
	end
	entry.pendingIndex = index
	entry.deadline = os.clock() + FormRules.PICK_SECONDS
	broadcastTo(player)
end

-- Bentuk dikunci untuk semua orang sekaligus, di jeda sebelum wave 5.
--
-- Pilihan yang belum terpakai diambilkan lebih dulu: pemain yang AFK sejak
-- wave 1 tetap harus keluar dari jeda ini dengan senjata, karena seluruh kode
-- di hilir -- kemampuan, model di tangan, HUD -- menganggap setiap orang punya
-- satu.
local function lockForms()
	for _, player in Players:GetPlayers() do
		local entry = entryFor(player.UserId)
		while FormRules.total(entry.picks) < FormRules.PICKS_TOTAL do
			local stat = FormRules.fallbackStat(entry.picks)
			if stat == nil then
				break
			end
			entry.picks = FormRules.apply(entry.picks, stat)
		end
		entry.pendingIndex = nil
		entry.deadline = nil
		entry.formId = Families.headingTo(familySource(player.UserId), entry.picks)
		applyHealth(player)
		broadcastTo(player)

		-- Siapa yang MENCATATNYA ada di init.server.luau, bukan di sini.
		-- Service ini mengurus pilihan stat selama satu match; dia tidak perlu
		-- tahu bahwa ada data tersimpan, apalagi bentuknya seperti apa.
		local formId = entry.formId
		if formId ~= nil then
			FormService.onFormLocked:Fire(player, formId)
		end
	end
end

local function grantEqual()
	for _, player in Players:GetPlayers() do
		local entry = entryFor(player.UserId)
		entry.grants += 1
		applyHealth(player)
		broadcastTo(player)
	end
end

-- Satu loop, bukan satu `task.delay` per pemain per pilihan.
--
-- `task.delay` yang sudah dijadwalkan tidak bisa dibatalkan, jadi pemain yang
-- memilih lebih cepat tetap akan dikunjungi penundaannya beberapa detik
-- kemudian -- dan penundaan dari pilihan SEBELUMNYA bisa menutup panel
-- pilihan berikutnya yang baru saja dibuka. Loop yang membaca tenggat yang
-- tersimpan tidak punya masalah itu: tenggat yang sudah tidak berlaku tinggal
-- dihapus.
local function step()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local entry = entries[player.UserId]
		if entry == nil or entry.pendingIndex == nil then
			continue
		end
		local deadline = entry.deadline
		if deadline ~= nil and now >= deadline then
			autoChoose(player)
		end
	end
end

function FormService.start()
	if started then
		return
	end
	started = true

	-- Bentuk yang dipaksakan sejak wave 1, untuk menguji satu bentuk tanpa
	-- harus memainkan empat wave lebih dulu setiap kali satu angka diubah.
	-- Mati secara default, dan tidak pernah ikut ter-commit dalam keadaan
	-- hidup -- aturan yang sama dengan `Config.DEV_ALL_WEAPONS`.
	local forced = Config.DEV_FORCE_FORM
	local forceForm = if forced ~= "" and Abilities.setFor(forced) ~= nil then forced else nil
	if forceForm ~= nil then
		warn(
			string.format(
				"[%s] DEV_FORCE_FORM aktif: semua pemain memakai %s sejak wave 1",
				Config.GAME_NAME,
				forceForm
			)
		)
	end

	local function hook(player: Player)
		local entry = entryFor(player.UserId)
		if forceForm ~= nil then
			entry.formId = forceForm
		end

		player.CharacterAdded:Connect(function()
			-- Satu frame ditunggu: Humanoid baru saja dibuat, dan MaxHealth
			-- yang disetel di frame yang sama kadang ditimpa nilai bawaan.
			task.defer(function()
				applyHealth(player)
			end)
		end)
		applyHealth(player)

		-- Pemain yang mendarat saat Warmup masih berjalan ikut pilihan
		-- pertama. Yang mendarat belakangan tidak kehilangan apa-apa secara
		-- permanen: pilihan yang terlewat diambilkan saat bentuknya dikunci.
		if MatchService.getState() == "Warmup" then
			openPick(player, 1)
		else
			broadcastTo(player)
		end
	end

	for _, player in Players:GetPlayers() do
		hook(player)
	end
	Players.PlayerAdded:Connect(hook)

	Players.PlayerRemoving:Connect(function(player)
		entries[player.UserId] = nil
		RateLimit.forget(limiter, player.UserId)
	end)

	Remotes.Events.ChooseStat.OnServerEvent:Connect(function(player: Player, rawStat: unknown)
		if not RateLimit.check(limiter, player.UserId, "ChooseStat", os.clock()) then
			return
		end
		if not FormRules.isStat(rawStat) then
			return
		end
		local accepted = choose(player, rawStat :: FormRules.Stat)
		Remotes.Events.ActionResult:FireClient(player, {
			action = "ChooseStat",
			ok = accepted,
			reason = if accepted then nil else "Pilihan itu tidak tersedia",
		})
	end)

	MatchService.onStateChanged:Connect(function(next: MatchService.State)
		if next ~= "Intermission" then
			return
		end

		local wave = MatchService.getWave()

		-- Urutannya: hadiah dulu, lalu pilihan, lalu penguncian bentuk.
		-- Ketiganya tidak pernah jatuh di wave yang sama -- ada unit test yang
		-- menjaganya -- jadi urutan ini cuma memastikan tidak ada satu pun
		-- yang tertinggal kalau suatu hari jadwalnya diubah.
		if FormRules.grantsEqualAt(wave) then
			grantEqual()
		end

		local pickIndex = FormRules.pickIndexForWave(wave)
		if pickIndex ~= nil then
			for _, player in Players:GetPlayers() do
				openPick(player, pickIndex)
			end
		end

		if wave == FormRules.FORM_WAVE - 1 then
			-- Bentuk dikunci di AKHIR jeda, bukan sekarang: pemain masih punya
			-- detik-detik ini untuk memilih yang terakhir. Yang menunggu
			-- adalah `step`, lewat tenggat yang sama.
			task.delay(FormRules.PICK_SECONDS + 0.5, function()
				if MatchService.getState() ~= "Ended" then
					lockForms()
				end
			end)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.25)
			step()
		end
	end)

	broadcastAll()
end

return FormService
