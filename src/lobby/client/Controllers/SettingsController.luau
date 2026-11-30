--!strict
-- SettingsController.luau — layar Settings: audio dan grafik.
--
-- DUA TAB, BUKAN EMPAT
--
-- Mockup menu punya empat tab: Audio, Grafik, Kontrol, dan Tampilan. Yang
-- dibangun sekarang dua yang pertama (permintaan Daffa, 2026-11-30). Dua
-- sisanya bukan sekadar belum digambar:
--   * Kontrol berarti rebind tombol, dan tombol dibaca `InputController` di
--     place ARENA -- jadi dia butuh jalur pengaturan yang menyeberang place,
--     plus penanganan tombol yang bertabrakan satu sama lain.
--   * Tampilan berarti angka damage dan info wave, yang keduanya milik HUD
--     arena.
-- Keduanya pekerjaan tersendiri, bukan dua tab tambahan di file ini.
--
-- DRAFT, LALU SIMPAN
--
-- Slider dan sakelar di sini mengubah `draft`, BUKAN data pemain. Yang
-- menyimpan cuma tombol Simpan, lewat satu remote `SetSettings` yang mengirim
-- seluruh tabel.
--
-- Alasannya bukan selera: menyimpan tiap gerakan slider berarti satu tulisan
-- DataStore per piksel yang digeser kursor. Dengan draft, menggeser slider
-- dari 80 ke 20 adalah nol panggilan remote, dan pemain yang berubah pikiran
-- bisa menekan Reset tanpa pernah menyentuh data tersimpannya.
--
-- Yang MENERAPKAN pengaturan juga bukan layar ini, melainkan `SoundVolumes`
-- (volume) dan controller di arena (efek) -- semuanya membaca data pemain
-- lewat `ProfileStore`. Jadi pengaturan yang berlaku selalu yang TERSIMPAN,
-- dan tidak ada keadaan di mana layar bilang "volume 20" sementara suaranya
-- masih 80.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)
local Settings = require(Shared.Modules.Settings)

local Common = script.Parent.Parent.Common
local Icons = require(Common.Icons)
local MenuKit = require(Common.MenuKit)
local ProfileStore = require(Common.ProfileStore)

local MenuController = require(script.Parent.MenuController)

local SettingsController = {}

local CONTENT_WIDTH = 1180
local CONTENT_TOP = 70
local CONTENT_HEIGHT = 600
local SIDE_WIDTH = 280
local PANEL_GAP = 18
local MAIN_WIDTH = CONTENT_WIDTH - SIDE_WIDTH - PANEL_GAP

local ROW_HEIGHT = 72
local ROW_GAP = 14

type Slider = {
	root: Frame,
	fill: Frame,
	knob: Frame,
	value: TextLabel,
}

type Toggle = {
	root: TextButton,
	knob: Frame,
}

type Section = {
	root: Frame,
	tab: MenuKit.Chip,
}

local started = false

local sections: { [string]: Section } = {}
local SECTION_ORDER = { "audio", "grafik" }
local SECTION_LABEL: { [string]: string } = { audio = "Audio", grafik = "Grafik" }
local SECTION_ICON: { [string]: string } = { audio = "set_audio", grafik = "set_graphics" }
local activeSection = "audio"

local sliders: { [string]: Slider } = {}
local toggles: { [string]: Toggle } = {}
local qualityChips: { [string]: MenuKit.Chip } = {}
local saveButton: MenuKit.Button? = nil

-- Pengaturan yang sedang diedit, dan penanda apakah dia berbeda dari yang
-- tersimpan. Tanpa penanda itu, siaran `DataChanged` dari sebab lain -- koin
-- bertambah, senjata dibeli -- akan menimpa slider yang sedang digeser pemain.
local draft: Settings.PlayerSettings = Settings.normalize(nil)
local dirty = false

-- --------------------------------------------------------------------------
-- Menggambar
-- --------------------------------------------------------------------------

local function renderSlider(key: string, value: number)
	local slider = sliders[key]
	if slider == nil then
		return
	end
	local fraction = value / Settings.VOLUME_MAX
	slider.fill.Size = UDim2.fromScale(fraction, 1)
	slider.knob.Position = UDim2.fromScale(fraction, 0.5)
	slider.value.Text = tostring(value)
