--!strict
-- init.server.luau — entry point server untuk PLACE LOBBY.
--
-- Place ini tidak punya arena, tidak punya musuh, dan tidak punya match. Yang
-- dia punya cuma empat hal: data pemain, progres permanen (upgrade/beli/craft
-- senjata), papan wave tertinggi, dan room.
--
-- Bandingkan dengan `src/server/init.server.luau` yang membangun arena,
-- scenery, dan sepuluh service gameplay. Jarak itu yang jadi alasan utama
-- place-nya dipisah: pemain yang baru masuk game tidak perlu menunggu 335 tile
-- dan 506 objek latar dibangun cuma untuk melihat tombol "Buat room".
--
-- Yang TIDAK ada di sini, dan sengaja:
--   * `CharacterService` dan `MovementService` -- tidak ada karakter sama
--     sekali di place ini (`Players.CharacterAutoLoads` disetel false lewat
--     `lobby.project.json`). Layarnya UI penuh, jadi avatar yang berdiri di
--     ruang kosong cuma menambah waktu muat tanpa ada yang melihatnya.
--   * `LeaderboardService.setMatchSource` -- tidak dipanggil, dan itulah yang
--     mematikan jalur TULIS papan skor di sini. Lihat komentarnya di service
--     itu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local RateLimit = require(Shared.Modules.RateLimit)
local Remotes = require(Shared.Remotes)
local Settings = require(Shared.Modules.Settings)
local RoomRules = require(Shared.Modules.RoomRules)

local Services = script.Services
-- Tiga service di bawah dipakai KEDUA place dan tinggal di `Common`; cuma
-- RoomService yang khusus place ini. Pemisahan nama folder itu syarat teknis:
-- Rojo menggandakan folder kalau nama node di project file bertabrakan dengan
-- nama folder yang sudah ada di disk.
local Common = script.Common
local LeaderboardService = require(Common.LeaderboardService)
local PlayerDataService = require(Common.PlayerDataService)
local ProgressionService = require(Common.ProgressionService)
local ArenaBuilder = require(Common.ArenaBuilder)
local RoomService = require(Services.RoomService)
local SceneryService = require(Common.SceneryService)

print(string.format("[%s] lobby booting (place %d)", Config.GAME_NAME, game.PlaceId))

-- Dua ID place diperiksa saat BOOT, bukan saat pemain pertama menekan tombol
-- berangkat. Bedanya besar: yang pertama terbaca di Output begitu server naik
-- dan sebelum ada saksi; yang kedua muncul sebagai tombol yang diam tanpa
-- sebab, di tengah playtest, di depan teman yang sudah menunggu.
if Config.ARENA_PLACE_ID <= 0 then
	warn(
		string.format(
			"[%s] Config.ARENA_PLACE_ID masih 0. Room bisa dibuat TAPI TIDAK BISA BERANGKAT. "
				.. "Publish place arena, salin ID-nya ke src/shared/Config.luau.",
			Config.GAME_NAME
		)
	)
end
if Config.LOBBY_PLACE_ID <= 0 then
	warn(
		string.format(
			"[%s] Config.LOBBY_PLACE_ID masih 0. Pemain yang selesai match TIDAK BISA DIPULANGKAN "
				.. "ke sini. Salin ID place ini ke src/shared/Config.luau.",
			Config.GAME_NAME
		)
	)
end

local roomOk, roomErr = RoomRules.validate()
if not roomOk then
	warn(string.format("[%s] aturan room tidak valid: %s", Config.GAME_NAME, tostring(roomErr)))
end

local settingsOk, settingsErr = Settings.validate()
if not settingsOk then
	warn(
		string.format(
			"[%s] tabel pengaturan tidak valid: %s",
			Config.GAME_NAME,
			tostring(settingsErr)
		)
	)
end

-- Kirim data ke client begitu siap. Disambung SEBELUM start() supaya pemain
-- yang sudah ada di server saat start() dipanggil juga kebagian. Alasan
-- lengkapnya sama dengan di place arena: cuma PlayerDataService yang boleh
-- menyambung Players.PlayerAdded untuk ini.
PlayerDataService.onLoaded:Connect(function(player, data)
	Remotes.Events.DataLoaded:FireClient(player, data)
end)

-- Arena dibangun DI PLACE INI JUGA, dan dia tidak dipakai bermain.
--
-- Satu-satunya gunanya: latar menu. `MenuCameraController` di client
-- menggerakkan kamera di antara empat sudutnya, di-blur, dengan panel menu di
-- atasnya. Pembangunnya modul yang sama persis dengan yang dipakai place arena
-- (`src/servermcommon`), jadi latar menu tidak bisa jadi basi -- dia arena yang
-- sama yang akan dimainkan pemain.
--
-- Harganya: place ini tidak lagi kosong. 335 tile dan ratusan objek latar
-- dibangun saat boot, dan itu menambah waktu muat yang dulu nol. Pertukaran
-- yang diminta, dan disebut di sini supaya yang membacanya nanti tahu ini
-- pilihan, bukan sisa copy-paste dari place arena.
--
-- Tidak ada satu pun service gameplay yang menyertainya: tidak ada musuh,
-- tidak ada wave, tidak ada Core yang bisa dipukul. Yang dibangun cuma
-- geometrinya.
local sceneryOk, sceneryErr = SceneryService.validate()
if not sceneryOk then
	warn(string.format("[%s] latar tidak valid: %s", Config.GAME_NAME, tostring(sceneryErr)))
