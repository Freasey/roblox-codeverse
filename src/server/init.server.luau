--!strict
-- init.server.luau — entry point server.
-- Rojo bikin file `init.server.luau` jadi Script di node induknya,
-- jadi ini otomatis jalan sebagai ServerScriptService.Server.
--
-- File ini CUMA wiring: dia me-require service, menyambungkan sinyal antar
-- service, lalu memanggil start(). Tidak ada logika gameplay di sini.
--
-- Urutan wiring-nya penting dan sengaja satu arah: service yang lebih rendah
-- (CoreService, EnemyService) tidak pernah me-require yang lebih tinggi.
-- Ketergantungan yang arahnya berlawanan disuntik dari file ini lewat
-- `setGate` dan kawan-kawan, supaya tidak ada lingkaran require — Luau tidak
-- bisa menyelesaikan lingkaran require dan errornya ("requested module is
-- currently being loaded") muncul saat runtime, bukan saat type check.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Families = require(Shared.Modules.Families)
local RateLimit = require(Shared.Modules.RateLimit)
local Remotes = require(Shared.Remotes)
local Waves = require(Shared.Modules.Waves)

local Services = script.Services
-- Service yang dipakai KEDUA place tinggal di folder sendiri, `Common`.
-- Namanya bukan `Services` dan itu syarat teknis, bukan selera: Rojo
-- MENGGANDAKAN folder kalau nama node di project file sama dengan nama folder
-- yang sudah ada di disk, dan hasilnya dua folder `Services` -- yang satu
-- tanpa PlayerDataService di dalamnya.
local Common = script.Common
local ArenaBuilder = require(Common.ArenaBuilder)
local BossService = require(Services.BossService)
local BuffService = require(Services.BuffService)
local CharacterService = require(Services.CharacterService)
local CombatService = require(Services.CombatService)
local MovementService = require(Services.MovementService)
local SceneryService = require(Common.SceneryService)
local WeaponService = require(Services.WeaponService)
local CoreService = require(Services.CoreService)
local CoreTurretService = require(Services.CoreTurretService)
local EnemyService = require(Services.EnemyService)
local FormService = require(Services.FormService)
local LeaderboardService = require(Common.LeaderboardService)
local MapService = require(Services.MapService)
local MatchService = require(Services.MatchService)
local PlayerDataService = require(Common.PlayerDataService)
local RewardService = require(Services.RewardService)
local WaveService = require(Services.WaveService)

print(string.format("[%s] server booting (place %d)", Config.GAME_NAME, game.PlaceId))

-- Smoke test pola require (docs/DEVELOPMENT_PLAN.md bagian 1.5): Waves me-require
-- Enemies dan Bosses secara relatif. Kalau baris ini tercetak di playtest,
-- `require("./Nama")` memang jalan di engine Roblox, bukan cuma di Lune.
-- Sekalian memvalidasi isinya, supaya id musuh salah ketik ketahuan saat boot.
local wavesOk, wavesErr = Waves.validate()
if wavesOk then
	print(
		string.format(
			"[%s] relative require OK — %d wave tervalidasi",
			Config.GAME_NAME,
			Waves.LAST_WAVE
		)
	)
else
	warn(string.format("[%s] data wave tidak valid: %s", Config.GAME_NAME, tostring(wavesErr)))
end

-- Keluarga senjata diperiksa saat boot dengan alasan yang sama dengan wave:
-- keluarga yang salah satu bentuknya tidak punya set kemampuan akan membuat
-- pemain sampai di wave 5 lalu memegang senjata yang keempat tombolnya tidak
-- melakukan apa-apa, tanpa satu pun error yang muncul saat itu terjadi.
local familiesOk, familiesErr = Families.validate()
if not familiesOk then
	warn(
		string.format(
			"[%s] keluarga senjata tidak valid: %s",
			Config.GAME_NAME,
			tostring(familiesErr)
		)
	)
end

-- Kirim data ke client begitu siap. Disambung SEBELUM start() supaya player
-- yang sudah ada di server saat start() dipanggil juga kebagian.
-- Cuma PlayerDataService yang menyambung Players.PlayerAdded; dulu init ini
-- ikut menyambung dan balapan dengan load() yang yield (bagian 3.2 poin 3).
PlayerDataService.onLoaded:Connect(function(player, data)
	Remotes.Events.DataLoaded:FireClient(player, data)
end)

-- RewardService disambung SEBELUM PlayerDataService.start(). Urutannya
-- penting dan bukan gaya: keduanya mendengarkan Players.PlayerRemoving, dan
-- PlayerDataService menyimpan lalu MENGHAPUS cache data pemain di situ. Kalau
-- handler-nya jalan lebih dulu, RewardService tidak punya data lagi untuk
-- dibayar dan pemain yang keluar di tengah match kehilangan rewardnya —
-- tepat kasus yang diwajibkan bagian 3.3. Handler Roblox dijalankan dalam
-- urutan penyambungan, jadi inilah yang menjaminnya.
RewardService.start()

PlayerDataService.start()

-- Pemulihan avatar akun pemain. Dijalankan DI SINI, di atas gerbang arena,
-- dan itu disengaja: `StarterPlayer.LoadCharacterAppearance` harus sudah
-- `true` SEBELUM pemain pertama spawn, dan di Studio pemain spawn beberapa
-- saat setelah server mulai, bukan setelah map selesai dibangun. Kalau baris
-- ini dipasang di bawah gerbang, place yang gagal membangun arena akan
-- memunculkan pemain pertama tanpa baju dan rambutnya sendiri.
CharacterService.start()

-- Senjata yang terlihat di tangan. Dijalankan SETELAH PlayerDataService.start()
-- di atas, dan itu syarat: senjata yang dipasang dibaca dari data tersimpan
-- pemain, jadi tanpa data yang sudah dimuat setiap pemain akan selalu memegang
-- senjata awal sampai pemeriksaan berkala berikutnya.
WeaponService.start()

-- Rate limit dua remote yang wiring-nya ada di file ini, bukan di service
-- (bagian 3.6 mewajibkannya untuk SEMUA remote C -> S). Batasnya 2/detik
-- seperti remote non-`Attack` lainnya: dua-duanya dipicu interaksi UI, bukan
-- tombol tembak, jadi burst dua panggilan per detik sudah lebih longgar
-- daripada yang bisa dilakukan pemain sungguhan.
local limiter = RateLimit.newRegistry({
	GetProfile = 2,
	RequestAction = 2,
}, 2)

Players.PlayerRemoving:Connect(function(player)
	RateLimit.forget(limiter, player.UserId)
end)

-- Client minta snapshot datanya sendiri. Perhatikan: tidak ada parameter dari
-- client di sini — server menentukan data siapa yang dikembalikan, bukan client.
--
-- Kena throttle dibalas `nil`, bukan error dan bukan data basi: ini
-- RemoteFunction, jadi client menunggu nilai balik, dan `error()` di dalam
-- OnServerInvoke muncul sebagai error di client yang tidak bisa dia tangani
-- dengan rapi. `nil` aman karena `ProfileStore` di client sudah memperlakukan
-- balasan nil sebagai "data belum ada" dan tetap menunggu `DataLoaded` —
-- jalur yang sama dengan pemain yang datanya memang belum selesai dimuat.
Remotes.Functions.GetProfile.OnServerInvoke = function(player: Player)
	if not RateLimit.check(limiter, player.UserId, "GetProfile", os.clock()) then
		return nil
	end
	return PlayerDataService.waitFor(player)
end

-- Contoh aksi dari client. SELALU validasi di server: argumen dari client
-- bisa apa saja (angka negatif, tabel, nil, string 1MB).
Remotes.Events.RequestAction.OnServerEvent:Connect(function(player: Player, action: unknown)
	if not RateLimit.check(limiter, player.UserId, "RequestAction", os.clock()) then
		return
	end
	if type(action) ~= "string" then
		return
	end

	if action == "claimDailyBonus" then
		local data = PlayerDataService.get(player)
		if not data then
			return
		end
		-- Server yang nentuin jumlahnya, bukan client.
		if os.time() - data.lastLogin > 86400 then
			-- update() yang mengirim DataChanged, jadi tidak perlu manual.
			PlayerDataService.update(player, function(d)
				d.coins += 100
			end)
		end
	end
end)

-- Papan wave tertinggi (M6). Dijalankan DI SINI, sebelum gerbang arena di
-- bawah, dan itu bukan soal urutan yang rapi: start() inilah yang memasang
-- `OnServerInvoke` untuk `GetLeaderboard`, dan remote yang terdaftar tanpa
-- handler membuat client yang memanggilnya menggantung selamanya. Kalau
-- dipindah ke bawah, place tanpa arena akan membekukan lobby tiap kali papan
-- dibuka -- persis keadaan yang terjadi kalau `ArenaBuilder.build()` di bawah
-- gagal.
-- Sumber keadaan match untuk jalur TULIS papan skor. Disuntik di sini karena
-- service-nya hidup di dua place dan cuma place ini yang punya match; place
-- lobby tidak memanggilnya sama sekali, dan jalur tulisnya mati sendiri.
LeaderboardService.setMatchSource({
	getState = MatchService.getState,
	isParticipant = MatchService.isParticipant,
	getWave = MatchService.getWave,
	getDifficultyId = MatchService.getDifficultyId,
	onMatchEnded = MatchService.onMatchEnded,
})
LeaderboardService.start()

-- --------------------------------------------------------------------------
-- Dunia
-- --------------------------------------------------------------------------
--
-- Arena, lobby, dan latar dibangun DARI KODE di sini, dan urutannya mengikat:
-- keduanya harus selesai SEBELUM `MapService.getArena()` di bawah, karena
-- MapService membaca Workspace sekali lalu meng-cache hasilnya untuk seumur
-- server. Dibalik urutannya, MapService akan membaca arena lama, atau tidak
-- menemukan apa pun, dan seluruh gameplay di bawah tidak dijalankan.
--
-- Kalau salah satunya gagal, keduanya sudah mengeluarkan warn sendiri yang
-- menyebut penyebabnya, dan Workspace tinggal KOSONG. Itu disengaja sejak
-- 2026-11-27: `assets/Arena.rbxmx` tidak lagi di-mount. Dia dulu di situ
-- sebagai jaring kalau builder gagal, tapi jaring itu DUA lane sementara
-- kodenya tiga, jadi yang dia hasilkan bukan arena sederhana yang masih bisa
-- dimainkan melainkan game yang menebar musuh ke lane yang tidak punya
-- bentuk fisik. Workspace kosong gagal dengan jujur: pemain jatuh, warn-nya
-- terbaca, dan tidak ada yang mengira arenanya cuma jelek.
local sceneryOk, sceneryErr = SceneryService.validate()
if not sceneryOk then
	warn(string.format("[%s] latar tidak valid: %s", Config.GAME_NAME, tostring(sceneryErr)))
end
SceneryService.build()
ArenaBuilder.build()

-- Aturan gerak (Soal 4). Tidak bergantung pada arena, tapi ditaruh setelahnya
-- supaya pemain pertama yang masuk sudah punya lantai untuk dipijak sebelum
-- kecepatan jalannya disetel.
MovementService.start()

-- --------------------------------------------------------------------------
-- Gameplay
-- --------------------------------------------------------------------------

-- Pembacaan map dilakukan sekali di sini. Kalau map belum ada, MapService
-- sudah mengeluarkan SATU warn yang menyebut apa yang dicari dan apa yang
-- harus dilakukan user, dan seluruh gameplay di bawah tidak dijalankan.
-- Tidak ada warn kedua, dan tidak ada loop yang terus mencoba.
EnemyService.start()
EnemyService.setRunning(false)

local arena = MapService.getArena()
if arena == nil then
	-- Supaya HUD pemain tidak kosong tanpa penjelasan. MatchService tidak
	-- dijalankan: tanpa arena, menekan Ready akan memulai match yang musuhnya
	-- tidak akan pernah bisa muncul.
	-- `Warmup` dengan timer 0, bukan state lain: itu state awal server ini, dan
	-- HUD yang menampilkannya beku di nol adalah gambaran jujur dari apa yang
	-- terjadi -- match memang tidak akan pernah mulai. MapService sudah
	-- mengeluarkan satu warn yang menyebut apa yang hilang dan apa yang harus
	-- dilakukan; ini cuma supaya layarnya tidak kosong tanpa penjelasan.
	Remotes.Events.MatchState:FireAllClients({
		state = "Warmup",
		wave = 0,
		timer = 0,
		coreHp = CoreService.getHp(),
		coreMaxHp = CoreService.getMaxHp(),
	})
	return
end

CoreService.bindVisual(arena.corePart)

-- Empat turet yang menempel di Core. Dibangun DI SINI, setelah arena ada dan
-- sebelum match dijalankan, karena mereka bagian dari Core dan bukan sesuatu
-- yang muncul saat wave dimulai.
--
-- Model-nya dipasang sebagai anak `arena.coreServer`, jadi apa pun yang suatu
-- hari membongkar Core ikut membawa turetnya -- tidak ada empat pucuk melayang
-- di udara tanpa Core di bawahnya.
CoreTurretService.build(arena.coreServer, arena.corePart)
CoreTurretService.start()

-- Lobby dibaca di sini juga supaya warn-nya (kalau ada) keluar sekali saat
-- boot, bukan nanti di tengah match saat pemain pertama kembali ke lobby.
MapService.getLobby()

-- Gerbang `Attack`: state WaveActive dan pemain ada di participants
-- (bagian 3.6). Disuntik, bukan di-require, supaya CombatService tidak
-- bergantung ke MatchService dan tidak ada lingkaran require.
CombatService.setGate(MatchService.canAttack)
-- Bentuk senjata dan pengali damage pemain, dua-duanya milik FormService:
-- lima pilihan stat yang menentukan bentuk di wave 5 (lihat `FormRules`).
--
-- Tiga pembaca, satu sumber, dan itu syarat bukan kerapian. Kalau damage
-- dihitung dari satu tempat sementara model di tangan dibaca dari tempat lain,
-- suatu hari pemain akan memegang palu sambil memukul sekencang wrench -- dan
-- tidak ada cara menebak mana dari keduanya yang benar.
CombatService.setWeaponSource(FormService.weaponIdFor)
CombatService.setDamageMultSource(FormService.damageMultFor)
WeaponService.setWeaponSource(FormService.weaponIdFor)

-- Keluarga senjata pemain, dari senjata yang dia pilih di kartu loadout lobby.
--
-- Ini yang mengembalikan arti pilihan loadout. Sebelum ada keluarga, pilihan
-- itu cuma menentukan model yang terlihat di tangan selama match: FormService
-- mengembalikan `weapon_starter` untuk semua orang apa pun yang dipilih, jadi
-- empat pemain dengan empat pilihan berbeda tetap memukul dengan kemampuan
-- yang sama persis. Sekarang pilihan itu memutuskan tiga bentuk mana yang
-- menunggunya di wave 5.
--
-- Dibaca per panggilan dan tidak disimpan: pemain bisa belum termuat datanya
-- saat panggilan pertama, dan nilai yang terlanjur di-cache dari keadaan itu
-- akan bertahan sampai match berakhir.
FormService.setFamilySource(function(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	if player == nil then
		return Families.DEFAULT
	end
	local data = PlayerDataService.get(player)
	if data == nil then
		return Families.DEFAULT
	end
	return Families.ofOrDefault(data.equippedWeapon)
end)

-- Keadaan pilihan stat dikirim ulang setiap kali data pemain berubah.
--
-- Yang benar-benar dikejar cuma satu field: `weaponId` di dalam muatan
-- `FormState`, yang dibaca `AbilityBarController` untuk memutuskan nama
-- kemampuan mana yang digambar. Keluarga senjata baru diketahui setelah
-- DataStore selesai dimuat dan setelah muatan teleport dituliskan, dua-duanya
-- SESUDAH siaran pertama pemain itu. Tanpa dua baris ini, siaran pertama yang
-- menyebut Patch Wrench adalah satu-satunya yang pernah dia terima.
--
-- `onUpdated` ikut disambung, bukan `onLoaded` saja, karena muatan teleport
-- menulis `equippedWeapon` lewat `update` setelah datanya dimuat.
PlayerDataService.onLoaded:Connect(function(player: Player)
	FormService.refresh(player)
end)
PlayerDataService.onUpdated:Connect(function(player: Player)
	FormService.refresh(player)
end)

-- Bentuk yang terkunci di wave 5 dicatat permanen ke data pemain, dan layar
-- Evolusi di lobby membacanya untuk memutuskan mana yang sudah pernah dipakai.
--
-- Dicatat di sini, bukan di FormService, karena service itu mengurus pilihan
-- stat selama satu match dan tidak perlu tahu ada data tersimpan sama sekali.
-- Pola yang sama dipakai RewardService dan ProgressionService.
FormService.onFormLocked:Connect(function(player: Player, weaponId: string)
	PlayerDataService.update(player, function(data)
		-- Ditulis walau sudah true. Menulis ulang nilai yang sama lebih murah
		-- daripada membaca dulu, dan `update` memang sudah menyiarkan datanya
		-- ke client tiap kali dipanggil.
		data.formsUsed[weaponId] = true
	end)
end)

-- Kecepatan jalan: pilihan stat pemain dikali buff tim. Dikalikan di sini
-- supaya MovementService tidak perlu mengenal dua layanan sekaligus.
MovementService.setSpeedMultSource(function(userId: number)
	return FormService.speedMultFor(userId) * BuffService.multipliers().speedMult
end)
-- Pemain yang sedang terpaku karena serangan besar tidak bisa berjalan, dan
-- tidak bisa membatalkannya dengan berlari.
MovementService.setRootedSource(CombatService.isRooted)

-- Pengurangan damage yang masuk ke pemain. Arahnya terbalik dari dua di atas:
-- yang MEMBACA angkanya EnemyService, dan yang TAHU angkanya CombatService --
-- karena dia yang memegang buff tim yang sedang berlaku. Jadi EnemyService
-- yang disuntik, bukan CombatService.
EnemyService.setPlayerDamageTakenMult(CombatService.getPlayerDamageTakenMult)
CombatService.start()
FormService.start()

-- Musuh cuma bergerak saat WaveActive. MatchService sendiri sudah memanggil
-- clearAll() di transisinya; ini yang mengurus gerak.
--
-- Cabang `resetCooldowns()` yang dulu ada di sini DIBUANG bersama state
-- `Lobby`. Dia dulu membersihkan cooldown serangan saat server kembali ke
-- lobby untuk match BERIKUTNYA di server yang sama. Server ini cuma memainkan
-- satu match lalu memulangkan semua orang, jadi tidak pernah ada match kedua
-- yang bisa mewarisi cooldown basi.
MatchService.onStateChanged:Connect(function(next: MatchService.State)
	EnemyService.setRunning(next == "WaveActive")
end)

MatchService.start()

-- Pengait boss disuntik ke WaveService, bukan di-require olehnya: WaveService
-- sudah di-require BossService secara tidak langsung lewat MatchService, dan
-- arah require yang satu arah itu yang menjaga tidak ada lingkaran.
WaveService.setBossHooks({
	spawnForWave = BossService.spawnForWave,
	isBossAlive = BossService.isBossAlive,
})
WaveService.start()
BossService.start()

-- Boss mati bisa berarti wave sudah bersih (kalau musuh biasanya sudah habis
-- lebih dulu). Diperiksa lewat jalur yang sama dengan musuh terakhir mati.
BossService.onBossDefeated:Connect(function()
	WaveService.checkClear()
end)

CoreService.onDestroyed:Connect(function()
	print(string.format("[%s] Core Server hancur", Config.GAME_NAME))
end)