end

local function renderToggle(key: string, on: boolean)
	local toggle = toggles[key]
	if toggle == nil then
		return
	end
	toggle.root.BackgroundColor3 = if on then MenuKit.BLUE else MenuKit.PANEL_2
	toggle.knob.Position = if on then UDim2.new(0, 24, 0.5, 0) else UDim2.new(0, 4, 0.5, 0)
	toggle.knob.BackgroundColor3 = if on then Color3.fromRGB(255, 255, 255) else MenuKit.DIM
end

local function render()
	for id, section in sections do
		local on = id == activeSection
		section.root.Visible = on
		MenuKit.setChip(section.tab, on)
	end

	renderSlider("master", draft.masterVolume)
	renderSlider("music", draft.musicVolume)
	renderSlider("sfx", draft.sfxVolume)
	renderToggle("particles", draft.particles)
	renderToggle("cameraShake", draft.cameraShake)

	for quality, chip in qualityChips do
		MenuKit.setChip(chip, quality == draft.quality)
	end

	local save = saveButton
	if save ~= nil then
		-- Tombol Simpan mati kalau tidak ada yang berubah. Itu sekaligus
		-- penanda keadaan: pemain bisa tahu perubahannya sudah tersimpan tanpa
		-- membaca pesan apa pun.
		MenuKit.setText(save, if dirty then "Simpan" else "Tersimpan")
		MenuKit.setEnabled(save, dirty)
	end
end

local function syncFromProfile()
	draft = ProfileStore.getSettings()
	dirty = false
	render()
end

-- --------------------------------------------------------------------------
-- Membangun
-- --------------------------------------------------------------------------

local function buildRow(parent: Instance, index: number, title: string, note: string): Frame
	local row = MenuKit.card(parent, "Row" .. index, MenuKit.R_MD)
	row.LayoutOrder = index
	row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	MenuKit.padding(row, 18)

	local heading = MenuKit.body(row, "Title", title)
	heading.Size = UDim2.new(0.5, 0, 0, 20)
	heading.Font = Enum.Font.GothamBold

	local sub = MenuKit.sub(row, "Note", note)
	sub.Position = UDim2.fromOffset(0, 20)
	sub.Size = UDim2.new(0.55, 0, 0, 20)
	sub.TextSize = 12

	return row
end

-- Slider dibangun tangan: Roblox tidak punya widget slider sama sekali.
--
-- Yang menangkap gerakan BUKAN knob-nya melainkan tombol tak terlihat selebar
-- jalurnya. Kalau knob yang menangkapnya, pemain harus mengenai kotak 18
-- piksel untuk mulai menggeser, dan klik di tengah jalur -- gerakan yang
-- paling wajar -- tidak melakukan apa pun.
--
-- Posisi dihitung dari `AbsolutePosition`/`AbsoluteSize` jalurnya, bukan dari
-- ukuran yang kita tulis di kode. Seluruh menu hidup di dalam `UIScale` yang
-- menyusut di layar kecil, jadi 220 piksel yang kita tulis bisa jadi 150
-- piksel di layar -- dan slider yang memakai angka tulisan akan melompat.
local function buildSlider(row: Frame, key: string, onChange: (number) -> ()): Slider
	local value = MenuKit.body(row, "Value", "0")
	value.AnchorPoint = Vector2.new(1, 0.5)
	value.Position = UDim2.fromScale(1, 0.5)
	value.Size = UDim2.fromOffset(40, 20)
	value.Font = Enum.Font.GothamBold
	value.TextXAlignment = Enum.TextXAlignment.Right

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -52, 0.5, 0)
	track.Size = UDim2.fromOffset(220, 6)
	track.BackgroundColor3 = MenuKit.PANEL_2
	track.BorderSizePixel = 0
	track.Parent = row
	MenuKit.corner(track, 3)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = MenuKit.BLUE
	fill.BorderSizePixel = 0
	fill.Parent = track
	MenuKit.corner(fill, 3)

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(0, 0.5)
	knob.Size = UDim2.fromOffset(18, 18)
	knob.BackgroundColor3 = MenuKit.BLUE
	knob.BorderSizePixel = 0
	knob.ZIndex = 2
	knob.Parent = track
	MenuKit.corner(knob, 9)

	local grab = Instance.new("TextButton")
	grab.Name = "Grab"
	grab.Text = ""
	grab.AutoButtonColor = false
	grab.BackgroundTransparency = 1
	grab.AnchorPoint = Vector2.new(0.5, 0.5)
	grab.Position = UDim2.fromScale(0.5, 0.5)
	grab.Size = UDim2.new(1, 24, 0, 28)
	grab.ZIndex = 3
	grab.Parent = track

	local dragging = false

	local function applyFromX(x: number)
		local left = track.AbsolutePosition.X
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local fraction = math.clamp((x - left) / width, 0, 1)
		onChange(math.floor(fraction * Settings.VOLUME_MAX + 0.5))
	end

	grab.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		dragging = true
		applyFromX(input.Position.X)
	end)

	-- Gerakan dan lepasnya dibaca dari UserInputService, BUKAN dari tombolnya.
	-- Kursor yang bergerak lebih cepat daripada knob akan keluar dari kotak
	-- tombol di tengah gerakan, dan `grab.InputChanged` berhenti terkirim --
	-- slider lepas sendiri padahal tombol mouse masih ditekan.
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if not dragging then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			applyFromX(input.Position.X)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end)

	local slider: Slider = { root = track, fill = fill, knob = knob, value = value }
	sliders[key] = slider
	return slider
