--!strict
-- SoundVolumes.luau — dua SoundGroup yang volumenya mengikuti pengaturan
-- pemain.
--
-- Yang dibangun file ini bukan suaranya, melainkan tempatnya: dua SoundGroup
-- bernama "Music" dan "Sfx" di SoundService, yang volumenya sudah mengikuti
-- pengaturan pemain. Yang memutar suara cukup menulis satu baris
-- `sound.SoundGroup = SoundVolumes.sfx()`; tidak ada kode volume yang perlu
-- ditulis di tiap tempat, dan tidak ada yang bisa lupa menghormati setelan
-- pemain.
--
-- SEJAK 14 DESEMBER 2026 SLIDERNYA BENAR-BENAR MENGUBAH SESUATU. Sebelum
-- tanggal itu tidak ada satu pun `Instance.new("Sound")` di seluruh `src/`,
-- dan catatan di sini menyebutnya terus terang supaya slider audio di layar
-- Settings tidak terbaca sebagai fitur yang rusak. Sekarang isyarat suaranya
-- ada di `Modules/Audio.luau` dan diputar `AudioPlayer.luau`; yang masih
-- kosong cuma dua slot MUSIK, karena klien Roblox tidak membawa berkas musik
-- bawaan yang bisa dipakai tanpa mengunggah apa pun.
--
-- Alternatifnya -- menyetel `sound.Volume` langsung di tiap pemutaran -- berarti
-- setiap suara baru harus ingat membaca pengaturan, dan yang lupa akan
-- berbunyi keras di telinga pemain yang sudah mengecilkannya. SoundGroup
-- memindahkan tanggung jawab itu satu kali ke sini.

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage.Shared.Modules.Settings)

local ProfileStore = require(script.Parent.ProfileStore)

local SoundVolumes = {}

local MUSIC_NAME = "Music"
local SFX_NAME = "Sfx"

local musicGroup: SoundGroup? = nil
local sfxGroup: SoundGroup? = nil
local started = false

local function ensureGroup(name: string): SoundGroup
	local existing = SoundService:FindFirstChild(name)
	if existing ~= nil and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 1
	group.Parent = SoundService
	return group
end

function SoundVolumes.music(): SoundGroup?
	return musicGroup
end

function SoundVolumes.sfx(): SoundGroup?
	return sfxGroup
end

function SoundVolumes.apply()
	local music = musicGroup
	local sfx = sfxGroup
	if music == nil or sfx == nil then
		return
	end
	local settings = ProfileStore.getSettings()
	music.Volume = Settings.groupVolume(settings, "music")
	sfx.Volume = Settings.groupVolume(settings, "sfx")
end

function SoundVolumes.start()
	if started then
		return
	end
	started = true

	musicGroup = ensureGroup(MUSIC_NAME)
	sfxGroup = ensureGroup(SFX_NAME)

	-- Diterapkan sekali sekarang lalu tiap kali data pemain berubah. Satu
	-- jalur, bukan dua: layar Settings tidak menyetel volume sendiri, dia
	-- mengirim pengaturan ke server dan server menyiarkan datanya kembali.
	-- Jadi volume yang berlaku selalu volume yang TERSIMPAN, dan slider yang
	-- gagal disimpan tidak akan mengecilkan suara tanpa alasan yang bertahan.
	SoundVolumes.apply()
	ProfileStore.onChanged:Connect(function(_data)
		SoundVolumes.apply()
	end)
end

return SoundVolumes
