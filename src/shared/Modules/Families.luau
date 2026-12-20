--!strict
-- Families.luau — tiga keluarga senjata, dan pemetaan stat ke bentuk.
--
-- Modul murni: tanpa game:GetService, tanpa `script`, supaya bisa dites Lune.
--
-- APA YANG DIPISAHKAN DARI APA
--
-- `FormRules.luau` memegang ARITMETIKANYA: lima pilihan, batas tiga per stat,
-- hanya dua stat yang hidup, jadi tepat satu stat selalu sampai tiga. Aritmetika
-- itu tidak tahu apa-apa soal senjata, dan memang tidak boleh tahu -- dia
-- dijaga 243 urutan di unit test, dan menambah keluarga tidak boleh menyentuh
-- satu pun angkanya.
--
-- Yang di sini TERJEMAHANNYA: stat mana yang menang, dari keluarga apa, jadi
-- bentuk yang mana. Dua pertanyaan yang berbeda, dua file.
--
-- KENAPA JUMLAH BENTUK PER KELUARGA TIDAK BISA DIPILIH
--
-- Tiap keluarga punya tepat TIGA bentuk, dan itu bukan angka yang dipilih
-- siapa pun. Ada tiga stat, dan tepat satu dari tiga yang selalu menang, jadi
-- jumlah bentuk per keluarga adalah akibat, bukan keputusan. Keluarga dengan
-- empat bentuk tidak akan punya cara dipilih, dan keluarga dengan dua akan
-- punya stat yang menang tapi tidak mengarah ke mana-mana. `validate` menolak
-- keduanya.
--
-- ID BENTUK DASAR ADALAH WARISAN, DAN ITU DISENGAJA
--
-- Pangkal ketiga keluarga memakai id senjata lama: `weapon_starter`,
-- `weapon_ranged`, `weapon_boss_a`. Nama yang dibaca pemain datang dari
-- `Abilities.nameOf`, jadi id yang terdengar aneh tidak pernah sampai ke layar.
--
-- Yang didapat dari memakai ulang id lama: ketiganya SUDAH ada di
-- `Weapons.luau`, SUDAH dimiliki tiap pemain lewat `Config.DEFAULT_DATA`, dan
-- SUDAH bisa dipilih di kartu loadout lobby. Jadi tiga keluarga hadir tanpa
-- satu baris migrasi DataStore, tanpa kartu loadout baru, dan tanpa senjata
-- yang harus dibeli lebih dulu. Mengganti id-nya jadi nama yang lebih enak
-- dibaca akan menukar semua itu dengan nol keuntungan yang dilihat pemain.

local Abilities = require("./Abilities")
local FormRules = require("./FormRules")

local Families = {}

export type Family = {
	id: string,
	-- Nama keluarganya, bukan nama senjatanya. Dipakai layar Evolusi sebagai
	-- judul kolom.
	displayName: string,
	-- Satu kalimat di kartu loadout: apa yang akan dirasakan pemain kalau dia
	-- memilih keluarga ini, bukan daftar kemampuannya.
	tagline: string,
	-- Bentuk yang dipegang wave 1 sampai 4, dan id yang disimpan sebagai
	-- `equippedWeapon` di data pemain.
	starter: string,
	-- [stat] = weaponId bentuk wave 5.
	formOf: { [string]: string },
}

local FAMILIES: { [string]: Family } = {
	wrench = {
		id = "wrench",
		displayName = "Wrench",
		tagline = "Jarak dekat. Memperbaiki yang rusak, dan paling tahan dipukul balik.",
		starter = "weapon_starter",
		formOf = {
			damage = "weapon_hammer",
			speed = "weapon_rod",
			hp = "weapon_shield",
		},
	},
	pistol = {
		id = "pistol",
		displayName = "Pistol",
		tagline = "Jarak jauh dan tepat. Damage-nya mengecil kalau sasarannya terlalu jauh.",
		starter = "weapon_ranged",
		formOf = {
			damage = "weapon_magnum",
			speed = "weapon_repeater",
			hp = "weapon_honeypot",
		},
	},
	grenade = {
		id = "grenade",
		displayName = "Granat",
		tagline = "Area. Terkuat melawan kerumunan, terlemah melawan satu musuh besar.",
		starter = "weapon_boss_a",
		formOf = {
			damage = "weapon_panic",
			speed = "weapon_botnet",
			hp = "weapon_sandbox",
		},
	},
}

-- Urutan yang dilihat pemain di kartu loadout dan layar Evolusi. Daftar
-- berurutan, bukan hasil iterasi `FAMILIES`: urutan iterasi tabel Luau tidak
-- dijamin, dan kartu yang berpindah tempat tiap kali lobby dibuka terbaca
-- sebagai bug walaupun isinya benar.
local ORDER: { string } = { "wrench", "pistol", "grenade" }
Families.ORDER = ORDER

-- Keluarga yang dipakai kalau id-nya tidak dikenali: data lama, senjata yang
-- dihapus, atau payload teleport yang tidak sah.
--
-- Wrench, bukan nil, dengan alasan yang sama dengan `FormRules.DEFAULT_STAT`:
-- tidak ada satu pun kode di hilir yang siap menghadapi pemain tanpa keluarga,
-- dan pemain yang datanya aneh tetap harus bisa bermain.
Families.DEFAULT = "wrench"

function Families.get(familyId: string): Family?
	return FAMILIES[familyId]
end

function Families.isFamily(value: unknown): boolean
	return type(value) == "string" and FAMILIES[value :: string] ~= nil
end

