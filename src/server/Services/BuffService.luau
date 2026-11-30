--!strict
-- BuffService.luau — efek sementara yang berlaku untuk SELURUH tim.
--
-- Satu-satunya sumbernya sekarang tombol F tiap bentuk senjata
-- (`Abilities.Buff`). Dipisah jadi layanan sendiri dan bukan ditaruh di
-- CombatService karena yang MEMBACA buff bukan cuma CombatService: damage yang
-- masuk ke pemain dibaca EnemyService, dan kecepatan jalan dibaca
-- MovementService. Kalau pembukuannya tinggal di tempat yang membuatnya, dua
-- pembaca itu harus mengintip ke dalam CombatService -- dan urutan require-nya
-- berhenti satu arah.
--
-- KENAPA TANPA RADIUS
--
-- Buff mengenai semua orang di match, di mana pun mereka berdiri. Ini game
-- bertahan tiga lane: timmu MEMANG terpencar, itu inti permainannya. Buff
-- beradius akan menghukum satu-satunya susunan tim yang benar, dan memaksa
-- empat orang berdiri di satu lane supaya tombol F-nya berguna.
--
-- KENAPA YANG TERKUAT MENANG, BUKAN DIKALIKAN
--
-- Empat pemain berperisai yang menekan F bersamaan akan menghasilkan
-- 0.6^4 = 0.13 -- praktis kebal, dari mekanik yang tidak pernah dirancang
-- untuk itu. Jadi tiap jenis buff mengambil NILAI TERBAIK yang sedang aktif,
-- bukan hasil kali semuanya. Tim tetap diuntungkan karena durasinya jadi
-- bersambung, dan itu kerja sama yang masuk akal: bergiliran, bukan menumpuk.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)

local BuffService = {}

type Active = {
	expiresAt: number,
	damageTakenMult: number?,
	damageMult: number?,
	speedMult: number?,
}

export type Multipliers = {
	damageMult: number,
	damageTakenMult: number,
	speedMult: number,
}

local NEUTRAL: Multipliers = { damageMult = 1, damageTakenMult = 1, speedMult = 1 }

local active: { Active } = {}

-- Batas kewarasan untuk nilai yang datang dari data kemampuan. Data yang rusak
-- di sini berarti pemain kebal (damageTakenMult nol) atau berlari secepat
-- peluru, dan dua-duanya tidak akan pernah dilaporkan sebagai bug oleh pemain
-- yang diuntungkan.
local MIN_TAKEN = 0.2
local MAX_GAIN = 3

local function sane(value: number?, lowest: number, highest: number): number?
	if value == nil then
		return nil
	end
	if value ~= value then
		return nil
	end
	return math.clamp(value, lowest, highest)
end

local function prune(now: number)
	local index = #active
	while index >= 1 do
		if active[index].expiresAt <= now then
			table.remove(active, index)
		end
		index -= 1
	end
end

-- Buff dipasang DAN heal-nya langsung diberikan.
--
-- Heal tidak jadi bagian dari buff yang berjalan karena dia memang bukan efek
-- yang berlaku selama beberapa detik: dia satu kejadian, sekarang. Menyimpannya
-- sebagai buff akan membuat pemain yang baru masuk di detik ke-7 ikut
-- tersembuhkan oleh tombol yang ditekan sebelum dia datang.
function BuffService.apply(buff: Abilities.Buff)
	local seconds = buff.seconds
	if seconds ~= seconds or seconds <= 0 then
		return
	end

	local now = os.clock()
	prune(now)

	table.insert(active, {
		expiresAt = now + math.min(seconds, 60),
		damageTakenMult = sane(buff.damageTakenMult, MIN_TAKEN, 1),
		damageMult = sane(buff.damageMult, 1, MAX_GAIN),
		speedMult = sane(buff.speedMult, 1, MAX_GAIN),
	})

	local healPercent = buff.healPercent
	if healPercent == nil or healPercent ~= healPercent or healPercent <= 0 then
		return
	end

	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character == nil then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid == nil or humanoid.Health <= 0 then
			-- Yang sudah mati tidak disembuhkan. Heal yang membangkitkan
			-- pemain adalah mekanik yang sama sekali berbeda, dan kalau suatu
			-- hari memang diinginkan, dia harus diminta -- bukan muncul
			-- sebagai efek samping dari satu perbandingan yang lupa ditulis.
			continue
		end
		humanoid.Health = math.min(
			humanoid.MaxHealth,
			humanoid.Health + humanoid.MaxHealth * math.min(healPercent, 1)
		)
	end
end

-- Pengali gabungan yang berlaku sekarang. Satu tabel untuk seluruh tim, karena
-- buff-nya memang tidak membedakan siapa.
function BuffService.multipliers(): Multipliers
	local now = os.clock()
	prune(now)
	if #active == 0 then
		return NEUTRAL
	end

	local result: Multipliers = { damageMult = 1, damageTakenMult = 1, speedMult = 1 }
	for _, buff in active do
		local taken = buff.damageTakenMult
		if taken ~= nil and taken < result.damageTakenMult then
			result.damageTakenMult = taken
		end
		local damage = buff.damageMult
		if damage ~= nil and damage > result.damageMult then
			result.damageMult = damage
		end
		local speed = buff.speedMult
		if speed ~= nil and speed > result.speedMult then
			result.speedMult = speed
		end
	end
	return result
end

-- Dipanggil saat match baru dimulai. Buff dari match sebelumnya yang masih
-- berjalan akan terlihat persis seperti bug keseimbangan: wave 1 yang
-- anehnya mudah, sekali, tanpa pola.
function BuffService.reset()
	table.clear(active)
end

return BuffService
