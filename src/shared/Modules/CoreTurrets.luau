--!strict
-- CoreTurrets.luau — seberapa keras empat turet Core menembak di wave tertentu.
--
-- Modul murni, dan sengaja TIDAK memuat satu pun Vector3 atau penempatan: yang
-- di sini cuma dua angka per wave, jadi Lune bisa me-require-nya di CI dan
-- rumusnya bisa dites tanpa membuka Roblox sama sekali. Bentuk fisik dan sudut
-- pemasangannya urusan `CoreTurretService` di server.
--
-- Kenapa turet ini ada. Game-nya terlalu susah: pemain memegang satu senjata
-- lebur jarak dekat, dan musuh datang dari tiga lane sekaligus menuju satu
-- Core. Begitu dua lane terisi bersamaan, tidak ada pilihan yang benar --
-- apa pun yang dikerjakan pemain, lane yang satunya sampai. Empat turet yang
-- menempel di Core tidak menyelesaikan wave untuk pemain (jangkauannya cuma
-- 55 stud, lihat `Balance.CORE_TURRET_RANGE`), tapi dia membuat "sampai di
-- Core" tidak lagi sama dengan "Core kena".
--
-- Kenapa ikut naik tiap wave. HP musuh naik 15% per wave dan jumlahnya naik 2
-- per wave. Turet dengan angka tetap akan terasa menentukan di wave 1 dan jadi
-- hiasan di wave 10 -- persis kebalikan dari kapan pemain membutuhkannya.

local Balance = require("./Balance")

local CoreTurrets = {}

export type Stats = {
	-- Damage SATU tembakan dari SATU turet.
	damage: number,
	-- Detik antar tembakan. Turun seiring wave, tapi tidak pernah di bawah
	-- `Balance.CORE_TURRET_INTERVAL_MIN`.
	interval: number,
}

-- Wave yang masuk akal untuk dipakai berhitung.
--
-- Argumennya datang dari `MatchService.getWave()`, yang bernilai 0 selama
-- Warmup -- dan wave 0 akan menghasilkan damage di bawah angka dasarnya
-- (16 - 5 = 11) tanpa ada yang pernah menuliskan niat itu. NaN lebih buruk
-- lagi: dia lolos semua perbandingan, dan `nextShotAt = now + NaN` membuat
-- turet berhenti menembak selamanya tanpa satu baris pun di log.
local function safeWave(wave: unknown): number
	if type(wave) ~= "number" then
		return 1
	end
	if wave ~= wave then -- NaN
		return 1
	end
	if wave == math.huge then
		-- Bukan dikembalikan apa adanya: inf dikali apa pun tetap inf, dan
		-- damage inf akan membunuh boss mana pun dalam satu tembakan.
		return math.huge
	end
	return math.max(1, math.floor(wave))
end

function CoreTurrets.statsFor(wave: number): Stats
	local w = safeWave(wave)

	-- Wave tak hingga tidak mungkin terjadi lewat jalur normal, tapi kalau
	-- terjadi yang dikembalikan harus tetap angka yang bisa dipakai: damage
	-- dipatok di nilai wave terakhir yang masuk akal, bukan dibiarkan inf.
	if w == math.huge then
		w = 100
	end

	local steps = w - 1
	local damage = Balance.CORE_TURRET_DAMAGE_BASE + Balance.CORE_TURRET_DAMAGE_PER_WAVE * steps
	local interval = math.max(
		Balance.CORE_TURRET_INTERVAL_MIN,
		Balance.CORE_TURRET_INTERVAL_BASE - Balance.CORE_TURRET_INTERVAL_PER_WAVE * steps
	)

	return { damage = damage, interval = interval }
end

-- Damage per detik SELURUH turet pada wave tertentu. Dipakai tes dan dokumen
-- balancing; server tidak memanggilnya, dia menembak satu per satu.
function CoreTurrets.totalDps(wave: number): number
	local stats = CoreTurrets.statsFor(wave)
	return Balance.CORE_TURRET_COUNT * stats.damage / stats.interval
end

return CoreTurrets