end
SceneryService.build()
ArenaBuilder.build()

PlayerDataService.start()

local limiter = RateLimit.newRegistry({
	GetProfile = 2,
	RequestAction = 2,
	-- Satu per detik. Menyimpan pengaturan adalah satu tulisan DataStore, dan
	-- tombol Simpan yang ditekan berulang kali tidak boleh jadi banjir
	-- tulisan.
	SetSettings = 1,
}, 2)

Players.PlayerRemoving:Connect(function(player)
	RateLimit.forget(limiter, player.UserId)
end)

-- Handler `GetProfile` dipasang di KEDUA place, dan itu wajib bukan pilihan:
-- RemoteFunction yang ada tapi tidak punya handler membuat client yang
-- memanggilnya menggantung selamanya -- tanpa error dan tanpa timeout.
-- `Remotes.luau` membuat remote-nya di mana pun dia di-require, jadi di mana
-- pun dia dibuat, handler-nya harus ikut.
--
-- Kena throttle dibalas `nil`, bukan error: `ProfileStore` di client sudah
-- memperlakukan nil sebagai "data belum ada" dan tetap menunggu `DataLoaded`.
Remotes.Functions.GetProfile.OnServerInvoke = function(player: Player)
	if not RateLimit.check(limiter, player.UserId, "GetProfile", os.clock()) then
		return nil
	end
	return PlayerDataService.waitFor(player)
end

-- Bonus harian. Tinggal di place ini, bukan di arena, karena dia hadiah untuk
-- MASUK game -- dan sekarang satu-satunya pintu masuk game adalah place ini.
Remotes.Events.RequestAction.OnServerEvent:Connect(function(player: Player, action: unknown)
	if not RateLimit.check(limiter, player.UserId, "RequestAction", os.clock()) then
		return
	end
	if type(action) ~= "string" then
		return
	end

	if action == "claimDailyBonus" then
		local data = PlayerDataService.get(player)
		if data == nil then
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

-- Pengaturan pemain: audio dan efek.
--
-- Handler-nya di sini, bukan di service sendiri, karena yang dilakukannya
-- persis satu hal: normalisasi lalu tulis. Tidak ada state yang perlu
-- dipelihara antar pemanggilan, tidak ada yang perlu disiarkan ke pemain lain,
-- dan tidak ada apa pun yang dibaca service lain -- jadi satu service untuk
-- lima baris cuma menambah satu file yang harus dibuka orang yang mencarinya.
--
-- Yang dikirim client TIDAK pernah dipercaya apa adanya: `Settings.normalize`
-- yang memutuskan bentuk akhirnya, dan itu fungsi yang sama yang dipakai
-- client untuk menggambar layarnya. Jadi remote yang dikarang paling jauh bisa
-- menulis pengaturan yang sah.
--
-- Siaran kembalinya lewat `DataChanged` yang sudah dikirim
-- `PlayerDataService.update`, bukan lewat remote baru: pengaturan adalah
-- bagian dari data pemain, dan client sudah mendengarkan perubahan data.
Remotes.Events.SetSettings.OnServerEvent:Connect(function(player: Player, raw: unknown)
	if not RateLimit.check(limiter, player.UserId, "SetSettings", os.clock()) then
		Remotes.Events.ActionResult:FireClient(player, {
			action = "SetSettings",
			ok = false,
			reason = "Terlalu cepat. Coba lagi sebentar.",
		})
		return
	end

	local normalized = Settings.normalize(raw)
	local data = PlayerDataService.get(player)
	if data == nil then
		Remotes.Events.ActionResult:FireClient(player, {
			action = "SetSettings",
			ok = false,
			reason = "Data kamu belum selesai dimuat.",
		})
		return
	end

	PlayerDataService.update(player, function(d)
		d.settings = normalized
	end)

	Remotes.Events.ActionResult:FireClient(player, {
		action = "SetSettings",
		ok = true,
		reason = "Pengaturan disimpan",
	})
end)

-- Progres permanen: upgrade, beli, craft. Pindah ke place ini seluruhnya,
-- bersama panel yang memakainya.
ProgressionService.start()

-- Papan wave tertinggi, jalur BACA saja. Tanpa `setMatchSource` di atasnya,
-- service ini tidak mencatat apa pun -- yang mencatat place arena.
LeaderboardService.start()

RoomService.start()
