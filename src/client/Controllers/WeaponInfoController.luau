--!strict
-- WeaponInfoController.luau — panel arti IT di balik senjata yang sedang
-- dipegang, dibuka dengan tombol I.
--
-- KENAPA TOMBOL KEYBOARD, BUKAN TOMBOL DI LAYAR
--
-- Arena memakai kunci bahu: kursor dipaku di tengah layar sepanjang match
-- supaya karakter selalu menghadap ke arah kamera. Tombol di layar karena itu
-- TIDAK BISA DIKLIK oleh pemain PC. Panel panduan F1 yang lama mati justru
-- karena ini -- dia bisa dibuka tapi tidak bisa ditutup, dan satu-satunya
-- jalan keluar adalah keluar dari game.
--
-- Melepas kursor selama panel terbuka juga ditolak: itu mematikan bidikan di
-- tengah pertarungan. Jadi yang dipakai satu tombol yang membuka DAN menutup,
-- plus E dan Escape sebagai jalan keluar kedua.
--
-- PANELNYA TIDAK MENGHENTIKAN APA PUN
--
-- Tidak ada jeda, tidak ada peredup layar, musuh terus berjalan. Ini bacaan
-- sampingan, bukan bagian dari alur match -- pemain yang membukanya di tengah
-- gelombang sedang mengambil risiko, dan itu keputusannya sendiri.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local WeaponLore = require(Shared.Modules.WeaponLore)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local MatchStore = require(script.Parent.MatchStore)

local WeaponInfoController = {}

local localPlayer = Players.LocalPlayer
local started = false

local PANEL_WIDTH = 560
local PANEL_HEIGHT = 420
local PAD = 22

local gui: ScreenGui? = nil
local panel: Frame? = nil
local titleLabel: TextLabel? = nil
local termLabel: TextLabel? = nil
local realLabel: TextLabel? = nil
local solutionLabel: TextLabel? = nil
local factLabel: TextLabel? = nil
local hint: TextLabel? = nil

local function currentWeaponId(): string
	local state = MatchStore.getFormState()
	if state == nil then
		return "weapon_starter"
	end
	return state.formId or "weapon_starter"
end

-- Judul bagian. Dibuat lewat fungsi kecil supaya ketiga bagian tidak bisa
-- punya gaya yang berbeda tanpa disengaja.
local function section(parent: Instance, name: string, y: number, text: string): TextLabel
	local label = UiKit.label(
		parent,
		name,
		UDim2.fromOffset(PAD, y),
		UDim2.fromOffset(PANEL_WIDTH - PAD * 2, 18),
		text
	)
	label.TextSize = 14
	label.TextColor3 = UiKit.COLOR_ACCENT
	return label
end

local function body(parent: Instance, name: string, y: number, height: number): TextLabel
	local label = UiKit.label(
		parent,
		name,
		UDim2.fromOffset(PAD, y),
		UDim2.fromOffset(PANEL_WIDTH - PAD * 2, height),
		""
	)
	label.TextSize = 14
	label.TextWrapped = true
	label.TextYAlignment = Enum.TextYAlignment.Top
	return label
end

