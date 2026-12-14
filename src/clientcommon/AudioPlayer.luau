--!strict
-- AudioPlayer.luau — yang benar-benar membunyikan isyarat di `Modules/Audio`.
--
-- Hidup di `clientcommon` karena DUA place memakainya: lobby membunyikan klik
-- menu dan musik menu, arena membunyikan pertempuran dan musik battle.
--
-- Seluruhnya di client, dan itu bukan penghematan melainkan syarat. Suara yang
-- dibuat server direplikasi ke semua orang: pukulan pemain A akan terdengar di
-- telinga pemain B dengan volume penuh, dan pada wave akhir dengan empat
-- pemain, puluhan Instance Sound lahir dan mati di jaringan tiap detik untuk
-- sesuatu yang tidak pernah memengaruhi keputusan siapa pun.
--
-- Konsekuensinya jujur: pemain A tidak mendengar pukulan pemain B dari seberang
-- arena. Yang penting sama di semua telinga cuma pengumuman (wave dimulai, boss
-- datang, Core kena), dan ketiganya dipicu oleh keadaan match yang memang
-- datang dari server.

local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Audio = require(ReplicatedStorage.Shared.Modules.Audio)

local SoundVolumes = require(script.Parent.SoundVolumes)

local AudioPlayer = {}

-- Kapan tiap isyarat terakhir berbunyi, untuk menghormati `cooldown`.
local lastPlayedAt: { [string]: number } = {}

local musicSound: Sound? = nil
local musicName: string? = nil

-- Batas suara serentak. Pemain yang menembak ke kerumunan bisa memicu puluhan
-- `enemy_hit` dalam satu detik; cooldown per isyarat sudah menahan sebagian
-- besar, dan angka ini menahan sisanya kalau suatu hari ada isyarat baru yang
-- cooldown-nya lupa diisi.
local MAX_CONCURRENT = 12
local playing = 0

local function isReady(name: string, cooldown: number, now: number): boolean
	local last = lastPlayedAt[name]
	if last ~= nil and now - last < cooldown then
		return false
	end
	lastPlayedAt[name] = now
	return true
end

local function buildSound(cue: Audio.Cue, name: string): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = cue.id
	sound.Volume = cue.volume
	sound.PlaybackSpeed = if cue.pitchMax > cue.pitchMin
		then cue.pitchMin + math.random() * (cue.pitchMax - cue.pitchMin)
		else cue.pitchMin
	sound.SoundGroup = SoundVolumes.sfx()
	-- Jarak dengar untuk suara berposisi. Di luar `RollOffMaxDistance` suaranya
	-- nol, dan angkanya sengaja lebih pendek dari jangkauan efek visual: suara
	-- musuh di seberang arena cuma menambah kebisingan tanpa memberi informasi
	-- yang bisa dipakai.
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = 140
	return sound
end

-- Membunyikan satu isyarat. `position` boleh nil; isyarat yang `spatial`-nya
-- false mengabaikannya.
function AudioPlayer.play(name: string, position: Vector3?)
	local cue = Audio.sfx(name)
	if cue == nil then
		return
	end
	-- Slot yang belum diisi dilewati diam-diam. Itu yang membuat daftar isyarat
	-- boleh punya baris kosong tanpa membuat pemanggilnya perlu tahu.
	if cue.id == "" then
		return
	end
	if playing >= MAX_CONCURRENT then
		return
	end
	if not isReady(name, cue.cooldown, os.clock()) then
		return
	end

	local sound = buildSound(cue, name)

	if cue.spatial and position ~= nil then
		-- Attachment, bukan Part: dia tidak punya massa, tidak punya tabrakan,
		-- dan tidak pernah bisa menghalangi pukulan pemain -- tiga hal yang
		-- harus diingat satu per satu kalau yang dipakai Part kosong.
		local attachment = Instance.new("Attachment")
		attachment.WorldPosition = position
		attachment.Parent = Workspace.Terrain
		sound.Parent = attachment
		Debris:AddItem(attachment, 6)
	else
		sound.Parent = SoundService
		Debris:AddItem(sound, 6)
	end

	playing += 1
	sound.Ended:Once(function()
		playing -= 1
	end)
	-- Jaring kedua. `Ended` tidak ditembakkan kalau asetnya gagal dimuat, dan
	-- tanpa baris ini penghitung `playing` akan naik selamanya sampai tidak ada
	-- satu pun suara yang boleh berbunyi lagi.
	task.delay(6, function()
		if sound.Parent ~= nil or sound.IsPlaying then
			playing = math.max(0, playing - 1)
		end
	end)

	sound:Play()
end

-- Isyarat antarmuka. Dipisah sebagai fungsi sendiri supaya MenuKit tidak perlu
-- tahu nama isyaratnya.
function AudioPlayer.click()
	AudioPlayer.play("ui_click")
end

function AudioPlayer.confirm()
	AudioPlayer.play("ui_confirm")
end

-- Mengganti musik latar. `nil` menghentikan musik yang sedang berjalan.
--
-- Trek yang sama tidak pernah dimulai ulang: memanggil `setMusic("battle")`
-- tiap kali state match berubah adalah hal yang wajar dilakukan pemanggil, dan
-- kalau panggilan itu memotong lagu dari awal, musiknya akan tersendat-sendat
-- tiap pergantian wave.
function AudioPlayer.setMusic(name: string?)
	if name == musicName then
		return
	end
	musicName = name

	local previous = musicSound
	if previous ~= nil then
		musicSound = nil
		local fadeOut =
			TweenService:Create(previous, TweenInfo.new(Audio.MUSIC_FADE), { Volume = 0 })
		fadeOut:Play()
		Debris:AddItem(previous, Audio.MUSIC_FADE + 0.2)
	end

	if name == nil then
		return
	end

	local cue = Audio.music(name)
	if cue == nil or cue.id == "" then
		return
	end

	local sound = Instance.new("Sound")
	sound.Name = string.format("Music_%s", name)
	sound.SoundId = cue.id
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = SoundVolumes.music()
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(Audio.MUSIC_FADE), { Volume = cue.volume }):Play()

	musicSound = sound
end

function AudioPlayer.currentMusic(): string?
	return musicName
end

return AudioPlayer
