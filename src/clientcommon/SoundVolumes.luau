--!strict
-- SoundVolumes.luau — dua SoundGroup yang volumenya mengikuti pengaturan
-- pemain.
--
-- DI GAME INI BELUM ADA SATU PUN SUARA
--
-- Itu harus dikatakan terus terang, karena kalau tidak, slider audio di layar
-- Settings terbaca sebagai fitur yang rusak. Tidak ada satu `Instance.new
-- ("Sound")` pun di seluruh `src/`: tembakan, ledakan, dan monster semuanya
-- bisu. Jadi menggeser slider hari ini TIDAK mengubah apa pun yang bisa
-- didengar.
--
-- Yang dibangun file ini bukan suaranya, melainkan tempatnya: dua SoundGroup
-- bernama "Music" dan "Sfx" di SoundService, yang volumenya sudah mengikuti
-- pengaturan pemain. Begitu suara pertama ditambahkan nanti, satu baris
-- `sound.SoundGroup = SoundVolumes.music()` sudah cukup -- tidak ada kode
-- volume yang perlu ditulis di tiap tempat yang memutar suara, dan tidak ada
-- yang bisa lupa menghormati setelan pemain.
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
