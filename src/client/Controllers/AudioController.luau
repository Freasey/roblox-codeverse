--!strict
-- AudioController.luau — pengumuman dan musik di arena.
--
-- PEMBAGIAN TUGASNYA, supaya tidak ada yang mencari suara di tempat yang salah:
--
--   * Suara PERTEMPURAN (musuh kena, musuh mati, Core kena) dibunyikan
--     `FxController`, di titik yang sudah mendeteksi kejadiannya lengkap
--     dengan posisi dan sudah lolos jatah efek per detik. Menduplikasi
--     deteksi itu di sini berarti dua tempat yang harus sama-sama benar.
--   * Suara AYUNAN dibunyikan `InputController`, pada tombol yang ditekan
--     pemain sendiri, supaya tidak menunggu perjalanan bolak-balik ke server.
--   * Yang di sini: kejadian yang datang dari KEADAAN MATCH, yaitu wave
--     dimulai, boss muncul, match selesai, dan musik latarnya.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local AudioPlayer = require(script.Parent.Parent.Common.AudioPlayer)

local AudioController = {}

local started = false

local lastWave: number? = nil
local lastState: string? = nil
local bossAlive = false

local function onMatchState(payload: unknown)
	if type(payload) ~= "table" then
		return
	end

	local state = (payload :: any).state
	local wave = (payload :: any).wave

	if type(state) == "string" and state ~= lastState then
		lastState = state
		-- Musik battle berjalan sepanjang match, termasuk saat jeda antar
		-- wave: memotongnya tiap Intermission berarti musiknya mulai dari awal
		-- sepuluh kali dalam satu match, dan tidak ada lagu yang terdengar
		-- utuh. Yang menghentikannya cuma akhir match.
		if state == "Won" or state == "Lost" then
			AudioPlayer.setMusic(nil)
		else
			AudioPlayer.setMusic("battle")
		end
	end

	if type(wave) ~= "number" then
		return
	end
	-- Wave 0 adalah Warmup, bukan wave pertama. Tanpa penjagaan ini,
	-- pengumuman wave akan berbunyi sekali saat pemain baru masuk arena dan
	-- belum ada apa pun yang dimulai.
	if wave <= 0 then
		lastWave = wave
		return
	end
	if lastWave ~= nil and wave > lastWave then
		AudioPlayer.play("wave_start")
	end
	lastWave = wave
end

local function onBossState(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local alive = (payload :: any).alive
	if type(alive) ~= "boolean" then
		return
	end
	-- Hanya tepi naiknya yang berbunyi. `BossState` disiarkan berkali-kali
	-- selama boss hidup untuk memperbarui bar HP-nya, dan tanpa pembanding ini
	-- dentuman kedatangannya akan berbunyi di tiap siaran.
	if alive and not bossAlive then
		AudioPlayer.play("boss_spawn")
	end
	bossAlive = alive
end

local function onMatchResult(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local won = (payload :: any).won
	if type(won) ~= "boolean" then
		return
	end
	AudioPlayer.setMusic(nil)
	AudioPlayer.play(if won then "match_win" else "match_lose")
end

function AudioController.start()
	if started then
		return
	end
	started = true

	Remotes.Events.MatchState.OnClientEvent:Connect(onMatchState)
	Remotes.Events.BossState.OnClientEvent:Connect(onBossState)
	Remotes.Events.MatchResult.OnClientEvent:Connect(onMatchResult)
end

return AudioController
