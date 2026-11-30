--!strict
-- init.client.luau — entry point client untuk PLACE LOBBY.
--
-- Seperti kembarannya di place arena, file ini cuma wiring: require controller,
-- panggil start(). Tidak ada logika di sini.
--
-- Tiga controller saja, dan itu seluruh isi place ini:
--   RoomController        layar awal dan layar room
--   LobbyController       panel loadout: pakai, upgrade, beli, craft
--   LeaderboardController papan wave tertinggi
--
-- Yang TIDAK ada, dan sengaja: kamera, animator, input, HUD, efek, sikap
-- badan, panduan, kartu info. Semuanya milik arena. Place ini tidak punya
-- karakter sama sekali -- `Players.CharacterAutoLoads` disetel false lewat
-- `lobby.project.json` -- jadi tidak ada yang bisa dikendalikan, dianimasikan,
-- atau diikuti kamera.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Controllers = script.Controllers
-- UiKit dan ProfileStore dipakai kedua place dan tinggal di `Common`.
local Common = script.Common
local LeaderboardController = require(Controllers.LeaderboardController)
local LobbyController = require(Controllers.LobbyController)
local ProfileStore = require(Common.ProfileStore)
local RoomController = require(Controllers.RoomController)

local localPlayer = Players.LocalPlayer

print(string.format("[%s] lobby client booting untuk %s", Config.GAME_NAME, localPlayer.Name))

-- Tanpa karakter, kamera tidak punya apa pun untuk diikuti dan akan tergantung
-- di posisi awalnya sambil terus mencoba mencari Humanoid. Disetel Scriptable
-- sekali di sini supaya dia diam dan latar belakangnya rata -- UI penuh di
-- atasnya yang jadi layar sebenarnya.
local camera = Workspace.CurrentCamera
if camera ~= nil then
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.new(0, 0, 0)
end

-- ProfileStore PALING AWAL. Dua controller di bawah membaca data pemain saat
-- start() untuk menggambar pertama kali, dan store inilah yang menyimpan
-- `DataLoaded` -- siaran yang bisa lewat sebelum controller mana pun siap.
ProfileStore.start()

LeaderboardController.start()
LobbyController.start()
RoomController.start()
