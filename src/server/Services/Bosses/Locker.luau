--!strict
-- Locker.luau — mekanik boss wave 10 (CONCEPT.md: analogi Ransomware).
--
-- Ransomware tidak melarang korban berbelanja; dia menyandera yang sudah
-- dimiliki korban lalu meminta tebusan. Mekaniknya dulu meniru itu dengan
-- menyandera upgrade tim yang dibeli di Toko Match: selama Locker hidup,
-- damage dan attack speed kembali ke nilai dasar.
--
-- SANDERANYA SUDAH TIDAK ADA, dan bukan karena dibatalkan: cash dan Toko Match
-- dicabut seluruhnya pada 25 Desember 2026, jadi tidak ada lagi upgrade tim
-- untuk disandera. Yang tersisa dari Locker cuma panggilan minion
-- terus-menerus, dan itu membuatnya boss yang keras tapi tanpa analogi.
--
-- Jadi dia MENUNGGU SASARAN BARU, bukan menunggu dihapus. Analogi ransomware
-- butuh sesuatu milik pemain yang bisa ditahan lalu dikembalikan, dan sekarang
-- satu-satunya milik pemain di dalam match adalah bentuk senjatanya dari lima
-- pilihan stat (`FormRules`). Menyandera itu berarti mengembalikan pemain ke
-- bentuk dasarnya selama boss hidup, dan itu justru analogi yang lebih tepat
-- daripada yang lama: yang disandera bukan barang yang dibeli, melainkan
-- bentuk yang dia bangun sepanjang match. Lihat docs/STATUS.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Modules.Types)

local EnemyService = require(script.Parent.Parent.EnemyService)

local Locker = {}

export type State = {
	summonThread: thread?,
}

function Locker.newState(): State
	return { summonThread = nil }
end

local function stopSummoning(state: State)
	local thread = state.summonThread
	if thread ~= nil then
		task.cancel(thread)
		state.summonThread = nil
	end
end

function Locker.onSpawned(state: State, mechanic: Types.LockerMechanic, boss: EnemyService.Enemy)
	stopSummoning(state)

	local bossId = boss.id
	state.summonThread = task.spawn(function()
		while true do
			task.wait(mechanic.summonInterval)

			-- Boss diambil ulang dari EnemyService tiap putaran, bukan dipegang
			-- sebagai referensi: tabel `boss` yang dipegang di sini tetap ada
			-- di memori setelah musuhnya dihapus, jadi memeriksa `boss.dead`
			-- pada salinan lama bisa saja benar sementara entitasnya sudah
			-- tidak ada di arena.
			local current = EnemyService.get(bossId)
			if current == nil or current.dead then
				break
			end

			for offset = 1, mechanic.summonCount do
				-- Minion muncul dari AWAL lane, bukan dari posisi boss. Beda
				-- dari Splitter dengan sengaja: Locker memanggil bantuan dari
				-- luar (seperti ransomware yang menarik payload tambahan),
				-- bukan memecah dirinya sendiri.
				local laneCount = math.max(1, EnemyService.laneCount())
				local lane = (offset - 1) % laneCount + 1
				EnemyService.queue(mechanic.summonEnemyId, lane)
			end
		end
	end)

	print(
		string.format(
			"[Locker] toko dikunci, memanggil %d %s tiap %.0f detik",
			mechanic.summonCount,
			mechanic.summonEnemyId,
			mechanic.summonInterval
		)
	)
end

function Locker.onDefeated(state: State)
	stopSummoning(state)
	print("[Locker] boss mati")
end

-- Dipanggil juga saat match dibatalkan atau Core hancur, lewat jalur yang bukan
-- kematian boss. Yang dihentikan cuma panggilan minion-nya sekarang, tapi
-- fungsinya tetap ada: thread yang tidak dihentikan akan terus memanggil minion
-- ke match berikutnya.
function Locker.cleanup(state: State)
	stopSummoning(state)
end

return Locker