-- Keluarga pemilik satu weaponId, baik itu bentuk dasarnya maupun salah satu
-- bentuk wave 5-nya. Nil kalau senjata itu bukan milik keluarga mana pun --
-- senjata lama yang belum punya set kemampuan, misalnya.
function Families.of(weaponId: string): string?
	for _, familyId in ORDER do
		local family = FAMILIES[familyId]
		if family == nil then
			continue
		end
		if family.starter == weaponId then
			return familyId
		end
		for _, formId in family.formOf do
			if formId == weaponId then
				return familyId
			end
		end
	end
	return nil
end

-- Keluarga pemilik weaponId, dengan jatuh ke bawaan. Dipakai di jalur yang
-- tidak punya tempat untuk melapor: server membaca `equippedWeapon` tiap
-- pemain lahir, dan di sana "tidak tahu keluarganya" harus tetap berujung pada
-- pemain yang bisa menyerang.
function Families.ofOrDefault(weaponId: string): string
	return Families.of(weaponId) or Families.DEFAULT
end

function Families.starterOf(familyId: string): string
	local family = FAMILIES[familyId]
	if family == nil then
		return FAMILIES[Families.DEFAULT].starter
	end
	return family.starter
end

-- Bentuk wave 5 untuk satu keluarga dan satu stat.
function Families.formFor(familyId: string, stat: string): string?
	local family = FAMILIES[familyId]
	if family == nil then
		return nil
	end
	return family.formOf[stat]
end

-- Bentuk yang sudah ditentukan pilihan sejauh ini, atau nil kalau belum ada
-- stat yang menyentuh tiga.
--
-- Ini pengganti `FormRules.formFor` untuk pemanggil yang tahu keluarganya.
-- `FormRules.formFor` sendiri tidak dihapus: dia masih benar untuk keluarga
-- Wrench, dan menghapusnya berarti menyentuh unit test aritmetika yang justru
-- tidak boleh ikut berubah saat keluarga ditambah.
function Families.headingTo(familyId: string, picks: FormRules.Picks): string?
	local stat = FormRules.winningStat(picks)
	if stat == nil then
		return nil
	end
	return Families.formFor(familyId, stat)
end

-- Ketiga bentuk satu keluarga, dalam urutan stat yang tetap. Dipakai layar
-- Evolusi di lobby untuk menggambar tiga kartunya.
function Families.formsOf(familyId: string): { string }
	local forms: { string } = {}
	local family = FAMILIES[familyId]
	if family == nil then
		return forms
	end
	for _, stat in FormRules.STATS do
		local formId = family.formOf[stat]
		if formId ~= nil then
			table.insert(forms, formId)
		end
	end
	return forms
end

-- Dipanggil unit test DAN sekali saat server boot.
--
-- Yang diperiksa di sini bukan selera: keluarga yang bentuknya tidak punya set
-- kemampuan akan membuat pemain sampai di wave 5 lalu memegang senjata yang
-- keempat tombolnya tidak melakukan apa-apa, dan tidak ada satu pun error yang
-- muncul saat itu terjadi.
function Families.validate(): (boolean, string?)
	if FAMILIES[Families.DEFAULT] == nil then
		return false, string.format("keluarga bawaan %s tidak ada", Families.DEFAULT)
	end

	local seen: { [string]: string } = {}

	for _, familyId in ORDER do
		local family = FAMILIES[familyId]
		if family == nil then
			return false, string.format("%s ada di ORDER tapi tidak ada tabelnya", familyId)
		end
		if family.id ~= familyId then
			return false, string.format("%s menyimpan id %s", familyId, family.id)
		end
		if family.displayName == "" or family.tagline == "" then
			return false, string.format("%s tanpa nama atau tagline", familyId)
		end
		if Abilities.setFor(family.starter) == nil then
			return false,
				string.format("%s: bentuk dasar %s tanpa set kemampuan", familyId, family.starter)
		end

		local owner = seen[family.starter]
		if owner ~= nil then
			return false,
				string.format("%s dipakai %s dan %s sekaligus", family.starter, owner, familyId)
		end
		seen[family.starter] = familyId

		for _, stat in FormRules.STATS do
			local formId = family.formOf[stat]
			if formId == nil then
				return false, string.format("%s tidak punya bentuk untuk stat %s", familyId, stat)
			end
			if Abilities.setFor(formId) == nil then
				return false, string.format("%s: bentuk %s tanpa set kemampuan", familyId, formId)
			end
			local formOwner = seen[formId]
			if formOwner ~= nil then
				return false,
					string.format("%s dipakai %s dan %s sekaligus", formId, formOwner, familyId)
			end
			seen[formId] = familyId
		end

		-- Bentuk yang tidak terpetakan dari stat mana pun tidak akan pernah
		-- dipegang siapa pun. Kalau ada, itu bentuk yang ditulis lalu
		-- dilupakan, bukan rahasia.
		local count = 0
		for _ in family.formOf do
			count += 1
		end
		if count ~= #FormRules.STATS then
			return false,
				string.format(
					"%s punya %d bentuk, seharusnya %d (satu per stat)",
					familyId,
					count,
					#FormRules.STATS
				)
		end
	end

	-- Sebaliknya juga: tiap keluarga di tabel harus ada di ORDER, kalau tidak
	-- dia tidak akan pernah digambar di kartu loadout.
	for familyId in FAMILIES do
		local listed = false
		for _, ordered in ORDER do
			if ordered == familyId then
				listed = true
				break
			end
		end
		if not listed then
			return false, string.format("%s tidak ada di ORDER", familyId)
		end
	end

	return true, nil
end

return Families
