--!strict
-- DeathController.luau: layar yang muncul selama pemain menunggu hidup lagi.
--
-- Respawn itu sendiri bukan urusan file ini dan tidak boleh jadi urusannya.
-- Server yang memegangnya, lewat dua properti `Players` yang disetel
-- `MatchService.start()`: `CharacterAutoLoads` (apakah karakter dimuat ulang)
-- dan `RespawnTime` (berapa detik jedanya). Roblox-lah yang menghitung mundur,
-- bukan client.
--
-- Masalahnya, Roblox tidak MENAMPILKAN hitungan itu. Yang dilihat pemain cuma
-- kamera yang terlepas dari badannya dan layar yang diam selama sepuluh detik,
-- tanpa satu tanda pun bahwa dia akan kembali. Sepuluh detik tanpa umpan balik
-- tidak terasa seperti hukuman, melainkan seperti game yang menggantung.
--
-- Jadi angka di layar ini adalah CERMIN, bukan sumber kebenaran: dia dihitung
-- dari `Balance.RESPAWN_SECONDS`, konstanta yang sama yang dipakai server untuk
-- menyetel `RespawnTime`, jadi dua-duanya bergeser bersama kalau angkanya
-- diubah. Yang mengakhiri layar ini tetap kedatangan karakter baru
-- (`CharacterAdded`), bukan hitungannya sampai nol. Kalau hitungannya habis
-- lebih dulu -- server lag, atau karakternya telat dimuat -- teksnya berganti
-- jadi "memuat ulang" dan bukan menghilang, karena layar yang hilang sementara
-- pemain masih mati adalah kebohongan yang lebih buruk daripada menunggu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Balance = require(ReplicatedStorage.Shared.Modules.Balance)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local DeathController = {}

local localPlayer = Players.LocalPlayer

local veil: Frame? = nil
local countLabel: TextLabel? = nil
local hintLabel: TextLabel? = nil
local started = false

-- Kapan pemain mati, dalam `os.clock()`. `nil` berarti dia hidup, dan itu juga
-- yang menentukan apakah layar ini tampil: satu nilai, bukan satu nilai plus
-- satu boolean yang bisa tidak sinkron dengannya.
local diedAt: number? = nil

local function build()
	if veil ~= nil then
		return
	end

	local screen = UiKit.screenGui("CodeVerseDeath", 30)

	-- Di bawah layar hasil (DisplayOrder 40) dan di atas tutorial (25). Kalau
	-- match berakhir sementara pemain mati, yang harus dia baca adalah hasil
	-- match, bukan hitung mundur yang tidak akan pernah selesai.
	local frame = Instance.new("Frame")
	frame.Name = "Veil"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
	frame.BackgroundTransparency = 0.35
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = screen

	local title = UiKit.label(
		frame,
		"Title",
		UDim2.new(0.5, -240, 0.42, -70),
		UDim2.fromOffset(480, 30),
		"KONEKSI TERPUTUS"
	)
	title.Font = Enum.Font.Michroma
	title.TextSize = 22
	title.TextColor3 = UiKit.COLOR_BAD
	title.TextXAlignment = Enum.TextXAlignment.Center

	local count =
		UiKit.label(frame, "Count", UDim2.new(0.5, -240, 0.42, -30), UDim2.fromOffset(480, 78), "")
	count.Font = Enum.Font.Michroma
	count.TextSize = 64
	count.TextColor3 = Color3.fromRGB(241, 245, 249)
	count.TextXAlignment = Enum.TextXAlignment.Center

	local hint = UiKit.label(
		frame,
		"Hint",
		UDim2.new(0.5, -240, 0.42, 54),
		UDim2.fromOffset(480, 22),
		"Core tetap diserang selama kamu tidak ada."
	)
	hint.TextSize = 14
	hint.TextColor3 = UiKit.COLOR_MUTED
	hint.TextXAlignment = Enum.TextXAlignment.Center

	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	veil = frame
	countLabel = count
	hintLabel = hint
end

local function hide()
	diedAt = nil
	local frame = veil
	if frame ~= nil then
		frame.Visible = false
	end
end

local function show()
	-- Dijaga supaya kematian yang terkirim dua kali -- `Died` menyala, lalu HP
	-- diturunkan lagi oleh musuh yang pukulannya sedang di udara -- tidak
	-- mengulang hitungannya dari sepuluh.
	if diedAt ~= nil then
		return
	end

	build()
	diedAt = os.clock()

	local frame = veil
	local count = countLabel
	local hint = hintLabel
	if frame == nil or count == nil or hint == nil then
		return
	end

	count.Text = string.format("%d", math.ceil(Balance.RESPAWN_SECONDS))
	hint.Text = "Core tetap diserang selama kamu tidak ada."
	frame.Visible = true
end

local function tick()
	local at = diedAt
	local count = countLabel
	local hint = hintLabel
	if at == nil or count == nil or hint == nil then
		return
	end

	local left = Balance.RESPAWN_SECONDS - (os.clock() - at)
	if left > 0 then
		-- Dibulatkan KE ATAS: detik terakhir ditampilkan sebagai "1", bukan
		-- "0" yang menggantung di layar sementara pemain masih mati.
		count.Text = string.format("%d", math.ceil(left))
	else
		count.Text = "0"
		hint.Text = "Memuat ulang karakter..."
	end
end

-- Satu karakter, satu sambungan `Died`. Karakter lama dibuang Roblox berikut
-- Humanoid-nya, jadi sambungannya ikut putus sendiri dan tidak perlu disimpan.
local function watch(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	end
	if humanoid == nil then
		return
	end

	-- `Died` tidak menyala untuk karakter yang SUDAH mati sebelum baris ini
	-- jalan, dan itu bukan kasus pinggir: pemain yang mati di detik pertama
	-- spawn bisa mendahului `WaitForChild` di atas.
	if humanoid.Health <= 0 then
		show()
		return
	end

	humanoid.Died:Connect(show)
end

function DeathController.start()
	if started then
		return
	end
	started = true

	build()

	localPlayer.CharacterAdded:Connect(function(character: Model)
		hide()
		watch(character)
	end)

	local current = localPlayer.Character
	if current ~= nil then
		watch(current)
	end

	RunService.RenderStepped:Connect(tick)
end

return DeathController
