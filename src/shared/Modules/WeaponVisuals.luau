--!strict
-- WeaponVisuals.luau: bentuk senjata yang dipegang pemain.
--
-- Modul murni, pola yang sama dengan EnemyVisuals: angka
-- dan warna saja, `shape`/`material` sebagai string, dirakit jadi Part oleh
-- WeaponService di server.
--
-- KENAPA SENJATA PERLU TERLIHAT SAMA SEKALI
--
-- Uji kena di game ini sepenuhnya geometris: kerucut untuk jarak dekat,
-- silinder di sekitar garis bidik untuk jarak jauh (HitTest.luau). Tidak ada
-- satu pun bagian kode yang membaca Part senjata. Jadi senjata yang terlihat
-- memang TIDAK berpengaruh apa pun pada gameplay, dan itu justru alasannya
-- dibuat belakangan.
--
-- Tapi ketiadaannya punya harga yang nyata: pemain tidak punya cara mengetahui
-- senjata apa yang sedang dipegangnya, dan tidak punya cara mengetahui senjata
-- apa yang dipegang rekan setimnya. Pada game yang seluruh progresnya adalah
-- tiga senjata dengan sembilan alur upgrade, itu kehilangan yang besar.
--
-- Semua ukuran dalam stud, offset relatif terhadap TELAPAK TANGAN KANAN.
-- Sumbu tangan mengikuti sumbu badan: +X kanan, +Y atas, -Z depan.

local WeaponVisuals = {}

export type Piece = {
	name: string,
	shape: string, -- "Block" | "Ball" | "Cylinder"
	size: Vector3,
	offset: Vector3,
	rotation: Vector3?,
	color: Color3,
	material: string,
	transparency: number?,
}

export type Weapon = {
	id: string,
	name: string,
	kind: string, -- "melee" | "ranged" -- menentukan animasi serangannya
	-- Titik moncong, relatif terhadap telapak tangan. Dipakai client untuk
	-- menempatkan kilatan tembakan; senjata jarak dekat memakainya sebagai
	-- ujung alat.
	muzzle: Vector3,
	pieces: { Piece },
}

-- Nama ketiga senjata baru belum dikunci, jadi id-nya ditaruh di sini: kalau
-- berubah, satu baris di file ini dan satu baris di Weapons.luau, bukan
-- pencarian teks ke seluruh tabel.
local ID_HAMMER = "weapon_hammer"
local ID_ROD = "weapon_rod"
local ID_SHIELD = "weapon_shield"

-- TATA BAHASA DUA TINGKAT
--
-- Arena bisa berisi dua belas siluet sekaligus: tiga keluarga senjata, masing-
-- masing satu bentuk dasar dan tiga bentuk wave 5 (`Families.luau`). Pemain
-- yang melihat rekannya di lane seberang harus bisa menjawab DUA pertanyaan
-- dalam satu kedipan mata, bukan satu: dia pegang keluarga apa, dan dia
-- berperan apa.
--
--   Tingkat pertama, KELUARGA, dibawa bentuknya. Perkakas bergagang, pistol
--   berlaras, atau pelontar bertabung gemuk.
--
--   Tingkat kedua, PERAN, dibawa warna aksen neon:
--     WARM   damage      ACCENT  speed      GUARD  bertahan
--     tanpa neon sama sekali: bentuk dasar, yang dipegang sebelum memilih
--
-- KENAPA BENTUK DASAR TIDAK MENYALA
--
-- Sampai 20 Desember 2026 ketiga bentuk dasar punya aksen neon, dan itu
-- mematahkan tingkat kedua sebelum baris pertamanya ditulis: oranye berarti
-- damage DAN Fork Bomb dasar, biru berarti speed DAN dua bentuk dasar. Warna
-- yang kadang berarti peran dan kadang tidak bukan tata bahasa, itu dekorasi
-- yang menyamar jadi informasi -- dan informasi yang kadang bohong lebih buruk
-- daripada tidak ada informasi sama sekali.
--
-- Jadi neon ketiga bentuk dasar dicabut, dan ternyata itu punya arti sendiri:
-- evolusi di wave 5 secara harfiah menyalakan lampunya. Yang hilang cuma makna
-- yang sudah mati lebih dulu -- oranye Fork Bomb dulu menandakan senjata hasil
-- crafting material boss, dan dia sudah jadi senjata gratis yang dimiliki
-- semua orang sejak lama.
--
-- GUARD bukan warna baru untuk PEMAIN, cuma baru untuk file ini: angkanya
-- persis `ZONE_COLOR` di CombatService, warna zona yang tertinggal di tanah,
-- jadi hijau di game ini sudah berarti "wilayah yang dipegang". WARM pun persis
-- `BLAST_COLOR`-nya. Dua-duanya kebetulan sudah berarti hal yang diminta
-- tingkat kedua.
local STEEL = Color3.fromRGB(58, 64, 76)
local DARK = Color3.fromRGB(26, 30, 38)
local ACCENT = Color3.fromRGB(0, 212, 255)
local WARM = Color3.fromRGB(255, 160, 50)
local GUARD = Color3.fromRGB(80, 230, 140)