end

local function buildToggle(row: Frame, key: string, onToggle: () -> ()): Toggle
	local button = Instance.new("TextButton")
	button.Name = "Toggle"
	button.Text = ""
	button.AutoButtonColor = false
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.fromScale(1, 0.5)
	button.Size = UDim2.fromOffset(48, 28)
	button.BackgroundColor3 = MenuKit.PANEL_2
	button.BorderSizePixel = 0
	button.Parent = row
	MenuKit.corner(button, 14)

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = UDim2.new(0, 4, 0.5, 0)
	knob.Size = UDim2.fromOffset(20, 20)
	knob.BackgroundColor3 = MenuKit.DIM
	knob.BorderSizePixel = 0
	knob.Parent = button
	MenuKit.corner(knob, 10)

	button.Activated:Connect(onToggle)

	local toggle: Toggle = { root = button, knob = knob }
	toggles[key] = toggle
	return toggle
end

type SectionParts = { section: Frame, rows: Frame }

local function buildSection(parent: Instance, id: string, title: string): SectionParts
	local section = Instance.new("Frame")
	section.Name = "Section_" .. id
	section.BackgroundTransparency = 1
	section.Size = UDim2.fromScale(1, 1)
	section.Visible = false
	section.Parent = parent

	local heading = MenuKit.heading(section, "Heading", title)
	heading.Size = UDim2.new(1, 0, 0, 30)

	local rows = Instance.new("Frame")
	rows.Name = "Rows"
	rows.BackgroundTransparency = 1
	rows.Position = UDim2.fromOffset(0, 44)
	rows.Size = UDim2.new(1, 0, 1, -44)
	rows.Parent = section
	MenuKit.list(rows, Enum.FillDirection.Vertical, ROW_GAP)

	return { section = section, rows = rows }
end

local function markDirty()
	dirty = true
	render()
end

