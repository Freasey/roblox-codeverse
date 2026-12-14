--!strict
-- init.client.luau — entry point client untuk PLACE LOBBY.
--
-- Seperti kembarannya di place arena, file ini cuma wiring: require controller,
-- panggil start(). Tidak ada logika di sini.
--
-- Enam controller, dan itu seluruh isi place ini:
--   MenuController        pemilik layar: Home, HUD, toast, navigasi
--   MenuCameraController  latar arena yang di-blur, kamera berpindah sudut
--   RoomController        layar Join Room, Create Room, dan layar Room
--   LobbyController       layar Loadout
--   SettingsController    layar Settings: audio dan grafik
--   LeaderboardController papan wave tertinggi, sebagai modal
--
-- URUTAN start() DI BAWAH ADALAH SYARAT, BUKAN SELERA. `MenuController`
-- yang membuat ScreenGui dan Frame panggung tempat semua layar lain
-- menggambar dirinya, dan `MenuController.stage()` error kalau dipanggil
-- sebelum start()-nya jalan. Jadi dia selalu pertama.
--
-- Yang TIDAK ada, dan sengaja: kamera, animator, input, HUD, efek, sikap
-- badan, kartu info. Semuanya milik arena. Place ini tidak punya
-- karakter sama sekali -- `Players.CharacterAutoLoads` disetel false lewat
-- `lobby.project.json` -- jadi tidak ada yang bisa dikendalikan, dianimasikan,
-- atau diikuti kamera.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Controllers = script.Controllers
-- MenuKit, Icons, ProfileStore, dan SoundVolumes dipakai kedua place dan
-- tinggal di `Common`.
local Common = script.Common
local Icons = require(Common.Icons)
local LeaderboardController = require(Controllers.LeaderboardController)
local LobbyController = require(Controllers.LobbyController)
local MenuCameraController = require(Controllers.MenuCameraController)
local MenuController = require(Controllers.MenuController)
local ProfileStore = require(Common.ProfileStore)
local RoomController = require(Controllers.RoomController)
local SettingsController = require(Controllers.SettingsController)
local AudioPlayer = require(Common.AudioPlayer)
local SoundVolumes = require(Common.SoundVolumes)

local localPlayer = Players.LocalPlayer

print(string.format("[%s] lobby client booting untuk %s", Config.GAME_NAME, localPlayer.Name))

-- Kamera sekarang milik `MenuCameraController`: dia yang menyetelnya
-- Scriptable dan menggerakkannya di antara empat sudut arena. Blok yang dulu
-- di sini -- Scriptable plus CFrame nol -- dihapus, bukan dipindah: dua tempat
-- yang menyetel kamera berarti yang satu akan menimpa yang lain, dan yang
-- menang bergantung pada urutan start() yang tidak terlihat dari sini.

-- ProfileStore PALING AWAL. Dua controller di bawah membaca data pemain saat
-- start() untuk menggambar pertama kali, dan store inilah yang menyimpan
-- `DataLoaded` -- siaran yang bisa lewat sebelum controller mana pun siap.
ProfileStore.start()

print(string.format("[%s] %s", Config.GAME_NAME, Icons.describe()))

-- Pemilik layar lebih dulu: dia membuat panggung tempat lima controller di
-- bawahnya menggambar.
MenuController.start()

MenuCameraController.start()
RoomController.start()
LobbyController.start()
SettingsController.start()
LeaderboardController.start()

-- Volume dua SoundGroup mengikuti pengaturan pemain. Dijalankan paling akhir
-- karena dia tidak menggambar apa pun dan tidak ditunggu siapa pun.
SoundVolumes.start()

-- Musik lobby. SETELAH SoundVolumes, karena suara yang lahir sebelum
-- kelompoknya ada akan mengabaikan slider pemain.
--
-- Trek ini TIDAK berhenti saat pemain berpindah layar: menu, room, loadout,
-- dan papan skor semuanya satu tempat yang sama bagi pemain, dan musik yang
-- memulai ulang tiap pindah layar terdengar seperti game yang tersendat.
-- Yang menghentikannya cuma keberangkatan ke arena, saat place-nya berganti.
AudioPlayer.setMusic("menu")