local WEAPONS: { [string]: Weapon } = {
	-- Patch Wrench, kunci pas besar. Senjata jarak dekat, dan bentuknya
	-- memang alat tukang, bukan pedang: tim ini teknisi IT, dan senjatanya
	-- harus terbaca sebagai perkakas yang diambil dari sabuk alat.
	weapon_starter = {
		id = "weapon_starter",
		name = "Patch Wrench",
		kind = "melee",
		muzzle = Vector3.new(0, 0, -3.1),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.42, 0.42, 1.8),
				offset = Vector3.new(0, 0, -0.5),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Shaft",
				shape = "Block",
				size = Vector3.new(0.34, 0.34, 1.6),
				offset = Vector3.new(0, 0, -1.9),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "HeadLeft",
				shape = "Block",
				size = Vector3.new(0.34, 1.1, 0.5),
				offset = Vector3.new(-0.38, 0, -2.8),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "HeadRight",
				shape = "Block",
				size = Vector3.new(0.34, 1.1, 0.5),
				offset = Vector3.new(0.38, 0, -2.8),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "HeadBack",
				shape = "Block",
				size = Vector3.new(1.1, 1.1, 0.4),
				offset = Vector3.new(0, 0, -2.45),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Charge",
				shape = "Block",
				size = Vector3.new(0.2, 0.2, 1.2),
				offset = Vector3.new(0, 0.25, -1.9),
				color = STEEL,
				material = "Metal",
			},
		},
	},

	-- Packet Rifle, senapan panjang. Jangkauan 60 stud, paling sering dipakai,
	-- jadi siluetnya dibuat paling panjang: pemain di seberang arena harus bisa
	-- menebak jangkauan rekannya dari bentuk senjatanya saja.
	weapon_ranged = {
		id = "weapon_ranged",
		name = "Packet Rifle",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.1, -4.2),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.38, 0.9, 0.5),
				offset = Vector3.new(0, -0.3, 0),
				rotation = Vector3.new(14, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Receiver",
				shape = "Block",
				size = Vector3.new(0.5, 0.75, 2.4),
				offset = Vector3.new(0, 0.26, -1.1),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Barrel",
				shape = "Cylinder",
				size = Vector3.new(2.6, 0.3, 0.3),
				offset = Vector3.new(0, 0.3, -3),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Scope",
				shape = "Block",
				size = Vector3.new(0.26, 0.3, 1),
				offset = Vector3.new(0, 0.72, -1.2),
				color = DARK,
				material = "Metal",
			},
			{
				name = "ScopeLens",
				shape = "Block",
				size = Vector3.new(0.18, 0.2, 0.12),
				offset = Vector3.new(0, 0.72, -1.72),
				-- Kaca gelap, bukan neon: lensa yang tidak menyala masih
				-- terbaca sebagai lensa, sementara lensa yang menyala terbaca
				-- sebagai peran yang tidak dia punya.
				color = DARK,
				material = "Glass",
			},
			{
				name = "Magazine",
				shape = "Block",
				size = Vector3.new(0.34, 0.8, 0.55),
				offset = Vector3.new(0, -0.28, -1),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Rail",
				shape = "Block",
				size = Vector3.new(0.14, 0.14, 2),
				offset = Vector3.new(0.28, 0.3, -1.4),
				color = STEEL,
				material = "Metal",
			},
		},
	},

	-- Fork Bomb, pelontar. Senjata hasil crafting dari material boss, jadi
	-- bentuknya sengaja paling tidak rapi di antara ketiganya: tabung gemuk,
	-- bukan garis lurus. Pemain harus bisa melihat dari jauh bahwa seseorang di
	-- timnya sudah sampai ke senjata boss.
	weapon_boss_a = {
		id = "weapon_boss_a",
		name = "Fork Bomb",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.15, -3.4),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.4, 0.95, 0.5),
				offset = Vector3.new(0, -0.32, 0.1),
				rotation = Vector3.new(12, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Drum",
				shape = "Cylinder",
				size = Vector3.new(1.1, 1.3, 1.3),
				offset = Vector3.new(0, 0.3, -1),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Tube",
				shape = "Cylinder",
				size = Vector3.new(2.3, 0.72, 0.72),
				offset = Vector3.new(0, 0.32, -2.5),
				rotation = Vector3.new(0, 90, 0),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Charge1",
				shape = "Ball",
				size = Vector3.new(0.45, 0.45, 0.45),
				offset = Vector3.new(0.45, 0.72, -1),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Charge2",
				shape = "Ball",
				size = Vector3.new(0.45, 0.45, 0.45),
				offset = Vector3.new(-0.45, 0.72, -1),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "MuzzleRing",
				shape = "Cylinder",
				size = Vector3.new(0.25, 0.95, 0.95),
				offset = Vector3.new(0, 0.32, -3.4),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
		},
	},

	-- Hotfix Hammer. Palu godam dua tangan, dan ukurannya memang sebesar itu:
	-- 6.6 stud dari telapak tangan ke muka pemukul, lebih panjang dari tinggi
	-- pemainnya sendiri, dengan kepala 2.5 stud — setengah tinggi badan.
	--
	-- Ini melanggar aturan "panjang siluet = jangkauan" paling keras di
	-- seluruh file, dan dilanggar sadar. Yang menahan salah baca adalah
	-- perbandingan tebal: gagangnya 0.42 stud dan kepalanya 2.1, rasio lima
	-- kali lipat yang tidak dipunyai satu pun senjata jarak jauh. Dari jauh
	-- yang terbaca bukan "senjata panjang", tapi "bongkahan di ujung galah".
	--
	-- Semua massanya ditaruh di ujung terjauh, bukan dibagi rata sepanjang
	-- gagang. Itu yang membuat ayunannya terbaca berat sebelum animasi apa pun
	-- dipasang.
	[ID_HAMMER] = {
		id = ID_HAMMER,
		name = "Hotfix Hammer",
		kind = "melee",
		muzzle = Vector3.new(0, 0, -6.6),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.5, 0.5, 1.6),
				offset = Vector3.new(0, 0, -0.5),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Haft",
				shape = "Block",
				size = Vector3.new(0.42, 0.42, 3.4),
				offset = Vector3.new(0, 0, -2.9),
				color = STEEL,
				material = "Metal",
			},
			-- Kerah di pertemuan galah dan kepala. Tanpa ini kepalanya
			-- terlihat menempel begitu saja; dengan ini ada transisi tebal
			-- yang membuat kepalanya terbaca sebagai beban.
			{
				name = "Collar",
				shape = "Block",
				size = Vector3.new(0.75, 0.75, 0.5),
				offset = Vector3.new(0, 0, -4.35),
				color = DARK,
				material = "Metal",
			},
			{
				name = "HeadCore",
				shape = "Block",
				size = Vector3.new(1.9, 2.3, 1.9),
				offset = Vector3.new(0, 0, -5.4),
				color = STEEL,
				material = "Metal",
			},
			-- Muka pemukul sedikit lebih besar dari kepalanya, supaya ujungnya
			-- punya bibir yang terbaca dari samping.
			{
				name = "Face",
				shape = "Block",
				size = Vector3.new(2.1, 2.5, 0.3),
				offset = Vector3.new(0, 0, -6.45),
				color = DARK,
				material = "Metal",
			},
			-- Sirip di punggung kepala. Menambah tinggi di satu sisi saja,
			-- jadi siluetnya tidak simetris atas-bawah seperti rahang kunci
			-- pas, dan arah ayunannya terbaca.
			{
				name = "Fin",
				shape = "Block",
				size = Vector3.new(1.4, 0.6, 1.0),
				offset = Vector3.new(0, 1.4, -5.4),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Charge",
				shape = "Block",
				size = Vector3.new(0.2, 0.2, 2.4),
				offset = Vector3.new(0, 0.3, -2.9),
				-- Bentuk damage, jadi WARM. Dulu ACCENT, dan itu benar selama
				-- biru belum berarti apa-apa.
				color = WARM,
				material = "Neon",
				transparency = 0.2,
			},
		},
	},

	-- Debug Rod. Toya panjang, dan dipegang di sepertiga belakangnya seperti
	-- toya betulan: batangnya menjulur 6 stud ke depan DAN 1.6 stud ke
	-- belakang telapak tangan. Buntut di belakang punggung itu yang membuat
	-- bentuknya langsung terbaca sebagai toya, bukan sebagai tombak.
	--
	-- Kebalikan Hammer: cepat, ringan, satu target. Siluetnya garis lurus
	-- paling tipis di keluarganya — badan 0.22 stud, seperlima tebal galah
	-- palu, padahal panjang totalnya mirip.
	--
	-- Ini satu-satunya senjata yang neon-nya dominan, dan itu memang
	-- permintaannya. Tapi neon-nya tetap ditempel pada badan yang punya
	-- bentuk: inti Metal tipis, selongsong neon di atasnya, pegangan gelap
	-- yang memotong cahayanya di tengah, dan tutup baja di kedua ujung. Balok
	-- Neon polos akan hilang jadi garis tanpa arah begitu dilihat dari jauh.
	[ID_ROD] = {
		id = ID_ROD,
		name = "Debug Rod",
		kind = "melee",
		muzzle = Vector3.new(0, 0, -6.0),
		pieces = {
			-- Cylinder sumbunya di X (lihat Drum/Tube pada Fork Bomb), jadi
			-- semua potongan toya ini diputar 90 derajat di Y supaya sumbunya
			-- mengarah ke depan.
			{
				name = "Shaft",
				shape = "Cylinder",
				size = Vector3.new(7.2, 0.22, 0.22),
				offset = Vector3.new(0, 0, -2),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Sleeve",
				shape = "Cylinder",
				size = Vector3.new(6, 0.3, 0.3),
				offset = Vector3.new(0, 0, -2),
				rotation = Vector3.new(0, 90, 0),
				color = ACCENT,
				material = "Neon",
				transparency = 0.1,
			},
			-- Pegangan gelap persis di telapak tangan. Selain menandai di mana
			-- toya ini dipegang, dia memotong garis cahaya jadi dua ruas tak
			-- sama panjang, dan dari situ arah depannya terbaca.
			{
				name = "Grip",
				shape = "Cylinder",
				size = Vector3.new(1.1, 0.44, 0.44),
				offset = Vector3.new(0, 0, -0.1),
				rotation = Vector3.new(0, 90, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "CapFront",
				shape = "Cylinder",
				size = Vector3.new(0.5, 0.46, 0.46),
				offset = Vector3.new(0, 0, -5.4),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "CapBack",
				shape = "Cylinder",
				size = Vector3.new(0.42, 0.44, 0.44),
				offset = Vector3.new(0, 0, 1.4),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Tip",
				shape = "Ball",
				size = Vector3.new(0.38, 0.38, 0.38),
				offset = Vector3.new(0, 0, -5.85),
				color = ACCENT,
				material = "Neon",
			},
		},
	},

	-- Firewall Shield. Satu-satunya dari ketiganya yang bukan tongkat, dan itu
	-- justru kelebihannya: bundar di antara lima bentuk memanjang terbaca
	-- dalam sekejap.
	--
	-- Mukanya menghadap KANAN, bukan ke depan. Semua Cylinder lain di file ini
	-- diputar (0, 90, 0) supaya sumbunya ke depan; perisai ini justru satu-
	-- satunya yang memakai sumbu asli Cylinder — sumbu X — jadi `rotation`-nya
	-- memang sengaja tidak diisi. Hasilnya perisai dibawa menempel di sisi
	-- luar lengan kanan, muka ke luar dan pegangan ke arah badan, bukan
	-- melayang seperti piring di depan telapak tangan.
	--
	-- Karena bentuknya lebar bukan panjang, aturan "panjang = jangkauan" tidak
	-- berlaku di sini: muzzle-nya cuma 1.55 stud, tapi mukanya 2.7 stud dan
	-- tidak ada senjata lain yang punya siluet selebar itu.
	--
	-- Diameternya dibatasi 2.9 (pelek) dan dinaikkan 0.25 stud dari telapak
	-- tangan karena alasan yang bukan estetika: pada percobaan pertama mukanya
	-- 3.2 dan tepi bawahnya menyentuh lantai saat pemain berdiri.
	[ID_SHIELD] = {
		id = ID_SHIELD,
		name = "Firewall Shield",
		kind = "melee",
		muzzle = Vector3.new(0.5, 0.25, -1.55),
		pieces = {
			-- Bibir pelek sedikit lebih besar dari mukanya, supaya tepinya
			-- tetap terbaca waktu perisainya dilihat dari depan, yaitu waktu
			-- cakramnya menipis jadi garis.
			{
				name = "Rim",
				shape = "Cylinder",
				size = Vector3.new(0.18, 2.9, 2.9),
				offset = Vector3.new(0.42, 0.25, -0.1),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Face",
				shape = "Cylinder",
				size = Vector3.new(0.24, 2.7, 2.7),
				offset = Vector3.new(0.4, 0.25, -0.1),
				color = STEEL,
				material = "Metal",
			},
			-- Dua lingkaran sepusat sebagai motif. Masing-masing maju sedikit
			-- ke KANAN dari yang di belakangnya supaya betul-betul terlihat
			-- bertingkat, bukan saling tenggelam.
			{
				name = "RingOuter",
				shape = "Cylinder",
				size = Vector3.new(0.14, 2, 2),
				offset = Vector3.new(0.56, 0.25, -0.1),
				color = DARK,
				material = "Metal",
			},
			{
				name = "RingInner",
				shape = "Cylinder",
				size = Vector3.new(0.14, 1.25, 1.25),
				offset = Vector3.new(0.62, 0.25, -0.1),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Core",
				shape = "Cylinder",
				size = Vector3.new(0.16, 0.66, 0.66),
				offset = Vector3.new(0.68, 0.25, -0.1),
				-- Bentuk bertahan, jadi GUARD.
				color = GUARD,
				material = "Neon",
			},
			-- Pegangan di sisi dalam, satu-satunya potongan di sebelah kiri
			-- muka perisai. Dia yang membuat perisainya terbaca dipegang,
			-- bukan menempel sendiri di telapak tangan.
			{
				name = "Handle",
				shape = "Block",
				size = Vector3.new(0.5, 0.62, 0.18),
				offset = Vector3.new(0.08, 0.25, -0.1),
				color = DARK,
				material = "SmoothPlastic",
			},
		},
	},

	-- Zero-Day Magnum, bentuk damage keluarga Pistol. Revolver besar, dan
	-- seluruh ukurannya dipilih supaya satu kalimat terbaca dari jauh: sekali
	-- tembak, dan itu cukup.
	--
	-- Patokannya bukan “terlihat kuat” tapi “yang terlihat duluan larasnya,
	-- bukan pegangannya”. Caranya perbandingan, bukan ukuran mutlak: laras
	-- 0.52 stud dan silinder 1 stud menggantung di depan pegangan 0.4 stud,
	-- jadi dua pertiga massanya ada di depan telapak tangan.
	weapon_magnum = {
		id = "weapon_magnum",
		name = "Zero-Day Magnum",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.12, -2.95),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.4, 0.95, 0.52),
				offset = Vector3.new(0, -0.32, 0.05),
				rotation = Vector3.new(16, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Frame",
				shape = "Block",
				size = Vector3.new(0.42, 0.62, 1.1),
				offset = Vector3.new(0, 0.22, -0.55),
				color = DARK,
				material = "Metal",
			},
			-- Silinder peluru yang kelewat besar: diameter 1 stud di senjata
			-- yang panjangnya cuma 3. Ini massa yang membuat larasnya terbaca
			-- sebagai laras, bukan sebagai batang.
			{
				name = "Chamber",
				shape = "Cylinder",
				size = Vector3.new(0.95, 0.9, 0.9),
				offset = Vector3.new(0, 0.24, -0.95),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			-- Laras paling tebal di keluarga pistol: 0.52 lawan 0.34 Honeypot
			-- dan 0.22 Repeater.
			{
				name = "Barrel",
				shape = "Cylinder",
				size = Vector3.new(1.7, 0.52, 0.52),
				offset = Vector3.new(0, 0.26, -2.1),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Underlug",
				shape = "Block",
				size = Vector3.new(0.3, 0.26, 1.4),
				offset = Vector3.new(0, -0.02, -2),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Spur",
				shape = "Block",
				size = Vector3.new(0.22, 0.34, 0.3),
				offset = Vector3.new(0, 0.55, -0.15),
				color = DARK,
				material = "Metal",
			},
			-- Cincin yang melingkari silindernya, bukan titik di badannya:
			-- yang harus menyala adalah bagian yang paling dilihat mata.
			{
				name = "ChamberGlow",
				shape = "Cylinder",
				size = Vector3.new(0.2, 0.98, 0.98),
				offset = Vector3.new(0, 0.24, -0.95),
				rotation = Vector3.new(0, 90, 0),
				color = WARM,
				material = "Neon",
				transparency = 0.2,
			},
		},
	},

	-- Bruteforce Repeater, bentuk speed keluarga Pistol. Pistol yang sudah
	-- dipasangi terlalu banyak hal.
	--
	-- Delapan potongan, dan itu batas atas yang dipakai sadar: dia satu-satunya
	-- senjata yang cirinya SIBUK, bukan berat. Supaya sibuk tidak berubah jadi
	-- gemuk, tiap potongannya justru yang paling kecil di keluarganya -- laras
	-- 0.22 stud, rel 0.14, pembidik 0.1. Bandingkan dengan Magnum yang cuma
	-- tujuh potongan tapi tiap potongannya dua kali lebih tebal.
	weapon_repeater = {
		id = "weapon_repeater",
		name = "Bruteforce Repeater",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.24, -3.3),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.36, 0.85, 0.46),
				offset = Vector3.new(0, -0.3, 0.02),
				rotation = Vector3.new(14, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Frame",
				shape = "Block",
				size = Vector3.new(0.38, 0.5, 1.3),
				offset = Vector3.new(0, 0.2, -0.6),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Barrel",
				shape = "Cylinder",
				size = Vector3.new(2.1, 0.22, 0.22),
				offset = Vector3.new(0, 0.24, -2.25),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Shroud",
				shape = "Block",
				size = Vector3.new(0.26, 0.26, 0.9),
				offset = Vector3.new(0, 0.24, -1.6),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Rail",
				shape = "Block",
				size = Vector3.new(0.14, 0.1, 1.1),
				offset = Vector3.new(0, 0.48, -0.9),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Sight",
				shape = "Block",
				size = Vector3.new(0.1, 0.18, 0.14),
				offset = Vector3.new(0, 0.6, -1.32),
				color = DARK,
				material = "Metal",
			},
			-- Magasin yang turun MELEWATI pegangan: ujung bawahnya 1.17 stud
			-- sedangkan pegangan berhenti di 0.75. Itu satu-satunya potongan
			-- yang menonjol ke bawah di seluruh keluarga pistol.
			{
				name = "MagLong",
				shape = "Block",
				size = Vector3.new(0.3, 1.25, 0.4),
				offset = Vector3.new(0, -0.55, -0.42),
				rotation = Vector3.new(6, 0, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Charge",
				shape = "Block",
				size = Vector3.new(0.1, 0.1, 1),
				offset = Vector3.new(0.2, 0.3, -1.5),
				color = ACCENT,
				material = "Neon",
				transparency = 0.2,
			},
		},
	},

	-- Honeypot, bentuk hp keluarga Pistol, dan yang paling mudah salah dari
	-- keenamnya. Honeypot bukan senjata penembak: dia memasang umpan yang
	-- menarik musuh mendekat. Jadi bentuknya setengah pistol, setengah alat
	-- pasang.
	--
	-- Patokannya harus terlihat seperti alat yang MENARUH sesuatu, bukan alat
	-- yang melubangi sesuatu, dan dua potongan yang membawanya: tabung
	-- pelontar yang mendongak 18 derajat, dan kotak umpan yang menonjol di
	-- sisi kanan. Larasnya sendiri sengaja yang terpendek di keluarga ini
	-- (1.1 stud) supaya dia bukan bagian yang menarik mata duluan.
	weapon_honeypot = {
		id = "weapon_honeypot",
		name = "Honeypot",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.2, -2.35),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.4, 0.9, 0.5),
				offset = Vector3.new(0, -0.3, 0.05),
				rotation = Vector3.new(15, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Frame",
				shape = "Block",
				size = Vector3.new(0.46, 0.56, 1.25),
				offset = Vector3.new(0, 0.2, -0.6),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Barrel",
				shape = "Cylinder",
				size = Vector3.new(1.1, 0.34, 0.34),
				offset = Vector3.new(0, 0.2, -1.78),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			-- Tabung pelontar yang MENGHADAP SEDIKIT KE ATAS, 18 derajat.
			-- Rotasi (18, 90, 0): yang 90 memutar sumbu silinder ke depan,
			-- yang 18 mengangkat ujungnya. Sudut itu yang membuat alat ini
			-- terbaca sebagai penaruh, bukan penembak -- benda yang keluar
			-- dari sana jatuh di tanah, bukan menembus musuh.
			{
				name = "Launcher",
				shape = "Cylinder",
				size = Vector3.new(1, 0.44, 0.44),
				offset = Vector3.new(0, 0.58, -1.35),
				rotation = Vector3.new(18, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "LauncherMouth",
				shape = "Cylinder",
				size = Vector3.new(0.18, 0.56, 0.56),
				offset = Vector3.new(0, 0.74, -1.83),
				rotation = Vector3.new(18, 90, 0),
				color = GUARD,
				material = "Neon",
				transparency = 0.25,
			},
			-- Kotak kecil yang menempel di sisi kanan: umpan yang akan
			-- ditinggalkan di tanah. Dia menonjol ke samping, dan itu
			-- disengaja -- tidak ada satu pun pistol lain yang siluetnya
			-- tidak simetris.
			{
				name = "Pod",
				shape = "Block",
				size = Vector3.new(0.3, 0.44, 0.5),
				offset = Vector3.new(0.34, 0.1, -0.9),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "PodLight",
				shape = "Block",
				size = Vector3.new(0.08, 0.2, 0.26),
				offset = Vector3.new(0.51, 0.1, -0.9),
				color = GUARD,
				material = "Neon",
			},
		},
	},

	-- Kernel Panic, bentuk damage keluarga Granat. Kernel panic adalah saat
	-- inti sistem operasi memutuskan bahwa melanjutkan lebih berbahaya daripada
	-- berhenti, lalu menghentikan semuanya sekaligus. Ledakannya terlebar di
	-- game.
	--
	-- Jadi dia dibuat paling berat di keluarganya lewat satu perbandingan:
	-- tabung 1.45 stud pada badan sepanjang 3 stud. Fork Bomb tabungnya 0.72
	-- pada badan 3.4 -- lebih panjang, tapi separuh tebalnya. Yang terbaca dari
	-- jauh massa tabungnya, bukan pegangannya.
	weapon_panic = {
		id = "weapon_panic",
		name = "Kernel Panic",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.34, -2.5),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.42, 0.95, 0.52),
				offset = Vector3.new(0, -0.34, 0.15),
				rotation = Vector3.new(12, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Breech",
				shape = "Block",
				size = Vector3.new(0.9, 1, 0.95),
				offset = Vector3.new(0, 0.34, -0.45),
				color = DARK,
				material = "Metal",
			},
			-- Diameter 1.45 stud: dua kali tabung Fork Bomb yang 0.72, di
			-- badan yang justru lebih pendek. Itu seluruh idenya.
			{
				name = "Tube",
				shape = "Cylinder",
				size = Vector3.new(1.3, 1.45, 1.45),
				offset = Vector3.new(0, 0.34, -1.62),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Flare",
				shape = "Cylinder",
				size = Vector3.new(0.35, 1.9, 1.9),
				offset = Vector3.new(0, 0.34, -2.42),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			-- Penyangga di bawah tabung. Tidak ada senjata lain yang punya
			-- penyangga, dan itu yang membuat benda ini terbaca nyaris
			-- terlalu besar untuk dipegang satu orang.
			{
				name = "Brace",
				shape = "Block",
				size = Vector3.new(0.26, 0.7, 0.8),
				offset = Vector3.new(0, -0.25, -1.3),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Core",
				shape = "Ball",
				size = Vector3.new(0.6, 0.6, 0.6),
				offset = Vector3.new(0, 0.98, -0.7),
				color = WARM,
				material = "Neon",
			},
			{
				name = "MouthGlow",
				shape = "Cylinder",
				size = Vector3.new(0.16, 1.5, 1.5),
				offset = Vector3.new(0, 0.34, -2.3),
				rotation = Vector3.new(0, 90, 0),
				color = WARM,
				material = "Neon",
				transparency = 0.3,
			},
		},
	},

	-- Botnet Scatter, bentuk speed keluarga Granat. Botnet adalah pasukan mesin
	-- bajakan yang menyerang serentak, jadi bentuknya memang harus terlihat
	-- seperti beberapa benda yang diikat jadi satu, bukan satu benda.
	--
	-- Tiga tabung 0.46 stud dalam susunan segitiga, bukan empat sejajar:
	-- segitiga tetap terbaca sebagai beberapa tabung dari sudut mana pun,
	-- sementara empat yang disusun kotak menyatu jadi satu balok begitu
	-- dilihat dari samping.
	weapon_botnet = {
		id = "weapon_botnet",
		name = "Botnet Scatter",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.3, -2.6),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.4, 0.92, 0.5),
				offset = Vector3.new(0, -0.32, 0.12),
				rotation = Vector3.new(12, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Receiver",
				shape = "Block",
				size = Vector3.new(0.85, 0.85, 0.9),
				offset = Vector3.new(0, 0.3, -0.5),
				color = DARK,
				material = "Metal",
			},
			{
				name = "TubeTop",
				shape = "Cylinder",
				size = Vector3.new(1.7, 0.5, 0.5),
				offset = Vector3.new(0, 0.72, -1.7),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "TubeLeft",
				shape = "Cylinder",
				size = Vector3.new(1.7, 0.5, 0.5),
				offset = Vector3.new(-0.4, 0.08, -1.7),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "TubeRight",
				shape = "Cylinder",
				size = Vector3.new(1.7, 0.5, 0.5),
				offset = Vector3.new(0.4, 0.08, -1.7),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			-- Ikatan yang menahan ketiga tabung. Tanpa dia ketiganya terbaca
			-- sebagai satu tabung gemuk dari jauh, dan seluruh idenya hilang.
			{
				name = "Clamp",
				shape = "Block",
				size = Vector3.new(1.08, 1.05, 0.22),
				offset = Vector3.new(0, 0.32, -2.2),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Glow",
				shape = "Block",
				size = Vector3.new(0.7, 0.1, 0.5),
				offset = Vector3.new(0, 0.3, -0.98),
				color = ACCENT,
				material = "Neon",
				transparency = 0.2,
			},
		},
	},

	-- Sandbox Charge, bentuk hp keluarga Granat. Sandbox adalah wadah terisolasi
	-- tempat kode mencurigakan dijalankan supaya kalau dia jahat, yang rusak
	-- cuma wadahnya.
	--
	-- Jadi senjata ini satu-satunya yang ujungnya KOSONG: bukan laras tertutup,
	-- melainkan rangka terbuka empat rel dengan cincin di depannya, dan 1.1
	-- stud udara di dalamnya. Ruang kosong itu tanda pengenalnya, dan moncongnya
	-- sengaja ditaruh DI DALAM kurungan supaya kilatan tembakannya muncul di
	-- tengah ruang itu.
	--
	-- Delapan potongan, sama dengan Repeater, dan alasannya berbeda: kurungan
	-- yang terbaca butuh empat rel, dan tidak ada cara menggambar rangka
	-- terbuka dengan potongan lebih sedikit tanpa dia berubah jadi corong.
	weapon_sandbox = {
		id = "weapon_sandbox",
		name = "Sandbox Charge",
		kind = "ranged",
		muzzle = Vector3.new(0, 0.3, -2.45),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.42, 0.92, 0.5),
				offset = Vector3.new(0, -0.32, 0.12),
				rotation = Vector3.new(12, 0, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Breech",
				shape = "Block",
				size = Vector3.new(0.8, 0.9, 1),
				offset = Vector3.new(0, 0.3, -0.55),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Mouth",
				shape = "Cylinder",
				size = Vector3.new(0.3, 0.8, 0.8),
				offset = Vector3.new(0, 0.3, -1.2),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "CageTopLeft",
				shape = "Block",
				size = Vector3.new(0.1, 0.1, 1.3),
				offset = Vector3.new(-0.38, 0.6, -1.95),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "CageTopRight",
				shape = "Block",
				size = Vector3.new(0.1, 0.1, 1.3),
				offset = Vector3.new(0.38, 0.6, -1.95),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "CageLowLeft",
				shape = "Block",
				size = Vector3.new(0.1, 0.1, 1.3),
				offset = Vector3.new(-0.38, 0, -1.95),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "CageLowRight",
				shape = "Block",
				size = Vector3.new(0.1, 0.1, 1.3),
				offset = Vector3.new(0.38, 0, -1.95),
				color = STEEL,
				material = "Metal",
			},
			-- Cincin hijau di ujung kurungan. Dia bukan hiasan: dia yang
			-- MENGGAMBAR ruang kosongnya. Empat rel setebal 0.1 stud sendirian
			-- terlalu tipis untuk terbaca dari 60 stud, dan tanpa cincin ini
			-- ujung senjatanya cuma terlihat kosong, bukan terlihat sebagai
			-- kurungan.
			{
				name = "CageRing",
				shape = "Cylinder",
				size = Vector3.new(0.14, 1.08, 1.08),
				offset = Vector3.new(0, 0.3, -2.55),
				rotation = Vector3.new(0, 90, 0),
				color = GUARD,
				material = "Neon",
				transparency = 0.25,
			},
		},
	},
}

