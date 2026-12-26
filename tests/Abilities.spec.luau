--!strict
-- Abilities.spec.luau — empat kemampuan per bentuk senjata.
--
-- Dua hal yang dijaga di sini tidak akan pernah terlihat sebagai error saat
-- bermain, cuma sebagai tombol yang "rasanya aneh": bentuk yang tidak punya
-- keempat slotnya, dan serangan ringan yang DPS-nya jauh dari patokan.

local Abilities = require("../src/shared/Modules/Abilities")
local Lob = require("../src/shared/Modules/Lob")
local Balance = require("../src/shared/Modules/Balance")
local HitTest = require("../src/shared/Modules/HitTest")
local FormRules = require("../src/shared/Modules/FormRules")
local Weapons = require("../src/shared/Modules/Weapons")

local function assertEquals(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: dapat %s, harap %s", label, tostring(actual), tostring(expected)))
	end
end

local cases = {
	{
		name = "seluruh definisi kemampuan lolos validasi",
		run = function()
			local ok, reason = Abilities.validate()
			if not ok then
				error(tostring(reason))
			end
		end,
	},
	{
		name = "tiap bentuk hasil pilihan stat punya kemampuannya",
		run = function()
			-- Kalau satu bentuk tidak punya set, pemain yang memilih stat itu
			-- tiga kali akan sampai di wave 5 dengan senjata yang tidak bisa
			-- melakukan apa pun -- dan pilihannya tidak bisa diulang.
			for _, stat in FormRules.STATS do
				local formId = FormRules.FORM_OF[stat]
				if Abilities.setFor(formId) == nil then
					error(string.format("bentuk %s (dari %s) tanpa kemampuan", formId, stat))
				end
			end
		end,
	},
	{
		name = "bentuk dasar yang dipakai sebelum wave 5 juga punya kemampuannya",
		run = function()
			if Abilities.setFor("weapon_starter") == nil then
				error("Patch Wrench tanpa kemampuan")
			end
		end,
	},
	{
		name = "keempat slot ada dan mengaku slotnya sendiri",
		run = function()
			assertEquals(#Abilities.SLOTS, 4, "jumlah slot")
			for _, stat in FormRules.STATS do
				local formId = FormRules.FORM_OF[stat]
				for _, slot in Abilities.SLOTS do
					local ability = Abilities.get(formId, slot)
					if ability == nil then
						error(string.format("%s tanpa slot %s", formId, slot))
					end
					assertEquals((ability :: any).slot, slot, formId .. "/" .. slot)
				end
			end
		end,
	},
	{
		name = "serangan ringan tiap bentuk berada di sekitar patokan DPS",
		run = function()
			-- Patokannya damage dasar Patch Wrench dibagi cooldown-nya: 50 per
			-- detik. Bentuk boleh menyimpang, tapi tidak boleh sampai dua kali
			-- lipat atau separuhnya -- di situ pilihan berhenti soal gaya main
			-- dan mulai soal mana yang jelas lebih kuat.
			local base = Abilities.BASE_DAMAGE
			-- Damage dasar keluarga ini harus tetap sama dengan Patch Wrench
			-- lama: seluruh HP musuh dan jumlah pukulan sampai mati disetel
			-- terhadap angka itu.
			assertEquals(base, Weapons.weapon_starter.baseDamage, "damage dasar keluarga")
			local target = base / Weapons.weapon_starter.cooldown

			local ids = { "weapon_starter" }
			for _, stat in FormRules.STATS do
				table.insert(ids, FormRules.FORM_OF[stat])
			end

			for _, weaponId in ids do
				local light = Abilities.get(weaponId, "light")
				if light == nil then
					error(string.format("%s tanpa serangan ringan", weaponId))
				end
				local a = light :: Abilities.Ability
				local dps = base * a.damageMult / a.cooldown
				if dps < target * 0.6 or dps > target * 1.4 then
					error(string.format("%s: DPS ringan %.1f, patokan %.1f", weaponId, dps, target))
				end
			end
		end,
	},
	{
		name = "serangan berat selalu lebih mahal daripada serangan ringan",
		run = function()
			local ids = { "weapon_starter" }
			for _, stat in FormRules.STATS do
				table.insert(ids, FormRules.FORM_OF[stat])
			end
			for _, weaponId in ids do
				local light = Abilities.get(weaponId, "light") :: Abilities.Ability
				local heavy = Abilities.get(weaponId, "heavy") :: Abilities.Ability
				if heavy.cooldown <= light.cooldown then
					error(string.format("%s: berat tidak lebih lambat dari ringan", weaponId))
				end
			end
		end,
	},
	{
		name = "jarak lemparan naik bersama isian dan dijepit di kedua ujung",
		run = function()
			local throw = Abilities.get("weapon_starter", "ranged") :: Abilities.Ability
			local minDistance = throw.minDistance :: number
			local maxDistance = throw.maxDistance :: number

			assertEquals(Abilities.throwDistance(throw, 0), minDistance, "tanpa isian")
			assertEquals(Abilities.throwDistance(throw, 999), maxDistance, "isian berlebih")
			assertEquals(Abilities.throwDistance(throw, -5), minDistance, "isian negatif")
			assertEquals(Abilities.throwDistance(throw, 0 / 0), minDistance, "isian NaN")

			local half = Abilities.throwDistance(throw, (throw.chargeSeconds :: number) / 2)
			if half <= minDistance or half >= maxDistance then
				error(string.format("isian setengah menghasilkan %f", half))
			end
		end,
	},
	{
		name = "ambang tahan masuk akal untuk dipakai dua pihak",
		run = function()
			-- Terlalu pendek: klik biasa ikut terbaca sebagai tahan. Terlalu
			-- panjang: tiap serangan ringan terasa telat.
			if Abilities.HOLD_SECONDS < 0.1 or Abilities.HOLD_SECONDS > 0.5 then
				error(
					string.format("ambang tahan %f di luar rentang wajar", Abilities.HOLD_SECONDS)
				)
			end
		end,
	},
	{
		name = "slot dikenali, yang bukan slot ditolak",
		run = function()
			assertEquals(Abilities.isSlot("light"), true, "light")
			assertEquals(Abilities.isSlot("ultimate"), false, "ultimate")
			assertEquals(Abilities.isSlot(3), false, "angka")
			assertEquals(Abilities.isSlot(nil), false, "nil")
			assertEquals(Abilities.setFor("weapon_tidak_ada"), nil, "senjata tak dikenal")
		end,
	},
	{
		name = "tombol F tiap bentuk menolong tim, bukan melukai",
		run = function()
			local ids = { "weapon_starter" }
			for _, stat in FormRules.STATS do
				table.insert(ids, FormRules.FORM_OF[stat])
			end
			for _, weaponId in ids do
				local support = Abilities.get(weaponId, "support") :: Abilities.Ability
				assertEquals(support.kind, "support", weaponId .. " kind")
				assertEquals(support.damageMult, 0, weaponId .. " damage")
				local buff = support.buff
				if buff == nil then
					error(string.format("%s: support tanpa buff", weaponId))
				end
				-- Tiap bentuk menyembuhkan; itu yang membuat tombol F selalu
				-- berguna walau buff lainnya tidak cocok dengan keadaan.
				if (buff :: Abilities.Buff).healPercent == nil then
					error(string.format("%s: support tanpa heal", weaponId))
				end
			end
		end,
	},
}

table.insert(cases, {
	name = "peluru berhenti di dinding arena dari mana pun ia ditembakkan",
	run = function()
		assertEquals(HitTest.distanceToBounds(0, 0, 1, 0, 67), 67, "dari tengah")
		assertEquals(HitTest.distanceToBounds(60, 0, -1, 0, 67), 127, "menyeberang")
		assertEquals(HitTest.distanceToBounds(0, 50, 0, 5, 67), 17, "arah tidak dinormalisasi")
		assertEquals(HitTest.distanceToBounds(70, 0, 1, 0, 67), 0, "sudah di luar")
		assertEquals(HitTest.distanceToBounds(0, 0, 0, 0, 67), 0, "tanpa arah")
	end,
})

table.insert(cases, {
	name = "lemparan makin jauh saat bidikan makin tinggi, tanpa pernah jatuh di kaki",
	run = function()
		local function at(pitch: number): number
			return HitTest.lobDistance(
				math.sin(math.rad(pitch)),
				Balance.LOB_MIN_DISTANCE,
				Balance.LOB_MAX_DISTANCE,
				Balance.LOB_LOW_PITCH,
				Balance.LOB_HIGH_PITCH
			)
		end
		assertEquals(at(-80), Balance.LOB_MIN_DISTANCE, "menunduk penuh")
		assertEquals(at(40), Balance.LOB_MAX_DISTANCE, "mendongak")
		assert(at(-30) < at(-10), "makin tinggi makin jauh")

		-- Lantainya yang dipatok, bukan cuma urutannya. Bidikan menunduk
		-- adalah bidikan yang PALING SERING dipakai saat bertarung, dan
		-- lemparan sependek radius ledakannya sendiri akan mengenai
		-- pelemparnya. Pernah terjadi: lantainya 4 stud.
		assert(
			Balance.LOB_MIN_DISTANCE >= 20,
			string.format("lemparan terpendek cuma %d stud", Balance.LOB_MIN_DISTANCE)
		)
	end,
})

table.insert(cases, {
	name = "lintasan lemparan berangkat dari tangan dan selalu mendarat",
	run = function()
		assertEquals(HitTest.lobHeight(0, 40, 4, 10), 4, "berangkat dari tangan")
		assertEquals(HitTest.lobHeight(20, 40, 4, 10), 12, "puncak di tengah")
		assertEquals(HitTest.lobHeight(40, 40, 4, 10), 0, "mendarat")
	end,
})

table.insert(cases, {
	name = "rencana lemparan mendarat di tanah dan dipotong dinding",
	run = function()
		local free = Lob.plan(0, 0, 1, 0.2, 0)
		assertEquals(free.total, Balance.LOB_MAX_DISTANCE, "mendongak sejauh maksimum")
		assertEquals(free.reach, Lob.WALL_INSIDE, "dinding memotong")
		assertEquals(Lob.rise(free, 0), 0, "berangkat dari tangan")
		assertEquals(Lob.rise(free, free.total), -4, "turun sampai tanah")
	end,
})

return cases
