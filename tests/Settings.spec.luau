--!strict
-- Settings.spec.luau — `normalize` adalah satu-satunya pintu masuk pengaturan,
-- jadi dia yang paling banyak dites di sini: dia menerima apa pun (remote yang
-- dikarang, data lama dari DataStore) dan harus selalu mengembalikan tabel
-- lengkap yang sah.

local Settings = require("../src/shared/Modules/Settings")

local function assertEquals(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: dapat %s, harap %s", label, tostring(actual), tostring(expected)))
	end
end

local cases = {
	{
		name = "aturan kualitas dan labelnya konsisten",
		run = function()
			local ok, reason = Settings.validate()
			if not ok then
				error(tostring(reason))
			end
		end,
	},
	{
		name = "nil jadi pengaturan default yang lengkap",
		run = function()
			local result = Settings.normalize(nil)
			assertEquals(result.masterVolume, Settings.DEFAULTS.masterVolume, "masterVolume")
			assertEquals(result.quality, Settings.DEFAULTS.quality, "quality")
			assertEquals(result.particles, Settings.DEFAULTS.particles, "particles")
			assertEquals(result.cameraShake, Settings.DEFAULTS.cameraShake, "cameraShake")
		end,
	},
	{
		name = "tabel default yang dikembalikan bukan tabel modul",
		run = function()
			-- Kalau `normalize` mengembalikan `DEFAULTS` apa adanya, satu
			-- pemain yang menggeser slidernya akan menggeser default seluruh
			-- server -- dan bug itu baru terlihat di pemain KEDUA.
			local result = Settings.normalize(nil)
			result.masterVolume = 3
			assertEquals(Settings.DEFAULTS.masterVolume, 80, "DEFAULTS.masterVolume tersentuh")
		end,
	},
	{
		name = "volume di luar jangkauan dijepit",
		run = function()
			local result = Settings.normalize({
				masterVolume = 9999,
				musicVolume = -40,
				sfxVolume = 50,
			})
			assertEquals(result.masterVolume, 100, "masterVolume")
			assertEquals(result.musicVolume, 0, "musicVolume")
			assertEquals(result.sfxVolume, 50, "sfxVolume")
		end,
	},
	{
		name = "volume pecahan dibulatkan",
		run = function()
			local result = Settings.normalize({ masterVolume = 72.6 })
			assertEquals(result.masterVolume, 73, "masterVolume")
		end,
	},
	{
		name = "NaN tidak lolos jadi volume",
		run = function()
			local result = Settings.normalize({ masterVolume = 0 / 0 })
			assertEquals(result.masterVolume, Settings.DEFAULTS.masterVolume, "masterVolume")
		end,
	},
	{
		name = "tipe yang salah jatuh ke default, bukan error",
		run = function()
			local result = Settings.normalize({
				masterVolume = "keras",
				particles = "iya",
				quality = 7,
			})
			assertEquals(result.masterVolume, Settings.DEFAULTS.masterVolume, "masterVolume")
			assertEquals(result.particles, Settings.DEFAULTS.particles, "particles")
			assertEquals(result.quality, Settings.DEFAULTS.quality, "quality")
		end,
	},
	{
		name = "kualitas tak dikenal ditolak, yang dikenal lolos",
		run = function()
			assertEquals(Settings.normalize({ quality = "ultra" }).quality, "medium", "ultra")
			assertEquals(Settings.normalize({ quality = "low" }).quality, "low", "low")
			assertEquals(Settings.normalize({ quality = "high" }).quality, "high", "high")
		end,
	},
	{
		name = "false tidak dianggap tidak ada",
		run = function()
			-- `boolOr` yang ditulis dengan `value or fallback` akan
			-- mengembalikan `true` untuk `false`, dan pemain yang mematikan
			-- guncangan kamera akan menemukannya hidup lagi tiap kali masuk.
			local result = Settings.normalize({ particles = false, cameraShake = false })
			assertEquals(result.particles, false, "particles")
			assertEquals(result.cameraShake, false, "cameraShake")
		end,
	},
	{
		name = "volume utama mengalikan volume kelompok",
		run = function()
			local result = Settings.normalize({
				masterVolume = 50,
				musicVolume = 50,
				sfxVolume = 100,
			})
			assertEquals(Settings.groupVolume(result, "music"), 0.25, "music")
			assertEquals(Settings.groupVolume(result, "sfx"), 0.5, "sfx")
		end,
	},
	{
		name = "volume utama nol membungkam semuanya",
		run = function()
			local result = Settings.normalize({ masterVolume = 0, sfxVolume = 100 })
			assertEquals(Settings.groupVolume(result, "sfx"), 0, "sfx")
		end,
	},
	{
		name = "pengali efek turun bersama kualitas",
		run = function()
			local low = Settings.effectScale(Settings.normalize({ quality = "low" }))
			local medium = Settings.effectScale(Settings.normalize({ quality = "medium" }))
			local high = Settings.effectScale(Settings.normalize({ quality = "high" }))
			if not (low < medium and medium < high) then
				error(string.format("urutan pengali salah: %f %f %f", low, medium, high))
			end
			assertEquals(high, 1, "high")
		end,
	},
}

return cases
