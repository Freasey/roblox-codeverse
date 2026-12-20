-- Families.spec.luau — tiga keluarga senjata, dan janji yang dipegang masing-masing.
--
-- Yang dijaga di sini bukan angkanya, melainkan hal-hal yang kalau rusak tidak
-- memunculkan error sama sekali: bentuk yang tidak punya kemampuan, keluarga
-- yang tidak punya bentuk untuk salah satu stat, dan patokan DPS yang
-- diam-diam membuat satu keluarga lebih kuat dari dua lainnya sepanjang sisa
-- umur game.

local Abilities = require("../src/shared/Modules/Abilities")
local Families = require("../src/shared/Modules/Families")
local FormRules = require("../src/shared/Modules/FormRules")
local WeaponLore = require("../src/shared/Modules/WeaponLore")

local cases = {}

table.insert(cases, {
	name = "validate() lolos dengan daftar yang di-ship",
	run = function()
		local ok, reason = Families.validate()
		assert(ok, tostring(reason))
	end,
})

table.insert(cases, {
	name = "tiap keluarga punya tepat satu bentuk per stat",
	run = function()
		for _, familyId in Families.ORDER do
			local forms = Families.formsOf(familyId)
			assert(
				#forms == #FormRules.STATS,
				string.format("%s punya %d bentuk, bukan %d", familyId, #forms, #FormRules.STATS)
			)
		end
	end,
})

table.insert(cases, {
	name = "tiap bentuk dan pangkal punya keempat slot kemampuan",
	run = function()
		for _, familyId in Families.ORDER do
			local ids = Families.formsOf(familyId)
			table.insert(ids, Families.starterOf(familyId))
			for _, weaponId in ids do
				for _, slot in Abilities.SLOTS do
					assert(
						Abilities.get(weaponId, slot) ~= nil,
						string.format("%s tidak punya slot %s", weaponId, slot)
					)
				end
			end
		end
	end,
})

table.insert(cases, {
	name = "tiap senjata keluarga punya entri lore",
	run = function()
		for _, familyId in Families.ORDER do
			local ids = Families.formsOf(familyId)
			table.insert(ids, Families.starterOf(familyId))
			for _, weaponId in ids do
				assert(
					WeaponLore.has(weaponId),
					string.format("%s tidak punya entri WeaponLore", weaponId)
				)
			end
		end
	end,
})

table.insert(cases, {
	name = "tidak ada senjata yang dimiliki dua keluarga",
	run = function()
		local owner: { [string]: string } = {}
		for _, familyId in Families.ORDER do
			local ids = Families.formsOf(familyId)
			table.insert(ids, Families.starterOf(familyId))
			for _, weaponId in ids do
				assert(
					owner[weaponId] == nil,
					string.format(
						"%s milik %s dan %s",
						weaponId,
						tostring(owner[weaponId]),
						familyId
					)
				)
				owner[weaponId] = familyId
			end
		end
	end,
})

table.insert(cases, {
	name = "setiap urutan lima pilihan berujung di bentuk keluarga yang dipilih",
	run = function()
		-- 243 urutan yang sama dengan yang dijaga FormRules, tapi pertanyaannya
		-- berbeda: di sana "selalu ada tepat satu stat yang menang", di sini
		-- "stat yang menang itu selalu punya bentuk di KETIGA keluarga".
		local function walk(picks: FormRules.Picks, depth: number)
			if depth > FormRules.PICKS_TOTAL then
				local stat = FormRules.winningStat(picks)
				assert(stat ~= nil, "lima pilihan tanpa pemenang")
				for _, familyId in Families.ORDER do
					local formId = Families.headingTo(familyId, picks)
					assert(
						formId ~= nil,
						string.format(
							"%s tidak punya bentuk untuk stat %s",
							familyId,
							tostring(stat)
						)
					)
					assert(
						Abilities.setFor(formId :: string) ~= nil,
						string.format(
							"%s mengarah ke %s yang tidak punya kemampuan",
							familyId,
							tostring(formId)
						)
					)
				end
				return
			end
			for _, stat in FormRules.STATS do
				local ok = FormRules.canPick(picks, stat)
				if ok then
					walk(FormRules.apply(picks, stat), depth + 1)
				end
			end
		end
		walk(FormRules.empty(), 1)
	end,
})

table.insert(cases, {
	name = "senjata yang tidak dikenal jatuh ke keluarga bawaan",
	run = function()
		assert(Families.of("weapon_tidak_ada") == nil, "senjata karangan mengaku punya keluarga")
		assert(
			Families.ofOrDefault("weapon_tidak_ada") == Families.DEFAULT,
			"cadangan bukan keluarga bawaan"
		)
		assert(Families.starterOf("keluarga_karangan") ~= "", "pangkal cadangan kosong")
		assert(
			Abilities.setFor(Families.starterOf("keluarga_karangan")) ~= nil,
			"pangkal cadangan tanpa kemampuan"
		)
	end,
})

-- --------------------------------------------------------------------------
-- Patokan DPS
--
-- Dua patokan, bukan satu, dan itu seluruh inti bagian ini. Senjata satu
-- sasaran disetel ke sekitar 50 DPS terhadap SATU musuh; senjata area ke
-- sekitar 50 DPS terhadap TIGA. Menyamakan keduanya berarti granat memberi
-- tiga kali lipat DPS keluarga lain sepanjang match, dan tidak ada satu pun
-- angka di tabel yang akan terlihat besar saat itu terjadi.
-- --------------------------------------------------------------------------

local TARGET_DPS = 50
local TOLERANCE = 0.25
local CROWD = 3

table.insert(cases, {
	name = "serangan ringan tiap bentuk mendekati patokan DPS keluarganya",
	run = function()
		for _, familyId in Families.ORDER do
			local ids = Families.formsOf(familyId)
			table.insert(ids, Families.starterOf(familyId))
			for _, weaponId in ids do
				local light = Abilities.get(weaponId, "light")
				assert(light ~= nil, weaponId .. " tanpa slot light")
				local ability = light :: Abilities.Ability

				local perHit = Abilities.BASE_DAMAGE * ability.damageMult
				local dps = perHit / ability.cooldown
				-- Senjata area dinilai terhadap rombongan, yang satu sasaran
				-- terhadap satu musuh.
				if ability.kind == "lob" then
					dps *= math.min(CROWD, ability.maxTargets)
				end

				assert(
					dps >= TARGET_DPS * (1 - TOLERANCE) and dps <= TARGET_DPS * (1 + TOLERANCE),
					string.format("%s: light %.1f DPS, patokan %d", weaponId, dps, TARGET_DPS)
				)
			end
		end
	end,
})

table.insert(cases, {
	name = "granat tidak bisa dijatuhkan di kaki sendiri",
	run = function()
		for _, slot in Abilities.SLOTS do
			for _, familyId in Families.ORDER do
				local ids = Families.formsOf(familyId)
				table.insert(ids, Families.starterOf(familyId))
				for _, weaponId in ids do
					local ability = Abilities.get(weaponId, slot)
					if ability ~= nil and (ability :: Abilities.Ability).kind == "lob" then
						local a = ability :: Abilities.Ability
						assert(
							(a.minDistance or 0) >= 10,
							string.format(
								"%s/%s jarak minimum %.1f",
								weaponId,
								slot,
								a.minDistance or 0
							)
						)
					end
				end
			end
		end
	end,
})

table.insert(cases, {
	name = "peluruhan jarak mengecil mulus dan berhenti di lantainya",
	run = function()
		local shot = Abilities.get("weapon_ranged", "light")
		assert(shot ~= nil, "Packet Rifle tanpa slot light")
		local a = shot :: Abilities.Ability
		local from = a.falloffFrom
		local floor = a.falloffMult
		assert(from ~= nil and floor ~= nil, "tembakan dasar tanpa peluruhan")

		assert(Abilities.falloffAt(a, 0) == 1, "jarak nol sudah meluruh")
		assert(Abilities.falloffAt(a, from :: number) == 1, "meluruh sebelum waktunya")
		assert(
			math.abs(Abilities.falloffAt(a, a.range) - (floor :: number)) < 1e-6,
			"ujung jangkauan bukan lantainya"
		)
		-- Di luar jangkauan tidak boleh turun di bawah lantai: musuh yang
		-- entah bagaimana terdeteksi lebih jauh tetap menerima damage yang sah,
		-- bukan nol atau angka negatif.
		assert(Abilities.falloffAt(a, a.range * 10) == floor, "di luar jangkauan menembus lantai")

		local previous = 1
		for distance = 0, math.floor(a.range) do
			local value = Abilities.falloffAt(a, distance)
			assert(value <= previous + 1e-9, string.format("peluruhan naik di %d stud", distance))
			previous = value
		end
	end,
})

table.insert(cases, {
	name = "senjata tanpa peluruhan tidak meluruh sama sekali",
	run = function()
		local melee = Abilities.get("weapon_starter", "light")
		assert(melee ~= nil, "Patch Wrench tanpa slot light")
		local a = melee :: Abilities.Ability
		assert(Abilities.falloffAt(a, 0) == 1, "jarak dekat meluruh di jarak nol")
		assert(
			Abilities.falloffAt(a, 1000) == 1,
			"jarak dekat meluruh padahal tidak punya aturannya"
		)
	end,
})

table.insert(cases, {
	name = "tiap keluarga punya satu bentuk bertahan, dan ketiganya berbeda caranya",
	run = function()
		-- Tiga bentuk HP memakai tiga mekanik yang berbeda: perisai MENDORONG,
		-- honeypot dan sandbox MEMASANG zona. Kalau suatu hari ketiganya
		-- memakai `kind` yang sama persis di slot heavy, itu tanda ketiganya
		-- sudah jadi senjata yang sama dengan tiga nama.
		local kinds: { [string]: boolean } = {}
		for _, familyId in Families.ORDER do
			local formId = Families.formFor(familyId, "hp")
			assert(formId ~= nil, familyId .. " tanpa bentuk hp")
			local heavy = Abilities.get(formId :: string, "heavy")
			assert(heavy ~= nil, tostring(formId) .. " tanpa slot heavy")
			kinds[(heavy :: Abilities.Ability).kind] = true
		end
		local distinct = 0
		for _ in kinds do
			distinct += 1
		end
		assert(distinct >= 2, "ketiga bentuk bertahan memakai mekanik yang sama persis")
	end,
})

return cases
