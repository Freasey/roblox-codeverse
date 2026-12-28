--!strict
-- init.client.luau — entry point client.
-- Jalan di device tiap player. Apapun di sini bisa dibaca & dimodifikasi
-- pemain yang niat ngecheat, jadi taruh presentasi/input saja di sisi ini.
--
-- Seperti init.server.luau, file ini cuma wiring: require controller, panggil
-- start(). Tidak ada logika di sini.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- `Remotes` tidak lagi di-require di sini. Dulu file ini menyambung `EnemyHit`
-- sendiri sebagai penampung sementara; sekarang tiap remote dipegang
-- controller yang memang memakainya, dan file ini kembali murni wiring.
local Config = require(ReplicatedStorage.Shared.Config)

local Controllers = script.Controllers
-- Dua helper yang dipakai KEDUA place (UiKit, ProfileStore) tinggal di folder
-- `Common`. Namanya sengaja bukan `Controllers`: Rojo menggandakan folder
-- kalau nama node di project file sama dengan nama folder yang ada di disk.
local Common = script.Common
local AbilityBarController = require(Controllers.AbilityBarController)
local AimGuideController = require(Controllers.AimGuideController)
local AudioController = require(Controllers.AudioController)
local CameraController = require(Controllers.CameraController)
local CharacterAnimatorController = require(Controllers.CharacterAnimatorController)
local DeathController = require(Controllers.DeathController)
local FxController = require(Controllers.FxController)
local HudController = require(Controllers.HudController)
local InfoCardController = require(Controllers.InfoCardController)
local InputController = require(Controllers.InputController)
local MatchStore = require(Controllers.MatchStore)
local ProfileStore = require(Common.ProfileStore)
local ResultController = require(Controllers.ResultController)
local FormController = require(Controllers.FormController)
local SoundVolumes = require(Common.SoundVolumes)
local StanceController = require(Controllers.StanceController)
local TutorialController = require(Controllers.TutorialController)

local localPlayer = Players.LocalPlayer

print(string.format("[%s] client booting untuk %s", Config.GAME_NAME, localPlayer.Name))

-- MatchStore disambung PALING AWAL. Server menyiarkan `MatchState` secara
-- berkala, tapi siaran pertama bisa lewat sebelum controller lain siap, dan
-- store inilah yang menyimpannya supaya controller yang start() belakangan
-- tetap melihat state terkini.
MatchStore.start()
ProfileStore.start()

-- Dua SoundGroup yang volumenya mengikuti pengaturan pemain. Dijalankan tepat
-- setelah ProfileStore karena dia membacanya, dan SEBELUM controller efek
-- supaya suara pertama -- kalau nanti ada -- sudah masuk kelompok yang
-- volumenya benar.
--
-- Pengaturannya sendiri cuma bisa diubah di place lobby. Di sini dia dibaca
-- saja, lewat data pemain yang ikut berpindah place.
SoundVolumes.start()

-- Pengumuman dan musik arena. Dijalankan SETELAH SoundVolumes, dan itu syarat:
-- suara yang dibuat sebelum kelompoknya ada akan berbunyi di volume penuh,
-- mengabaikan slider yang sudah disetel pemain.
AudioController.start()

-- Animator dijalankan lebih dulu daripada controller UI. Bukan soal urutan
-- yang rapi: dia menyambung `Players.PlayerAdded`, dan pemain yang sudah ada
-- di server saat client ini masuk ditangani lewat sapuan awal di dalam
-- start(). Menjalankannya belakangan tidak merusak apa pun, tapi karakter yang
-- spawn di sela-sela itu baru teranimasi satu frame kemudian dan kedipannya
-- terlihat saat masuk lobby.
CharacterAnimatorController.start()

-- Kamera sebelum FX, dan itu bukan kerapian: `FxController` me-require
-- `CameraController` untuk memicu guncangan. Dijalankan terbalik, guncangan
-- pertama bisa tiba sebelum kamera punya nilai awalnya dan hasilnya satu
-- sentakan di frame pertama match.
CameraController.start()
FxController.start()

StanceController.start()

-- `LobbyController` dan `LeaderboardController` TIDAK ADA LAGI di place ini.
-- Keduanya pindah ke place lobby bersama layarnya: panel senjata, tombol siap,
-- pilihan kesulitan, dan papan wave tertinggi semuanya terjadi sebelum pemain
-- berangkat. Place ini cuma menjalankan match, jadi yang tersisa HUD, input,
-- toko match, dan layar hasil.
HudController.start()
InputController.start()
AimGuideController.start()
ResultController.start()
AbilityBarController.start()
FormController.start()

-- Layar tunggu respawn. Boleh di mana saja dalam urutan ini: dia cuma
-- menyambung `CharacterAdded` milik pemain lokal dan tidak dibaca controller
-- lain. Ditaruh sesudah HUD supaya DisplayOrder-nya yang menentukan apa yang
-- di atas apa, bukan urutan pembuatan ScreenGui-nya.
DeathController.start()
InfoCardController.start()
TutorialController.start()

-- `EnemyHit` dulu disambung di file ini sebagai listener kosong, menunggu
-- FxController yang belum ada. FxController sekarang ada dan dialah yang
-- memegang remote itu, jadi listener kosongnya dihapus, dua listener untuk
-- satu remote berarti tiap musuh kena memicu dua kali, dan yang kedua tidak
-- melakukan apa pun selain membuat orang mengira ada efek yang tidak muncul.

-- Yang tidak berubah: remote ini tetap UNTUK EFEK SAJA. Tidak ada keputusan
-- gameplay yang boleh diambil darinya; HP musuh yang sebenarnya hidup di
-- server.
