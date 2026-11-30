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

local STEEL = Color3.fromRGB(58, 64, 76)
local DARK = Color3.fromRGB(26, 30, 38)
local ACCENT = Color3.fromRGB(0, 212, 255)
local WARM = Color3.fromRGB(255, 160, 50)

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
				color = ACCENT,
				material = "Neon",
				transparency = 0.2,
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
				color = ACCENT,
				material = "Neon",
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
				color = ACCENT,
				material = "Neon",
				transparency = 0.25,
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
				color = WARM,
				material = "Neon",
			},
			{
				name = "Charge2",
				shape = "Ball",
				size = Vector3.new(0.45, 0.45, 0.45),
				offset = Vector3.new(-0.45, 0.72, -1),
				color = WARM,
				material = "Neon",
			},
			{
				name = "MuzzleRing",
				shape = "Cylinder",
				size = Vector3.new(0.25, 0.95, 0.95),
				offset = Vector3.new(0, 0.32, -3.4),
				rotation = Vector3.new(0, 90, 0),
				color = WARM,
				material = "Neon",
				transparency = 0.25,
			},
		},
	},

	-- Hotfix Hammer. Senjata paling lambat dan paling besar damage-nya di
	-- keluarga jarak dekat, dan siluetnya harus mengatakan itu sebelum pemain
	-- memukul sekali pun. Caranya satu: perbandingan tebal. Gagangnya 0.38
	-- stud, kepalanya 1.32 — lebih dari tiga kali lipat, jadi dari jauh yang
	-- terbaca adalah massa yang menggantung di ujung tongkat, bukan garis.
	--
	-- Kepalanya lebih TINGGI dari lebarnya (1.55 lawan 1.32), dan itu hasil
	-- koreksi: versi pertama memakai kepala kubus 1.15, dan dari tiga perempat
	-- belakang siluetnya nyaris sama dengan Patch Wrench — dua-duanya "tongkat
	-- dengan kotak di ujung". Yang memisahkan keduanya adalah tinggi massa di
	-- ujung, bukan lebarnya, karena rahang kunci pas juga lebar.
	--
	-- Panjangnya 3.6, di antara Patch Wrench (3.1) dan Packet Rifle (4.2).
	-- Sengaja tidak lebih panjang dari itu: yang membedakan palu dari kunci
	-- pas adalah ketebalan ujungnya, dan menambah panjang justru menggeser
	-- bacaannya ke arah senjata jarak jauh.
	[ID_HAMMER] = {
		id = ID_HAMMER,
		name = "Hotfix Hammer",
		kind = "melee",
		muzzle = Vector3.new(0, 0, -3.6),
		pieces = {
			{
				name = "Grip",
				shape = "Block",
				size = Vector3.new(0.46, 0.46, 1.5),
				offset = Vector3.new(0, 0, -0.45),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Shaft",
				shape = "Block",
				size = Vector3.new(0.38, 0.38, 1.3),
				offset = Vector3.new(0, 0, -1.75),
				color = STEEL,
				material = "Metal",
			},
			-- Kerah di pertemuan gagang dan kepala. Tanpa ini kepala terlihat
			-- menempel begitu saja; dengan ini ada transisi tebal yang
			-- membuat kepalanya terbaca sebagai beban, bukan kotak nempel.
			{
				name = "Collar",
				shape = "Block",
				size = Vector3.new(0.62, 0.62, 0.4),
				offset = Vector3.new(0, 0, -2.3),
				color = DARK,
				material = "Metal",
			},
			{
				name = "HeadCore",
				shape = "Block",
				size = Vector3.new(1.15, 1.4, 1.1),
				offset = Vector3.new(0, 0, -2.95),
				color = STEEL,
				material = "Metal",
			},
			-- Muka pemukul sedikit lebih lebar dari kepalanya, supaya ujungnya
			-- punya bibir yang terbaca dari samping.
			{
				name = "Face",
				shape = "Block",
				size = Vector3.new(1.32, 1.55, 0.24),
				offset = Vector3.new(0, 0, -3.56),
				color = DARK,
				material = "Metal",
			},
			-- Lug di punggung kepala. Menambah tinggi di satu sisi saja, jadi
			-- siluetnya tidak simetris atas-bawah seperti rahang kunci pas.
			{
				name = "Lug",
				shape = "Block",
				size = Vector3.new(0.85, 0.5, 0.55),
				offset = Vector3.new(0, 0.95, -2.95),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Charge",
				shape = "Block",
				size = Vector3.new(0.16, 0.16, 0.9),
				offset = Vector3.new(0, 0.26, -1.75),
				color = ACCENT,
				material = "Neon",
				transparency = 0.2,
			},
		},
	},

	-- Debug Rod. Kebalikan Hammer: cepat, ringan, satu target. Siluetnya garis
	-- lurus paling tipis di keluarganya — badan 0.2 stud, seperempat tebal
	-- gagang palu.
	--
	-- Ini satu-satunya senjata yang neon-nya dominan, dan itu memang
	-- permintaannya. Tapi neon-nya tetap ditempel pada badan yang punya
	-- bentuk: inti Metal tipis, selongsong neon di atasnya, cincin baja yang
	-- memotong cahayanya di tengah, bola di ujung. Balok Neon polos akan hilang
	-- jadi garis tanpa arah begitu dilihat dari jauh.
	--
	-- Panjangnya 3.85: melee terpanjang, lebih panjang dari Hammer, tapi tetap
	-- di bawah Packet Rifle (4.2). Percobaan pertama memakai 4.1 dan itu salah
	-- — selisih 0.1 stud dengan senapan tidak terbaca dari jauh, dan tongkat
	-- sepanjang senapan menghapus satu-satunya petunjuk jangkauan yang dipunyai
	-- pemain. Ini satu-satunya tempat aturan "panjang = jangkauan" dilanggar,
	-- dan dilanggar sadar: "tongkat panjang" adalah inti bentuknya. Yang
	-- menahan salah baca adalah tebalnya, karena tidak ada senjata jarak jauh
	-- yang setipis ini.
	[ID_ROD] = {
		id = ID_ROD,
		name = "Debug Rod",
		kind = "melee",
		muzzle = Vector3.new(0, 0, -3.85),
		pieces = {
			-- Cylinder sumbunya di X (lihat Drum/Tube pada Fork Bomb), jadi
			-- semua potongan tongkat ini diputar 90 derajat di Y supaya
			-- sumbunya mengarah ke depan.
			{
				name = "Grip",
				shape = "Cylinder",
				size = Vector3.new(1.3, 0.42, 0.42),
				offset = Vector3.new(0, 0, -0.55),
				rotation = Vector3.new(0, 90, 0),
				color = DARK,
				material = "SmoothPlastic",
			},
			{
				name = "Collar",
				shape = "Cylinder",
				size = Vector3.new(0.28, 0.56, 0.56),
				offset = Vector3.new(0, 0, -1.32),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Shaft",
				shape = "Cylinder",
				size = Vector3.new(2.4, 0.2, 0.2),
				offset = Vector3.new(0, 0, -2.5),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			-- Selongsong neon menyelimuti hampir seluruh badan, bukan
			-- sepotong di tengah: percobaan pertama memakai selongsong pendek
			-- yang lebih gemuk, dan hasilnya terbaca sebagai gada, bukan
			-- garis. Yang dijaga adalah tipisnya, 0.28 stud.
			{
				name = "Sleeve",
				shape = "Cylinder",
				size = Vector3.new(2.1, 0.28, 0.28),
				offset = Vector3.new(0, 0, -2.5),
				rotation = Vector3.new(0, 90, 0),
				color = ACCENT,
				material = "Neon",
				transparency = 0.1,
			},
			-- Cincin baja di tengah selongsong. Dia yang membuat tongkatnya
			-- punya bentuk dan bukan sekadar batang Neon: garis cahayanya
			-- terpotong jadi dua ruas, jadi arah dan panjangnya terbaca.
			{
				name = "MidBand",
				shape = "Cylinder",
				size = Vector3.new(0.22, 0.42, 0.42),
				offset = Vector3.new(0, 0, -2.5),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Tip",
				shape = "Ball",
				size = Vector3.new(0.4, 0.4, 0.4),
				offset = Vector3.new(0, 0, -3.72),
				color = ACCENT,
				material = "Neon",
			},
		},
	},

	-- Firewall Shield. Satu-satunya dari ketiganya yang bukan tongkat, dan itu
	-- justru kelebihannya: bundar di antara lima bentuk memanjang terbaca
	-- dalam sekejap, bahkan dari belakang punggung pemain.
	--
	-- Karena bentuknya lebar bukan panjang, aturan "panjang = jangkauan" tidak
	-- berlaku di sini: muzzle-nya cuma 1.25 stud ke depan, tapi mukanya 2.7
	-- stud. Tidak ada senjata lain yang punya siluet selebar itu.
	--
	-- Diameternya dibatasi 2.9 (pelek) dan dinaikkan 0.25 stud dari telapak
	-- tangan karena alasan yang bukan estetika: pada percobaan pertama
	-- mukanya 3.2 dan tepi bawahnya menyentuh lantai saat pemain berdiri.
	--
	-- Semua lingkaran dibangun dari Cylinder yang diputar 90 derajat di Y
	-- supaya sumbunya ke depan dan mukanya menghadap pemain lawan — pola yang
	-- sama dengan Drum dan Tube pada Fork Bomb.
	[ID_SHIELD] = {
		id = ID_SHIELD,
		name = "Firewall Shield",
		kind = "melee",
		muzzle = Vector3.new(0, 0.25, -1.25),
		pieces = {
			-- Bibir pelek sedikit lebih besar dari mukanya, supaya tepinya
			-- tetap terbaca waktu perisainya dilihat agak menyamping.
			{
				name = "Rim",
				shape = "Cylinder",
				size = Vector3.new(0.18, 2.9, 2.9),
				offset = Vector3.new(0, 0.25, -0.86),
				rotation = Vector3.new(0, 90, 0),
				color = DARK,
				material = "Metal",
			},
			{
				name = "Face",
				shape = "Cylinder",
				size = Vector3.new(0.24, 2.7, 2.7),
				offset = Vector3.new(0, 0.25, -0.88),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			-- Dua lingkaran sepusat sebagai motif. Masing-masing maju sedikit
			-- dari yang di belakangnya supaya betul-betul terlihat bertingkat,
			-- bukan saling tenggelam.
			{
				name = "RingOuter",
				shape = "Cylinder",
				size = Vector3.new(0.14, 2.0, 2.0),
				offset = Vector3.new(0, 0.25, -1.04),
				rotation = Vector3.new(0, 90, 0),
				color = DARK,
				material = "Metal",
			},
			{
				name = "RingInner",
				shape = "Cylinder",
				size = Vector3.new(0.14, 1.25, 1.25),
				offset = Vector3.new(0, 0.25, -1.1),
				rotation = Vector3.new(0, 90, 0),
				color = STEEL,
				material = "Metal",
			},
			{
				name = "Core",
				shape = "Cylinder",
				size = Vector3.new(0.16, 0.66, 0.66),
				offset = Vector3.new(0, 0.25, -1.17),
				rotation = Vector3.new(0, 90, 0),
				color = ACCENT,
				material = "Neon",
			},
			-- Pegangan di sisi dalam, satu-satunya potongan di belakang muka
			-- perisai. Dia yang membuat perisainya terbaca dipegang, bukan
			-- melayang menempel di telapak tangan.
			{
				name = "Handle",
				shape = "Block",
				size = Vector3.new(0.18, 0.62, 0.5),
				offset = Vector3.new(0, 0.25, -0.55),
				color = DARK,
				material = "SmoothPlastic",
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
