--!strict
-- Settings.luau — pengaturan milik pemain: audio dan grafik.
--
-- Modul murni: tanpa game:GetService, tanpa `script`. Dibaca client (untuk
-- menggambar layar Settings dan menerapkan nilainya) dan server (untuk
-- memvalidasi sebelum menyimpannya), dan itu yang membuatnya harus tinggal di
-- shared.
--
-- SATU FUNGSI PINTU MASUK: `normalize`
--
-- Pengaturan datang dari dua arah yang sama-sama tidak bisa dipercaya: dari
-- client lewat remote (bisa dikarang), dan dari DataStore (bisa berasal dari
-- versi game yang lebih lama, atau rusak sebagian). Jadi tidak ada satu pun
-- pemakai yang boleh membaca field-nya langsung. Semuanya lewat `normalize`,
-- yang SELALU mengembalikan tabel lengkap dan sah -- field yang hilang diisi
-- default, nilai di luar jangkauan dijepit, tipe yang salah dibuang.
--
-- Akibatnya yang diandalkan: tidak ada satu pun tempat di game ini yang perlu
-- menangani `settings.masterVolume == nil`, dan tidak ada remote yang bisa
-- mengirim volume 10.000.
--
-- KENAPA "KUALITAS" BUKAN KUALITAS GRAFIK ROBLOX
--
-- Tingkat grafik Roblox (yang di menu Esc) TIDAK bisa disetel dari script --
-- itu milik pemain, dan Roblox sengaja menutupnya. Yang diatur di sini adalah
-- efek milik game ini sendiri: berapa banyak pecahan yang dilempar saat
-- monster mati, apakah ledakan menggambar partikel, apakah kamera berguncang.
-- Itu sebabnya namanya "Kualitas efek" di layar, bukan "Kualitas grafik".

local Settings = {}

export type PlayerSettings = {
	masterVolume: number,
	musicVolume: number,
	sfxVolume: number,
	quality: string,
	particles: boolean,
	cameraShake: boolean,
}

Settings.VOLUME_MIN = 0
Settings.VOLUME_MAX = 100

-- Urutan dipatok, bukan dari iterasi tabel: ini urutan tombol yang dilihat
-- pemain, dan urutan iterasi tabel Luau tidak dijamin.
Settings.QUALITY_ORDER = { "low", "medium", "high" }

local QUALITY_LABEL: { [string]: string } = {
	low = "Rendah",
	medium = "Sedang",
	high = "Tinggi",
}

-- Pengali jumlah efek untuk tiap tingkat. Dibaca FxController: satu angka yang
-- mengalikan jumlah pecahan/kilatan, bukan rantai `if quality == "low"` yang
-- tersebar di tiap jenis efek.
local QUALITY_EFFECT_SCALE: { [string]: number } = {
	low = 0.35,
	medium = 0.7,
	high = 1,
}

local DEFAULTS: PlayerSettings = {
	masterVolume = 80,
	musicVolume = 60,
	sfxVolume = 90,
	quality = "medium",
	particles = true,
	cameraShake = true,
}

Settings.QUALITY_LABEL = QUALITY_LABEL
Settings.QUALITY_EFFECT_SCALE = QUALITY_EFFECT_SCALE
Settings.DEFAULTS = DEFAULTS

local function clampVolume(value: unknown, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		-- `value ~= value` menangkap NaN. JSON DataStore bisa mengembalikannya,
		-- dan NaN lolos dari `math.clamp` tanpa berubah -- lalu dipakai sebagai
		-- Volume dan membuat seluruh suara diam tanpa sebab yang terlihat.
		return fallback
	end
	return math.clamp(math.floor(value + 0.5), Settings.VOLUME_MIN, Settings.VOLUME_MAX)
end

local function boolOr(value: unknown, fallback: boolean): boolean
	if type(value) ~= "boolean" then
		return fallback
	end
	return value
end

function Settings.isQuality(value: unknown): boolean
	if type(value) ~= "string" then
		return false
	end
	return table.find(Settings.QUALITY_ORDER, value) ~= nil
end

-- Terima apa pun, kembalikan pengaturan yang sah dan lengkap.
function Settings.normalize(raw: unknown): PlayerSettings
	local defaults = DEFAULTS
	if type(raw) ~= "table" then
		return {
			masterVolume = defaults.masterVolume,
			musicVolume = defaults.musicVolume,
			sfxVolume = defaults.sfxVolume,
			quality = defaults.quality,
			particles = defaults.particles,
			cameraShake = defaults.cameraShake,
		}
	end

	local source = raw :: { [string]: unknown }
	local quality = source.quality
	return {
		masterVolume = clampVolume(source.masterVolume, defaults.masterVolume),
		musicVolume = clampVolume(source.musicVolume, defaults.musicVolume),
		sfxVolume = clampVolume(source.sfxVolume, defaults.sfxVolume),
		quality = if Settings.isQuality(quality) then quality :: string else defaults.quality,
		particles = boolOr(source.particles, defaults.particles),
		cameraShake = boolOr(source.cameraShake, defaults.cameraShake),
	}
end

-- Volume yang benar-benar dipakai satu kelompok suara, 0..1.
--
-- Volume utama MENGALIKAN dua yang lain, bukan menggantikannya: itu yang
-- diharapkan pemain dari slider bernama "Volume utama", dan itu juga yang
-- membuat "musik 60, efek 90" tetap berarti setelah volume utama diturunkan.
function Settings.groupVolume(settings: PlayerSettings, group: "music" | "sfx"): number
	local own = if group == "music" then settings.musicVolume else settings.sfxVolume
	return (settings.masterVolume / 100) * (own / 100)
end

function Settings.effectScale(settings: PlayerSettings): number
	return QUALITY_EFFECT_SCALE[settings.quality] or 1
end

function Settings.validate(): (boolean, string?)
	for _, quality in Settings.QUALITY_ORDER do
		if QUALITY_LABEL[quality] == nil then
			return false, string.format("kualitas '%s' tidak punya label", quality)
		end
		if QUALITY_EFFECT_SCALE[quality] == nil then
			return false, string.format("kualitas '%s' tidak punya pengali efek", quality)
		end
	end
	if not Settings.isQuality(DEFAULTS.quality) then
		return false, "kualitas default tidak ada di QUALITY_ORDER"
	end
	return true, nil
end

return Settings
