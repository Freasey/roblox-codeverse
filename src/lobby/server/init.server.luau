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
local RoomService = require(Services.RoomService)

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

-- Kirim data ke client begitu siap. Disambung SEBELUM start() supaya pemain
-- yang sudah ada di server saat start() dipanggil juga kebagian. Alasan
-- lengkapnya sama dengan di place arena: cuma PlayerDataService yang boleh
-- menyambung Players.PlayerAdded untuk ini.
PlayerDataService.onLoaded:Connect(function(player, data)
	Remotes.Events.DataLoaded:FireClient(player, data)
end)

PlayerDataService.start()

local limiter = RateLimit.newRegistry({
	GetProfile = 2,
	RequestAction = 2,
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

-- Progres permanen: upgrade, beli, craft. Pindah ke place ini seluruhnya,
-- bersama panel yang memakainya.
ProgressionService.start()

-- Papan wave tertinggi, jalur BACA saja. Tanpa `setMatchSource` di atasnya,
-- service ini tidak mencatat apa pun -- yang mencatat place arena.
LeaderboardService.start()

RoomService.start()