function WeaponVisuals.get(weaponId: string): Weapon?
	return WEAPONS[weaponId]
end

function WeaponVisuals.kindOf(weaponId: string): string
	local weapon = WEAPONS[weaponId]
	-- Jatuh ke "melee" untuk id tak dikenal, bukan error: nilainya cuma
	-- menentukan animasi mana yang diputar, dan animasi yang keliru jauh lebih
	-- ringan akibatnya daripada controller yang berhenti jalan.
	return if weapon ~= nil then weapon.kind else "melee"
end

function WeaponVisuals.validate(knownIds: { string }): (boolean, string?)
	for _, id in knownIds do
		if WEAPONS[id] == nil then
			return false, string.format("senjata '%s' tidak punya bentuk", id)
		end
	end

	for id, weapon in WEAPONS do
		if weapon.kind ~= "melee" and weapon.kind ~= "ranged" then
			return false, string.format("%s memakai kind tak dikenal: %s", id, weapon.kind)
		end
		if #weapon.pieces == 0 then
			return false, string.format("%s tidak punya satu pun potongan", id)
		end

		local seen: { [string]: boolean } = {}
		for _, piece in weapon.pieces do
			if seen[piece.name] then
				return false, string.format("%s punya dua potongan bernama %s", id, piece.name)
			end
			seen[piece.name] = true
			if piece.shape ~= "Block" and piece.shape ~= "Ball" and piece.shape ~= "Cylinder" then
				return false,
					string.format("%s/%s shape tak dikenal: %s", id, piece.name, piece.shape)
			end
		end

		-- Moncong harus ada DI DEPAN tangan (Z negatif). Moncong yang
		-- tandanya terbalik menaruh kilatan tembakan di belakang punggung
		-- pemain, dan itu tidak terbaca sebagai bug, cuma terlihat aneh.
		if weapon.muzzle.Z >= 0 then
			return false, string.format("%s punya moncong di belakang tangan", id)
		end
	end

	return true, nil
end

return WeaponVisuals
