--!strict
-- MatchRules.luau — keputusan match yang bisa dihitung tanpa DataModel.
--
-- Kenapa dipisah dari MatchService dan WaveService: dua service itu menyentuh
-- Players, RunService, dan Instance, jadi tidak bisa di-require Lune dan tidak
-- bisa dites di CI. Empat hal di bawah ini justru yang paling mudah salah dan
-- paling sulit dilihat dari playtest, jadi logikanya ditaruh di modul murni:
--
--   1. membagi jumlah musuh satu wave menurut `share` tanpa kehilangan sisa,
--   2. mengurutkan spawn supaya tipe musuh tercampur dan lane terbagi rata,
--   3. memilih kesulitan match dari pilihan beberapa pemain yang bisa berbeda,
--   4. state mana yang masih membolehkan loadout diganti.

local Types = require("./Types")

local MatchRules = {}

-- Bagi `total` musuh menurut bobot `share` tiap entry.
--
-- Pembagian naif (`math.floor(total * share / sum)`) membuang sisa bagi: wave
-- dengan share {3, 1} dan total 10 menghasilkan 7 + 2 = 9 musuh, satu hilang.
-- Satu musuh hilang tidak kelihatan; sepuluh wave x empat player kehilangan
-- belasan musuh dan seluruh kurva kesulitan jadi lebih ringan dari yang
-- dihitung Balance.luau. Jadi pakai metode sisa terbesar: bagi rata dulu, lalu
-- bagikan sisanya ke entry dengan pecahan terbesar.
--
-- Mengembalikan daftar jumlah yang urutannya sama dengan `entries`, dan
-- jumlahnya PERSIS `total`.
function MatchRules.splitByShare(entries: { Types.WaveEntry }, total: number): { number }
	local counts: { number } = {}
	if #entries == 0 or total <= 0 then
		for index = 1, #entries do
			counts[index] = 0
		end
		return counts
	end

	local shareSum = 0
	for _, entry in entries do
		shareSum += math.max(0, entry.share)
	end
	if shareSum <= 0 then
		-- Semua share nol atau negatif: bagi rata, jangan membagi nol.
		local base = total // #entries
		local leftover = total - base * #entries
		for index = 1, #entries do
			counts[index] = base + (if index <= leftover then 1 else 0)
		end
		return counts
	end

	local assigned = 0
	local remainders: { { index: number, fraction: number } } = {}
	for index, entry in entries do
		local exact = total * math.max(0, entry.share) / shareSum
		local floored = math.floor(exact)
		counts[index] = floored
		assigned += floored
		table.insert(remainders, { index = index, fraction = exact - floored })
	end

	-- Sisa dibagikan ke pecahan terbesar. `index` jadi pemecah seri supaya
	-- hasilnya deterministik — dua server dengan input yang sama harus
	-- menghasilkan wave yang sama.
	table.sort(remainders, function(a, b)
		if a.fraction == b.fraction then
			return a.index < b.index
		end
		return a.fraction > b.fraction
	end)

	local leftover = total - assigned
	local position = 1
	while leftover > 0 and #remainders > 0 do
		local target = remainders[position]
		counts[target.index] += 1
		leftover -= 1
		position += 1
		if position > #remainders then
			position = 1
		end
	end

	return counts
end

export type SpawnOrder = {
	enemyId: string,
	laneIndex: number,
}

-- Susun urutan spawn satu wave.
--
-- Kenapa tidak sekadar "semua basic dulu, lalu semua fast": musuh di-spawn satu
-- per SPAWN_INTERVAL, jadi urutan antrian itu persis urutan kemunculan di
-- arena. Kalau diurutkan per tipe, pemain menghadapi 20 basic yang identik lalu
-- 10 fast — bukan campuran yang dirancang di Waves.luau. Jadi antriannya
-- di-interleave: putaran demi putaran, tiap tipe menyumbang satu sampai
-- jatahnya habis.
--
-- Lane dibagikan round-robin, bukan acak, supaya dua lane benar-benar terpakai
-- seimbang. Acak dengan 8 musuh bisa menaruh 7 di satu lane.
function MatchRules.spawnOrder(
	entries: { Types.WaveEntry },
	total: number,
	laneCount: number
): { SpawnOrder }
	local counts = MatchRules.splitByShare(entries, total)
	local remaining = table.clone(counts)
	local lanes = math.max(1, laneCount)

	local order: { SpawnOrder } = {}
	local produced = 0
	local anyLeft = true

	while anyLeft do
		anyLeft = false
		for index, entry in entries do
			if remaining[index] > 0 then
				remaining[index] -= 1
				anyLeft = true
				table.insert(order, {
					enemyId = entry.enemyId,
					laneIndex = produced % lanes + 1,
				})
				produced += 1
			end
		end
	end

	return order
end

-- --------------------------------------------------------------------------
-- Dua aturan yang DIHAPUS 2026-11-30, saat alurnya dipecah jadi dua place
-- --------------------------------------------------------------------------
--
-- `easiestDifficulty(ids, defs)` memilih kesulitan termudah dari pilihan
-- beberapa pemain. Dia hilang karena yang memilih bukan lagi "beberapa pemain"
-- melainkan SATU orang: host menentukan kesulitan sekali saat membuat room,
-- dan itu yang dibawa muatan teleport untuk seluruh anggotanya. Tidak ada
-- lagi dua pilihan berbeda yang perlu didamaikan.
--
-- `canSelectLoadout(state)` menjawab "boleh tidak loadout diganti sekarang".
-- Dia hilang karena pertanyaannya tidak bisa diajukan lagi: senjata dipilih di
-- place lobby, dan di place arena tidak ada satu pun remote yang bisa
-- menggantinya. Kuncinya sekarang ditegakkan oleh ketiadaan jalur, bukan oleh
-- pemeriksaan state -- dan kunci yang tidak punya jalur untuk dibobol lebih
-- kuat daripada kunci yang punya satu tapi dijaga.
--
-- Keduanya masih utuh di git kalau suatu saat dibutuhkan lagi; yang dihapus di
-- sini kode yang tidak dipanggil siapa pun, bukan keputusannya.

return MatchRules
