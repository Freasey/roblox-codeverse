--!strict
-- Config.luau — konstanta yang dipakai server & client.
-- Aman dibaca client, jadi JANGAN taruh rahasia apapun di sini.

local Settings = require("./Modules/Settings")
local Types = require("./Modules/Types")

local Config = {}

Config.GAME_NAME = "CodeVerse"

-- DataStore
Config.DATASTORE_NAME = "PlayerData_v1" -- naikkan versi kalau skema berubah breaking
Config.AUTOSAVE_INTERVAL = 120 -- detik
Config.SAVE_RETRY_COUNT = 5

-- Lima item Toko Match (Exploit Patch, Overclock, Hotfix, Firewall Block,
-- Scanner Turret) dimatikan. Yang dijual toko sekarang UPGRADE SENJATA, dan
-- dua toko di satu panel cuma akan berebut cash yang sama.
--
-- Flag, bukan penghapusan: definisi item, aturan belinya, efeknya, dan unit
-- test-nya semuanya masih benar dan masih lulus. Yang mati pintunya -- di
-- server, bukan cuma di client, karena fitur yang masih bisa dibeli lewat
-- remote bukan fitur yang dimatikan.
--
-- Satu akibat yang perlu disadari: mekanik sandera boss Locker menyandera
-- upgrade TIM yang dibeli dari kelima item ini. Tanpa item, tidak ada yang
-- bisa disandera, jadi mekanik andalannya jadi hampa sampai dia diarahkan ke
-- sesuatu yang lain. Lihat docs/STATUS.md.
Config.MATCH_SHOP_ITEMS_ENABLED = false

-- Match
--
-- MAX_PLAYERS adalah angka yang DIASUMSIKAN rancangan (jumlah musuh per wave
-- dan hadiah koin dihitung per pemain, dan keduanya diuji sampai 4), tapi dia
-- TIDAK menegakkan apa pun: batas pemain sungguhan ada di Game Settings ->
-- Players -> Max Players di place-nya, dan itu setelan place yang tidak
-- dikelola Rojo maupun file ini. Jangan tambahkan kode yang mencoba menyetelnya
-- saat runtime -- yang perlu dilakukan sekali adalah menyetelnya di Studio
-- setelah publish pertama (docs/STATUS.md bagian 5.1).
Config.MAX_PLAYERS = 4
Config.LAST_WAVE = 10

-- Dua place, dan ID-nya HARUS diisi tangan sesudah publish pertama.
--
-- Alurnya sekarang menyeberangi server: pemain masuk ke place lobby, membuat
-- atau ikut room di sana, lalu seluruh room di-teleport ke server privat di
-- place arena. Teleport butuh ID numerik tujuan, dan ID itu baru ada setelah
-- place-nya terbit di roblox.com -- tidak ada cara menurunkannya dari kode,
-- dari nama, atau dari file .rbxl.
--
-- Nol berarti BELUM DIISI, dan itu diperiksa saat boot, bukan saat pemain
-- pertama menekan tombol berangkat. Bedanya besar: yang pertama kelihatan di
-- Output begitu server naik, yang kedua kelihatan sebagai tombol yang diam
-- tanpa sebab di tengah playtest bersama teman.
--
-- Kenapa di sini, bukan di Game Settings atau di atribut place: nilainya
-- dibaca DUA place yang berbeda, dan satu-satunya hal yang pasti sama di
-- keduanya adalah isi `src/shared` yang di-mount kedua project Rojo.
Config.LOBBY_PLACE_ID = 110351970935882
Config.ARENA_PLACE_ID = 127177469194073

-- Nama MemoryStore yang memetakan kode room ke reservasi server.
--
-- MemoryStore, bukan DataStore, dan itu bukan pilihan rasa: kode room hidup
-- beberapa menit lalu mati, dibaca dari server mana pun, dan ditulis lebih
-- sering daripada kuota tulis DataStore sanggup. MemoryStore memang untuk itu,
-- dan isinya hilang sendiri lewat `expiration` tanpa perlu ada yang menyapu.
Config.ROOM_STORE_NAME = "Rooms_v1"

-- Umur satu entri room di MemoryStore, detik.
--
-- 900 detik (15 menit) dihitung dari kasus terburuk yang wajar: host membuat
-- room lalu menunggu temannya yang masih loading game, bukan dari berapa lama
-- orang betah menunggu. Lebih pendek dari ini dan room bisa hilang di bawah
-- kaki host yang sedang mengetik kode untuk temannya di chat.
Config.ROOM_TTL_SECONDS = 900

-- Flag dev: semua senjata dianggap dimiliki, level 1 untuk yang belum dibeli.
--
-- Gunanya mencoba tiga senjata (dan nanti sembilan alur upgrade) tanpa lebih
-- dulu mengumpulkan 1.500 koin dan lima material drop boss. Harus `false` di
-- repo; ini knob yang disetel sementara di mesin sendiri, bukan setelan game.
--
-- Hidup di MEMORI saja, dan itu syarat, bukan selera. Jalan pintas yang
-- menggoda adalah menulis ketiga senjata ke `data.weapons` lewat
-- `PlayerDataService.update`, tapi itu masuk DataStore -- dan sesudahnya tidak
-- ada satu pun cara membedakan senjata hasil flag dev dari senjata yang
-- benar-benar dibeli pemain. Akun yang dipakai mencoba jadi akun yang
-- progresnya rusak permanen, dan rusaknya tidak kelihatan sampai flag-nya
-- dimatikan.
--
-- Dibaca lewat satu pintu: `ProgressionRules.ownedWeapons`. Flag ini TIDAK
-- di-require modul murni mana pun; nilainya dikirim sebagai argumen, sama
-- seperti `priceGrowth` di `ShopRules`, supaya test bisa menguji kedua
-- keadaannya tanpa menyentuh konstanta global.
Config.DEV_ALL_WEAPONS = false

