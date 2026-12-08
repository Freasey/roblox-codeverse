-- WeaponLore.spec.luau — teks edukasi di balik tiap senjata.
--
-- Yang dijaga di sini bukan isinya -- tidak ada tes yang bisa menilai apakah
-- sebuah penjelasan benar atau menarik. Yang dijaga kelengkapan dan ukuran:
-- bentuk senjata yang tidak punya teks membuat tombol I diam tanpa alasan,
-- dan paragraf yang kepanjangan terpotong di tepi panel tanpa memunculkan
-- error apa pun.

local FormRules = require("../src/shared/Modules/FormRules")
local WeaponLore = require("../src/shared/Modules/WeaponLore")

local cases = {}

local function shippedWeapons(): { string }
	local ids = { "weapon_starter" }
	for _, stat in FormRules.STATS do
		table.insert(ids, FormRules.FORM_OF[stat])
	end
	return ids
end

table.insert(cases, {
	name = "validate() lolos dengan teks yang di-ship",
	run = function()
		local ok, err = WeaponLore.validate()
		assert(ok, tostring(err))
	end,
})

-- Keempat bentuk harus punya teks, termasuk tiga yang baru terbuka di wave 5.
-- Kalau tidak, pemain yang sudah bersusah payah mencapai bentuknya justru
-- yang mendapat tombol yang tidak melakukan apa-apa.
table.insert(cases, {
	name = "tiap bentuk yang bisa dipegang punya teksnya",
	run = function()
		for _, weaponId in shippedWeapons() do
			assert(
				WeaponLore.has(weaponId),
				string.format("%s tidak punya teks WeaponLore", weaponId)
			)
		end
	end,
})

table.insert(cases, {
	name = "istilah IT disebut, bukan nama senjatanya diulang",
	run = function()
		for _, weaponId in shippedWeapons() do
			local entry = WeaponLore.get(weaponId) :: any
			assert(#entry.term > 5, string.format("%s: istilah terlalu pendek", weaponId))
			-- Tanda pisah memaksa bentuk "Istilah — penjelasan singkat", dan itu
			-- yang membedakan baris ini dari sekadar mengulang nama senjata.
			assert(
				string.find(entry.term, "—") ~= nil,
				string.format("%s: istilah tanpa penjelasan singkat", weaponId)
			)
		end
	end,
})

-- Kutipan dipakai layar Evolusi untuk bentuk yang belum pernah dipegang, jadi
-- dia menggantikan satu-satunya petunjuk yang pemain punya. Dua bentuk dengan
-- kutipan yang sama berarti dua kartu yang membocorkan bentuk yang sama, dan
-- satu angka di dalamnya akan basi pada hari `FormRules` diubah -- persisnya
-- alasan petunjuk berangka ditinggalkan.
table.insert(cases, {
	name = "kutipan tiap bentuk unik dan tanpa angka",
	run = function()
		local seen: { [string]: string } = {}
		for _, weaponId in shippedWeapons() do
			local entry = WeaponLore.get(weaponId) :: any
			local owner = seen[entry.quote]
			assert(
				owner == nil,
				string.format("%s: kutipan sama dengan %s", weaponId, tostring(owner))
			)
			seen[entry.quote] = weaponId
			assert(
				string.find(entry.quote, "%d") == nil,
				string.format("%s: kutipan memuat angka", weaponId)
			)
		end
	end,
})

table.insert(cases, {
	name = "senjata yang tidak dikenal tidak mengarang teks",
	run = function()
		assert(WeaponLore.get("weapon_entah") == nil)
		assert(WeaponLore.has("") == false)
	end,
})

return cases