local function buildSettings(stage: Frame)
	local screen = Instance.new("Frame")
	screen.Name = "Settings"
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromScale(1, 1)
	screen.Parent = stage

	-- Panel kiri: jejak, tab, dan dua tombol di dasarnya ------------------
	local side = MenuKit.panel(screen, "Side")
	side.AnchorPoint = Vector2.new(0.5, 0)
	side.Position = UDim2.new(0.5, -(MAIN_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	side.Size = UDim2.fromOffset(SIDE_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(side, 24)

	local back = Instance.new("TextButton")
	back.Name = "Back"
	back.Text = ""
	back.AutoButtonColor = false
	back.BackgroundColor3 = MenuKit.CARD
	back.BorderSizePixel = 0
	back.Size = UDim2.fromOffset(36, 36)
	back.Parent = side
	MenuKit.corner(back, 10)
	local backIcon = Icons.slot(back, "back", 18)
	backIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	backIcon.Position = UDim2.fromScale(0.5, 0.5)
	back.Activated:Connect(function()
		MenuController.go("home")
	end)

	local crumb = MenuKit.body(side, "Crumb", "Settings")
	crumb.Position = UDim2.fromOffset(48, 0)
	crumb.Size = UDim2.new(1, -48, 0, 36)
	crumb.TextColor3 = MenuKit.MUTED
	crumb.TextSize = 14

	local tabList = Instance.new("Frame")
	tabList.Name = "Tabs"
	tabList.BackgroundTransparency = 1
	tabList.Position = UDim2.fromOffset(0, 56)
	tabList.Size = UDim2.new(1, 0, 0, 120)
	tabList.Parent = side
	MenuKit.list(tabList, Enum.FillDirection.Vertical, 6)

	-- Panel kanan: isi tab ------------------------------------------------
	local main = MenuKit.panel(screen, "Main")
	main.AnchorPoint = Vector2.new(0.5, 0)
	main.Position = UDim2.new(0.5, (SIDE_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	main.Size = UDim2.fromOffset(MAIN_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(main, 24)

	local audio = buildSection(main, "audio", "Audio")
	local graphics = buildSection(main, "grafik", "Grafik")
	local audioRows = audio.rows
	local graphicsRows = graphics.rows

	for index, id in SECTION_ORDER do
		local tab = MenuKit.chip(tabList, "Tab_" .. id, "      " .. SECTION_LABEL[id])
		tab.root.LayoutOrder = index
		tab.root.Size = UDim2.new(1, 0, 0, 48)
		tab.root.TextXAlignment = Enum.TextXAlignment.Left
		local icon = Icons.slot(tab.root, SECTION_ICON[id], 24)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 12, 0.5, 0)
		tab.root.Activated:Connect(function()
			activeSection = id
			render()
		end)
		sections[id] = {
			root = if id == "audio" then audio.section else graphics.section,
			tab = tab,
		}
	end

	-- Audio ----------------------------------------------------------------
	local masterRow = buildRow(audioRows, 1, "Volume utama", "Mengatur semua suara")
	buildSlider(masterRow, "master", function(value)
		draft.masterVolume = value
		markDirty()
	end)

	local musicRow = buildRow(audioRows, 2, "Musik", "Musik lobby dan arena")
	buildSlider(musicRow, "music", function(value)
		draft.musicVolume = value
		markDirty()
	end)

	local sfxRow = buildRow(audioRows, 3, "Efek suara", "Tembakan, ledakan, monster")
	buildSlider(sfxRow, "sfx", function(value)
		draft.sfxVolume = value
		markDirty()
	end)

	-- Peringatan jujur, bukan di komentar kode saja. Pemain yang menggeser
	-- slider dan tidak mendengar apa pun berhak tahu kenapa.
	local audioNote = MenuKit.sub(
		audioRows,
		"Note",
		"Game ini belum punya suara sama sekali. Setelan di atas tersimpan dan "
			.. "langsung berlaku begitu suara ditambahkan."
	)
	audioNote.LayoutOrder = 4
	audioNote.Size = UDim2.new(1, 0, 0, 40)
	audioNote.TextSize = 13

	-- Grafik ---------------------------------------------------------------
	local qualityRow =
		buildRow(graphicsRows, 1, "Kualitas efek", "Turunkan kalau game terasa berat")
	local chipRow = Instance.new("Frame")
	chipRow.Name = "Chips"
	chipRow.BackgroundTransparency = 1
	chipRow.AnchorPoint = Vector2.new(1, 0.5)
	chipRow.Position = UDim2.fromScale(1, 0.5)
	chipRow.Size = UDim2.fromOffset(300, 34)
	chipRow.Parent = qualityRow
	local chipLayout = MenuKit.list(chipRow, Enum.FillDirection.Horizontal, 8)
	chipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right

	for index, quality in Settings.QUALITY_ORDER do
		local chip = MenuKit.chip(chipRow, "Quality_" .. quality, Settings.QUALITY_LABEL[quality])
		chip.root.LayoutOrder = index
		chip.root.Size = UDim2.fromOffset(90, 34)
		chip.root.Activated:Connect(function()
			draft.quality = quality
			markDirty()
		end)
		qualityChips[quality] = chip
	end

	local particleRow =
		buildRow(graphicsRows, 2, "Partikel efek", "Ledakan Fork Bomb dan pecahan monster")
	buildToggle(particleRow, "particles", function()
		draft.particles = not draft.particles
		markDirty()
	end)

	local shakeRow =
		buildRow(graphicsRows, 3, "Guncangan kamera", "Saat Core kena pukul atau ada ledakan")
	buildToggle(shakeRow, "cameraShake", function()
		draft.cameraShake = not draft.cameraShake
		markDirty()
	end)

	local graphicsNote = MenuKit.sub(
		graphicsRows,
		"Note",
		"Setelan ini mengatur efek milik game, bukan tingkat grafik Roblox -- "
			.. "yang itu cuma bisa diubah dari menu Roblox sendiri."
	)
	graphicsNote.LayoutOrder = 4
	graphicsNote.Size = UDim2.new(1, 0, 0, 40)
	graphicsNote.TextSize = 13

	-- Dua tombol di dasar panel kiri ---------------------------------------
	local save = MenuKit.button(side, "Save", "Simpan", "primary")
	save.root.AnchorPoint = Vector2.new(0.5, 1)
	save.root.Position = UDim2.fromScale(0.5, 1)
	save.root.Size = UDim2.new(1, 0, 0, 48)
	save.root.Activated:Connect(function()
		if not save.enabled then
			return
		end
		Remotes.Events.SetSettings:FireServer(draft)
	end)
	saveButton = save

	local reset = MenuKit.button(side, "Reset", "Reset ke default", "ghost")
	reset.root.AnchorPoint = Vector2.new(0.5, 1)
	reset.root.Position = UDim2.new(0.5, 0, 1, -58)
	reset.root.Size = UDim2.new(1, 0, 0, 44)
	reset.root.Activated:Connect(function()
		-- Dinormalisasi, bukan disalin langsung dari `Settings.DEFAULTS`:
		-- `normalize` mengembalikan tabel BARU, sementara menyalin
		-- referensinya akan membuat slider berikutnya menulis ke tabel default
		-- milik modul -- dan default itu dipakai semua pemain di server ini.
		draft = Settings.normalize(nil)
		dirty = true
		render()
		MenuController.toast("Pengaturan dikembalikan ke default, tekan Simpan", false)
	end)

	MenuController.registerScreen("settings", screen, function()
		-- Layar dibuka dari apa yang TERSIMPAN, bukan dari draft terakhir.
		-- Pemain yang menggeser slider lalu keluar tanpa menyimpan sudah
		-- memutuskan: perubahannya dibuang.
		syncFromProfile()
	end)
end

-- --------------------------------------------------------------------------
-- Siklus hidup
-- --------------------------------------------------------------------------

function SettingsController.start()
	if started then
		return
	end
	started = true

	buildSettings(MenuController.stage())
	syncFromProfile()

	ProfileStore.onChanged:Connect(function(_data)
		-- Draft yang belum disimpan TIDAK ditimpa. `DataChanged` datang untuk
		-- banyak sebab yang tidak ada hubungannya dengan pengaturan -- koin
		-- bertambah setelah match, senjata dibeli -- dan menimpa draft di
		-- tengah pengaturan berarti slider melompat kembali sambil pemain
		-- memegangnya.
		if dirty then
			return
		end
		syncFromProfile()
	end)

	Remotes.Events.ActionResult.OnClientEvent:Connect(function(raw: unknown)
		if type(raw) ~= "table" then
			return
		end
		local payload = raw :: { [string]: unknown }
		if payload.action ~= "SetSettings" or type(payload.ok) ~= "boolean" then
			return
		end
		local ok = payload.ok :: boolean
		local reason = if type(payload.reason) == "string" then payload.reason :: string else nil
		if ok then
			-- Server sudah menulis. `dirty` dilepas supaya siaran data
			-- berikutnya boleh menjadi sumber kebenaran layar ini lagi.
			dirty = false
			render()
			MenuController.toast(reason or "Pengaturan disimpan", false)
			return
		end
		MenuController.toast(reason or "Pengaturan gagal disimpan", true)
	end)
end

return SettingsController