-- Memaksa satu bentuk senjata keluarga Wrench sejak wave 1, melewati lima
-- pilihan stat yang biasanya menentukannya.
--
-- Ada karena tanpa itu, mengubah satu angka pada serangan palu berarti
-- memainkan empat wave lebih dulu untuk melihat akibatnya -- setiap kali.
-- Isinya id bentuk ("weapon_hammer", "weapon_rod", "weapon_shield"); string
-- kosong berarti mati.
--
-- Sama seperti `DEV_ALL_WEAPONS`: hidup di memori saja, tidak pernah menyentuh
-- DataStore, dan TIDAK PERNAH ikut ter-commit dalam keadaan hidup. Satu build
-- yang ter-publish dengan flag ini berisi membuat semua pemain melewati
-- seluruh sistem pilihan tanpa ada yang tahu kenapa.
Config.DEV_FORCE_FORM = ""

-- Skema data default untuk player baru.
-- Tambah field baru di sini; data lama otomatis diisi default (lihat reconcile
-- di Modules/DataSchema.luau). Tidak perlu naik DATASTORE_NAME selama yang
-- ditambah cuma field baru.
--
-- Tipenya dianotasi manual, BUKAN `typeof(Config.DEFAULT_DATA)`: inferensi
-- bikin `weapons` cuma punya key `weapon_starter` dan `materials` jadi tabel
-- kosong tanpa tipe, dua-duanya error di mode strict. Lihat bagian 3.1.
Config.DEFAULT_DATA = {
	schemaVersion = 1,
	coins = 0, -- koin permanen
	level = 1,
	xp = 0,
	playtimeSeconds = 0,
	lastLogin = 0,

	equippedWeapon = "weapon_starter",
	weapons = { -- [weaponId] = { level = number, path = string }
		-- `path = "none"` eksplisit, bukan dibiarkan kosong: nil tidak bertahan
		-- di JSON DataStore. Lihat `Types.WeaponSave`.
		--
		-- KETIGA SENJATA TERBUKA SEJAK AWAL, SEMENTARA (permintaan Daffa,
		-- 2026-10-25). Upgrade TETAP bayar koin; yang dimatikan cuma pintu
		-- masuknya, bukan ekonominya.
		--
		-- Dilakukan di sini, bukan lewat `Config.DEV_ALL_WEAPONS`, dan bedanya
		-- bukan gaya: flag itu memberi senjata di MEMORI saja, jadi senjatanya
		-- bisa dipakai tapi `canUpgrade` -- yang membaca `data.weapons`
		-- langsung -- tetap menolaknya. Hasilnya senjata gratis yang tidak bisa
		-- di-upgrade sama sekali, yaitu separuh dari yang diminta. Lewat
		-- DEFAULT_DATA, `DataSchema.reconcile` menuliskannya ke data pemain,
		-- jadi senjatanya benar-benar dimiliki: bisa dipakai, bisa di-upgrade,
		-- dan ikut tersimpan.
		--
		-- Konsekuensi yang harus disadari sebelum ini dibalikkan: begitu data
		-- pernah tersimpan, ketiga senjata itu sudah ada di DataStore dan tidak
		-- ada cara membedakannya dari senjata yang dibeli. Menghapus dua baris
		-- di bawah TIDAK mengambilnya kembali; yang mengambilnya cuma menaikkan
		-- `Config.DATASTORE_NAME`. Hari ini biayanya nol karena place-nya belum
		-- pernah di-publish dan tidak ada yang tersimpan sama sekali.
		--
		-- `acquire` di `Weapons.luau` sengaja TIDAK disentuh: harga 1.500 dan
		-- resep craft-nya masih benar dan menunggu dinyalakan lagi. Yang
		-- terjadi sekarang cuma `canBuy`/`canCraft` tidak pernah tercapai
		-- karena senjatanya sudah dimiliki lebih dulu.
		weapon_starter = { level = 1, path = "none" },
		weapon_ranged = { level = 1, path = "none" },
		weapon_boss_a = { level = 1, path = "none" },
	},
	materials = {}, -- [materialId] = jumlah
	unlockedDifficulties = { normal = true },
	clears = {}, -- [difficultyId] = true
	-- [weaponId] = true untuk tiap bentuk wave 5 yang pernah dipegang.
	-- Kosong di sini sudah cukup untuk migrasi: `DataSchema.reconcile`
	-- menuliskan field yang hilang ke data pemain lama dari tabel ini.
	formsUsed = {},
	stats = {
		highestWave = 0,
		matchesPlayed = 0,
		wins = 0,
	},

	-- Pengaturan audio dan efek.
	--
	-- Nilainya DISALIN dari `Settings.DEFAULTS` di `Settings.luau`, bukan
	-- ditulis ulang di sini -- supaya mengubah default volume tidak perlu
	-- diingat di dua tempat. Yang menuliskannya ke data pemain lama
	-- `DataSchema.reconcile`, yang mengisi field yang belum ada tanpa menimpa
	-- yang sudah ada.
	settings = Settings.DEFAULTS,
} :: Types.PlayerData

-- Alias supaya kode lama yang memakai `Config.PlayerData` tetap jalan.
export type PlayerData = Types.PlayerData

return Config
