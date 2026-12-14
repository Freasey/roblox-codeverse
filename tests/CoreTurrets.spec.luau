-- CoreTurrets.spec.luau — rumus empat turet yang menempel di Core.
--
-- Yang dijaga di sini bukan angka persisnya (itu akan disetel setelah
-- playtest), tapi sifat yang harus tetap benar berapa pun angkanya: naik
-- seiring wave, jedanya tidak pernah menyentuh nol, dan turet tidak pernah
-- cukup kuat untuk membereskan wave sendirian.

local Balance = require("../src/shared/Modules/Balance")
local CoreTurrets = require("../src/shared/Modules/CoreTurrets")
local Difficulties = require("../src/shared/Modules/Difficulties")
local Enemies = require("../src/shared/Modules/Enemies")
local Waves = require("../src/shared/Modules/Waves")

local cases = {}

table.insert(cases, {
	name = "wave 1 memakai angka dasarnya apa adanya",
	run = function()
		local stats = CoreTurrets.statsFor(1)
		assert(stats.damage == Balance.CORE_TURRET_DAMAGE_BASE, "damage wave 1 bukan angka dasar")
		assert(stats.interval == Balance.CORE_TURRET_INTERVAL_BASE, "jeda wave 1 bukan angka dasar")
	end,
})

table.insert(cases, {
	name = "damage naik dan jeda turun tiap wave",
	run = function()
		local previousDamage = -math.huge
		local previousInterval = math.huge
		for wave = 1, Waves.LAST_WAVE do
			local stats = CoreTurrets.statsFor(wave)
			assert(stats.damage > previousDamage, string.format("wave %d: damage tidak naik", wave))
			-- Jeda boleh SAMA dengan wave sebelumnya begitu menyentuh lantai,
			-- tapi tidak boleh naik: turet yang melambat seiring wave adalah
			-- kebalikan dari alasan dia ada.
			assert(stats.interval <= previousInterval, string.format("wave %d: jeda naik", wave))
			previousDamage = stats.damage
			previousInterval = stats.interval
		end
	end,
})

-- Lantai jeda tembak. Tanpa tes ini, menaikkan `INTERVAL_PER_WAVE` suatu hari
-- akan membuat jedanya nol atau negatif -- dan turet dengan jeda nol memanggil
-- `EnemyService.damage` tiap frame, 60 kali per detik, per pucuk.
table.insert(cases, {
	name = "jeda tembak tidak pernah menembus lantainya",
	run = function()
		for _, wave in { 1, 5, 10, 50, 100, 1000 } do
			local stats = CoreTurrets.statsFor(wave)
			assert(
				stats.interval >= Balance.CORE_TURRET_INTERVAL_MIN,
				string.format("wave %d: jeda %.3f di bawah lantai", wave, stats.interval)
			)
			assert(stats.interval > 0, string.format("wave %d: jeda bukan angka positif", wave))
		end
	end,
})

-- `MatchService.getWave()` bernilai 0 selama Warmup, dan argumen yang aneh
-- lahir dari sana, bukan dari pemain. Yang harus dijamin: tidak ada masukan
-- yang menghasilkan damage di bawah angka dasar, jeda nol, atau NaN.
table.insert(cases, {
	name = "wave tidak masuk akal diperlakukan sebagai wave 1",
	run = function()
		local base = CoreTurrets.statsFor(1)
		for _, wave in { 0, -5, 0.4, 0 / 0, -math.huge } do
			local stats = CoreTurrets.statsFor(wave :: number)
			assert(
				stats.damage == base.damage and stats.interval == base.interval,
				string.format("wave %s tidak jatuh ke wave 1", tostring(wave))
			)
		end
	end,
})

table.insert(cases, {
	name = "wave tak hingga tetap mengembalikan angka, bukan inf",
	run = function()
		local stats = CoreTurrets.statsFor(math.huge)
		assert(stats.damage == stats.damage and stats.damage < math.huge, "damage jadi inf")
		assert(stats.interval >= Balance.CORE_TURRET_INTERVAL_MIN, "jeda jadi aneh")
	end,
})

-- Turet ada untuk MEMBANTU, bukan untuk menggantikan pemain. Dua batas di
-- bawah inilah seluruh isi niat itu, dan keduanya dihitung dari HP musuh yang
-- sungguhan -- bukan dari angka yang ditebak di sini.
table.insert(cases, {
	name = "turet tidak pernah membereskan musuh seketika",
	run = function()
		local normal = Difficulties.normal
		for wave = 1, Waves.LAST_WAVE do
			local hp = Balance.enemyHp(Enemies.basic, wave, normal, 1)
			local seconds = hp / CoreTurrets.totalDps(wave)
			-- 0.3 detik: cukup cepat untuk terasa menolong saat satu musuh
			-- lolos, dan masih jauh lebih lambat daripada gelombang yang
			-- datang 2 musuh lebih banyak tiap wave.
			assert(
				seconds >= 0.3,
				string.format("wave %d: musuh biasa mati dalam %.2f detik", wave, seconds)
			)
		end
	end,
})

table.insert(cases, {
	name = "turet tidak bisa menghabisi Core sendiri kalau dipakai terbalik",
	run = function()
		-- Bukan tes sifat turet, tapi tes bahwa angkanya masih di orde yang
		-- benar: seluruh turet di wave terakhir tidak boleh melebihi damage
		-- per detik yang setara menghancurkan Core penuh dalam satu detik.
		assert(
			CoreTurrets.totalDps(Waves.LAST_WAVE) < Balance.CORE_MAX_HP,
			"DPS seluruh turet sudah sebesar HP Core"
		)
	end,
})

return cases