local function build()
	if gui ~= nil then
		return
	end

	local screen = UiKit.screenGui("WeaponInfo", 8)
	screen.Parent = localPlayer:WaitForChild("PlayerGui")
	gui = screen

	local frame = UiKit.panel(
		screen,
		"Panel",
		UDim2.new(0.5, -PANEL_WIDTH // 2, 0.5, -PANEL_HEIGHT // 2),
		UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT)
	)
	frame.BackgroundTransparency = 0.03
	frame.Visible = false
	panel = frame

	titleLabel = UiKit.label(
		frame,
		"Title",
		UDim2.fromOffset(PAD, 16),
		UDim2.fromOffset(PANEL_WIDTH - PAD * 2, 26),
		""
	);
	(titleLabel :: TextLabel).TextSize = 21

	termLabel = UiKit.label(
		frame,
		"Term",
		UDim2.fromOffset(PAD, 44),
		UDim2.fromOffset(PANEL_WIDTH - PAD * 2, 20),
		""
	);
	(termLabel :: TextLabel).TextColor3 = UiKit.COLOR_MUTED

	section(frame, "RealHead", 78, "DI DUNIA NYATA")
	realLabel = body(frame, "Real", 98, 96)

	section(frame, "SolutionHead", 202, "KENAPA INI SOLUSI")
	solutionLabel = body(frame, "Solution", 222, 96)

	section(frame, "FactHead", 326, "SATU FAKTA")
	factLabel = body(frame, "Fact", 346, 56);
	(factLabel :: TextLabel).TextColor3 = UiKit.COLOR_WARN

	local close = UiKit.label(
		frame,
		"Close",
		UDim2.fromOffset(PAD, PANEL_HEIGHT - 26),
		UDim2.fromOffset(PANEL_WIDTH - PAD * 2, 18),
		"I atau E untuk menutup"
	)
	close.TextSize = 13
	close.TextColor3 = UiKit.COLOR_MUTED
	close.TextXAlignment = Enum.TextXAlignment.Right

	-- Petunjuk kecil di atas bar kemampuan. Tanpa ini tombol I tidak pernah
	-- ditemukan siapa pun: fitur yang hanya diketahui pembuatnya sama saja
	-- dengan fitur yang tidak ada.
	local note = UiKit.label(
		screen,
		"Hint",
		UDim2.new(0.5, -130, 1, -172),
		UDim2.fromOffset(260, 18),
		"Tekan I — info senjata"
	)
	note.TextSize = 13
	note.TextColor3 = UiKit.COLOR_MUTED
	note.TextXAlignment = Enum.TextXAlignment.Center
	note.Visible = WeaponLore.has(currentWeaponId())
	hint = note
end

local function render()
	local frame = panel
	if frame == nil then
		return
	end

	local weaponId = currentWeaponId()
	local entry = WeaponLore.get(weaponId)
	if entry == nil then
		-- Senjata tanpa teks tidak membuka panel kosong. Panel kosong terbaca
		-- sebagai fitur yang rusak; tombol yang tidak melakukan apa-apa
		-- terbaca sebagai tombol yang belum sampai gilirannya.
		frame.Visible = false
		return
	end

	local title = titleLabel
	local term = termLabel
	local real = realLabel
	local solution = solutionLabel
	local fact = factLabel
	if title == nil or term == nil or real == nil or solution == nil or fact == nil then
		return
	end

	title.Text = Abilities.nameOf(weaponId)
	term.Text = entry.term
	real.Text = entry.real
	solution.Text = entry.solution
	fact.Text = entry.fact
end

local function close()
	local frame = panel
	if frame ~= nil then
		frame.Visible = false
	end
end

-- Membuka hanya kalau senjatanya memang punya teks. Dipisah dari `close`
-- karena keduanya tidak simetris: menutup selalu berhasil, membuka bisa
-- ditolak.
local function open()
	local frame = panel
	if frame == nil or not WeaponLore.has(currentWeaponId()) then
		return
	end
	render()
	frame.Visible = true
end

function WeaponInfoController.start()
	if started then
		return
	end
	started = true

	build()

	-- Isi panel ikut berganti saat bentuk senjata berganti di wave 5, bahkan
	-- kalau panelnya sedang terbuka saat itu.
	MatchStore.onFormState:Connect(function()
		local frame = panel
		if frame ~= nil and frame.Visible then
			render()
			frame.Visible = true
		end
		local note = hint
		if note ~= nil then
			note.Visible = WeaponLore.has(currentWeaponId())
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local frame = panel
		if frame == nil then
			return
		end

		if input.KeyCode == Enum.KeyCode.I then
			if frame.Visible then
				close()
			else
				open()
			end
		elseif
			frame.Visible
			and (input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.Escape)
		then
			close()
		end
	end)

	-- Mati tidak boleh meninggalkan panel terbuka di layar kematian.
	localPlayer.CharacterAdded:Connect(close)
end

return WeaponInfoController
