--!strict
-- MenuController.luau — pemilik layar menu, dan satu-satunya yang berwenang
-- menentukan layar mana yang tampil.
--
-- KENAPA HARUS ADA SATU PEMILIK
--
-- Sebelum ini tiap controller punya ScreenGui sendiri dan menyembunyikan
-- dirinya masing-masing. Dengan dua panel itu masih jalan; dengan enam layar
-- (Home, Join, Create, Loadout, Settings, Room) tidak: setiap layar baru harus
-- tahu cara menyembunyikan lima lainnya, dan satu yang terlewat membuat dua
-- panel bertumpuk di tengah layar. Jumlah pasangan yang harus benar bertumbuh
-- kuadrat terhadap jumlah layar, dan tidak ada tes yang bisa menangkapnya.
--
-- Jadi: satu ScreenGui, satu Frame panggung, satu daftar layar, dan satu
-- fungsi `go()` yang menyalakan satu layar dan mematikan sisanya tanpa perlu
-- tahu apa isinya. Controller lain mendaftarkan layarnya lalu lupa soal
-- navigasi.
--
-- LAYAR YANG DIKUNCI
--
-- Satu kekecualian: begitu pemain ada di dalam room, dia TIDAK boleh berpindah
-- layar. Bukan karena kerapian -- pemain yang membuka Loadout dari dalam room
-- akan mengganti senjatanya setelah room berangkat, dan senjata yang dibawa ke
-- arena sudah dikirim ke server saat berangkat. Yang terjadi: pemain melihat
-- Packet Rifle di menu dan memegang Fork Bomb di arena.
--
-- `lock()` yang dipanggil RoomController menutup seluruh navigasi selama dia
-- di room, dan membukanya kembali saat server berkata dia sudah keluar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Weapons = require(Shared.Modules.Weapons)

local Common = script.Parent.Parent.Common
local Icons = require(Common.Icons)
local MenuKit = require(Common.MenuKit)
local ProfileStore = require(Common.ProfileStore)

local MenuController = {}

local localPlayer = Players.LocalPlayer

type Screen = {
	id: string,
	frame: Frame,
	onShow: (() -> ())?,
}

local started = false
local stageFrame: Frame? = nil
local toastHandle: MenuKit.Toast? = nil

local screens: { [string]: Screen } = {}
local modals: { Frame } = {}
local currentId = "home"
local lockedId: string? = nil

local leaderboardHandler: (() -> ())? = nil

-- HUD kanan atas
local levelLabel: TextLabel? = nil
local coinLabel: TextLabel? = nil
local loadoutHint: TextLabel? = nil

-- Tombol angka di Home. Urutannya dipatok di sini supaya "3" selalu Loadout,
-- termasuk kalau kartunya nanti ditukar tempat di layar.
local HOTKEYS = { "join", "create", "loadout", "settings" }

-- --------------------------------------------------------------------------
-- Navigasi
-- --------------------------------------------------------------------------

function MenuController.current(): string
	return currentId
end

function MenuController.go(id: string)
	local locked = lockedId
	if locked ~= nil and id ~= locked then
		return
	end
	local target = screens[id]
	if target == nil then
		return
	end
	currentId = id
	for screenId, screen in screens do
		local visible = screenId == id
		screen.frame.Visible = visible
	end
	MenuKit.pop(target.frame)
	local onShow = target.onShow
	if onShow ~= nil then
		onShow()
	end
end

-- Paksa satu layar dan tutup navigasi. `nil` membukanya kembali dan pulang ke
-- Home -- yang dipanggil begitu server berkata pemain tidak di room mana pun.
function MenuController.lock(id: string?)
	-- Kuncinya dilepas dulu, SELALU. `go` menolak tujuan apa pun yang bukan
	-- layar terkunci, jadi memasang kunci sebelum pindah akan menolak
	-- perpindahan yang justru sedang diminta.
	lockedId = nil
	if id == nil then
		MenuController.go("home")
		return
	end
	MenuController.go(id)
	lockedId = id
end

function MenuController.isLocked(): boolean
	return lockedId ~= nil
end

function MenuController.registerScreen(id: string, frame: Frame, onShow: (() -> ())?)
	frame.Visible = false
	screens[id] = { id = id, frame = frame, onShow = onShow }
end

function MenuController.registerModal(frame: Frame)
	table.insert(modals, frame)
end

function MenuController.bindLeaderboard(handler: () -> ())
	leaderboardHandler = handler
end

-- --------------------------------------------------------------------------
-- Panggung
-- --------------------------------------------------------------------------

function MenuController.stage(): Frame
	local frame = stageFrame
	if frame == nil then
		error("MenuController.stage() dipanggil sebelum start()", 2)
	end
	return frame
end

function MenuController.toast(message: string, bad: boolean)
	local handle = toastHandle
	if handle == nil then
		return
	end
	MenuKit.showToast(handle, message, bad)
end

-- --------------------------------------------------------------------------
-- Membangun
-- --------------------------------------------------------------------------

local function buildHud(stage: Frame)
	local pill = Instance.new("Frame")
	pill.Name = "Hud"
	pill.AnchorPoint = Vector2.new(1, 0)
	pill.Position = UDim2.new(1, -24, 0, 20)
	pill.Size = UDim2.fromOffset(230, 44)
	pill.BackgroundColor3 = MenuKit.PANEL_2
	pill.BackgroundTransparency = 0.15
	pill.BorderSizePixel = 0
	pill.ZIndex = 30
	pill.Parent = stage
	MenuKit.corner(pill, 22)
	MenuKit.stroke(pill, 0.88)

	local layout = MenuKit.list(pill, Enum.FillDirection.Horizontal, 8)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = pill

	local levelIcon = Icons.slot(pill, "level", 22)
	levelIcon.LayoutOrder = 1

	local level = MenuKit.body(pill, "Level", "Lv 1")
	level.LayoutOrder = 2
	level.Font = Enum.Font.GothamBold
	level.TextSize = 14
	level.TextColor3 = MenuKit.ORANGE
	level.Size = UDim2.fromOffset(46, 22)
	levelLabel = level

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.LayoutOrder = 3
	divider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	divider.BackgroundTransparency = 0.88
	divider.BorderSizePixel = 0
	divider.Size = UDim2.fromOffset(1, 22)
	divider.Parent = pill

	local coinIcon = Icons.slot(pill, "coin", 20)
	coinIcon.LayoutOrder = 4

	local coins = MenuKit.body(pill, "Coins", "0")
	coins.LayoutOrder = 5
	coins.Font = Enum.Font.GothamBold
	coins.TextSize = 16
	coins.Size = UDim2.fromOffset(64, 22)
	coinLabel = coins

	-- Tombol "+" tidak membuka toko apa pun, dan itu disengaja: koin di game
	-- ini cuma didapat dari menyelesaikan wave. Tombolnya ada supaya pertanyaan
	-- "bagaimana menambah koin" terjawab di tempat pemain menanyakannya, bukan
	-- supaya ada yang bisa dibeli.
	local plus = Instance.new("TextButton")
	plus.Name = "Plus"
	plus.LayoutOrder = 6
	plus.Text = ""
	plus.AutoButtonColor = false
	plus.BackgroundColor3 = MenuKit.BLUE
	plus.BorderSizePixel = 0
	plus.Size = UDim2.fromOffset(32, 32)
	plus.Parent = pill
	MenuKit.corner(plus, 16)
	local plusIcon = Icons.slot(plus, "plus", 16)
	plusIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	plusIcon.Position = UDim2.fromScale(0.5, 0.5)
	plus.Activated:Connect(function()
		MenuController.toast("Koin didapat dari menyelesaikan wave", false)
	end)
	plus.MouseEnter:Connect(function()
		plus.BackgroundColor3 = MenuKit.BLUE_HOVER
	end)
	plus.MouseLeave:Connect(function()
		plus.BackgroundColor3 = MenuKit.BLUE
	end)
end

-- Judul game, murni teks.
--
-- Efek glitch di mockup dibuat dari dua salinan teks yang digeser tiga piksel
-- ke kiri dan kanan dengan warna pink dan sian. Di Roblox itu tiga TextLabel
-- bertumpuk, dan hasilnya sama persis -- tidak ada yang hilang dari
-- penerjemahan ini.
--
-- Yang TIDAK bisa diterjemahkan: `letter-spacing`. TextLabel Roblox tidak
-- punya properti itu sama sekali. Untuk subjudul yang spasi hurufnya 14px di
-- mockup, jarak itu ditiru dengan menyelipkan spasi antar huruf. Cara itu
-- hanya layak untuk satu kata pendek yang tidak pernah berubah; jangan
-- dipakai untuk teks yang dibaca sebagai kalimat.
local function spaced(word: string): string
	local letters = {}
	for index = 1, #word do
		table.insert(letters, string.sub(word, index, index))
	end
	return table.concat(letters, " ")
end

local function buildTitle(parent: Instance)
	local wrap = Instance.new("Frame")
	wrap.Name = "Title"
	wrap.BackgroundTransparency = 1
	wrap.AnchorPoint = Vector2.new(0.5, 0)
	wrap.Position = UDim2.new(0.5, 0, 0, 56)
	wrap.Size = UDim2.fromOffset(820, 190)
	wrap.Parent = parent

	local glow = MenuKit.glow(wrap, "Glow", MenuKit.PINK)
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.42)
	glow.Size = UDim2.fromOffset(620, 230)

	local function titleLayer(name: string, color: Color3, offsetX: number, zIndex: number)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(offsetX, 0)
		label.Size = UDim2.new(1, 0, 0, 86)
		label.Font = Enum.Font.GothamBlack
		label.TextSize = 68
		label.TextColor3 = color
		label.Text = spaced("MALWARE")
		label.ZIndex = zIndex
		label.Parent = wrap
		return label
	end

	titleLayer("GlitchPink", MenuKit.PINK, 3, 1)
	titleLayer("GlitchCyan", MenuKit.CYAN, -3, 1)
	titleLayer("Main", Color3.fromRGB(255, 255, 255), 0, 2)

	local ribbon = Instance.new("Frame")
	ribbon.Name = "Ribbon"
	ribbon.AnchorPoint = Vector2.new(0.5, 0)
	ribbon.Position = UDim2.new(0.5, 0, 0, 92)
	ribbon.Size = UDim2.fromOffset(430, 44)
	ribbon.BackgroundColor3 = MenuKit.PINK
	ribbon.BorderSizePixel = 0
	ribbon.ZIndex = 3
	ribbon.Parent = wrap
	MenuKit.corner(ribbon, 6)

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(MenuKit.PINK, MenuKit.ORANGE)
	gradient.Parent = ribbon

	local word = MenuKit.body(ribbon, "Word", spaced("INVASION"))
	word.Size = UDim2.fromScale(1, 1)
	word.Font = Enum.Font.GothamBlack
	word.TextSize = 26
	word.TextColor3 = MenuKit.DARK_TEXT
	word.TextXAlignment = Enum.TextXAlignment.Center
	word.ZIndex = 4

	local tagline = MenuKit.sub(
		wrap,
		"Tagline",
		"Server diserang. Pertahankan 3 alur sebelum malware menembus sistem."
	)
	tagline.AnchorPoint = Vector2.new(0.5, 0)
	tagline.Position = UDim2.new(0.5, 0, 0, 152)
	tagline.Size = UDim2.fromOffset(700, 24)
	tagline.TextXAlignment = Enum.TextXAlignment.Center
	tagline.TextColor3 = Color3.fromRGB(201, 207, 251)
	tagline.TextSize = 15
end

local CARD_WIDTH = 265
local CARD_HEIGHT = 250
local CARD_GAP = 18

local function buildMenuCard(
	parent: Instance,
	index: number,
	iconKey: string,
	title: string,
	description: string,
	screenId: string
): TextLabel
	local button = Instance.new("TextButton")
	button.Name = "Card_" .. screenId
	button.LayoutOrder = index
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundColor3 = MenuKit.PANEL
	button.BorderSizePixel = 0
	button.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
	button.Parent = parent
	MenuKit.corner(button, MenuKit.R_XL)
	local stroke = MenuKit.stroke(button, 0.94)
	MenuKit.padding(button, 24)

	local glow = MenuKit.glow(button, "Glow", MenuKit.BLUE)
	glow.AnchorPoint = Vector2.new(0.5, 0)
	glow.Position = UDim2.new(0.5, 0, 0, -14)
	glow.Size = UDim2.fromOffset(190, 200)

	local icon = Icons.slot(button, iconKey, 96)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 10)
	icon.ZIndex = 2

	local hotkey = MenuKit.label(button, "Hotkey", tostring(index))
	hotkey.AnchorPoint = Vector2.new(1, 0)
	hotkey.Position = UDim2.new(1, 0, 0, -8)
	hotkey.Size = UDim2.fromOffset(20, 18)
	hotkey.TextColor3 = MenuKit.DIM
	hotkey.TextXAlignment = Enum.TextXAlignment.Right
	hotkey.ZIndex = 2

	local heading = MenuKit.body(button, "Title", title)
	heading.AnchorPoint = Vector2.new(0.5, 1)
	heading.Position = UDim2.new(0.5, 0, 1, -52)
	heading.Size = UDim2.new(1, 0, 0, 26)
	heading.Font = Enum.Font.GothamBold
	heading.TextSize = 20
	heading.TextXAlignment = Enum.TextXAlignment.Center
	heading.ZIndex = 2

	local detail = MenuKit.sub(button, "Detail", description)
	detail.AnchorPoint = Vector2.new(0.5, 1)
	detail.Position = UDim2.fromScale(0.5, 1)
	detail.Size = UDim2.new(1, 0, 0, 48)
	detail.TextSize = 13
	detail.TextXAlignment = Enum.TextXAlignment.Center
	detail.ZIndex = 2

	button.MouseEnter:Connect(function()
		stroke.Color = MenuKit.BLUE
		stroke.Transparency = 0.35
		button.BackgroundColor3 = MenuKit.CARD
	end)
	button.MouseLeave:Connect(function()
		stroke.Color = Color3.fromRGB(255, 255, 255)
		stroke.Transparency = 0.94
		button.BackgroundColor3 = MenuKit.PANEL
	end)
	button.Activated:Connect(function()
		MenuController.go(screenId)
	end)

	return detail
end

local function buildHome(stage: Frame)
	local screen = Instance.new("Frame")
	screen.Name = "Home"
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromScale(1, 1)
	screen.Parent = stage

	buildTitle(screen)

	local grid = Instance.new("Frame")
	grid.Name = "Cards"
	grid.BackgroundTransparency = 1
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.Position = UDim2.new(0.5, 0, 0, 268)
	grid.Size = UDim2.fromOffset(CARD_WIDTH * 4 + CARD_GAP * 3, CARD_HEIGHT)
	grid.Parent = screen
	local layout = MenuKit.list(grid, Enum.FillDirection.Horizontal, CARD_GAP)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	buildMenuCard(
		grid,
		1,
		"menu_join",
		"Join Room",
		"Gabung room pemain lain yang sedang menunggu",
		"join"
	)
	buildMenuCard(
		grid,
		2,
		"menu_create",
		"Create Room",
		"Buat room sendiri, atur mode dan password",
		"create"
	)
	loadoutHint =
		buildMenuCard(grid, 3, "menu_loadout", "Loadout", "Senjata dipakai: belum ada", "loadout")
	buildMenuCard(
		grid,
		4,
		"menu_settings",
		"Settings",
		"Volume suara dan kualitas grafik",
		"settings"
	)

	local board = MenuKit.button(screen, "Leaderboard", "Leaderboard", "outline")
	board.root.AnchorPoint = Vector2.new(0.5, 0)
	board.root.Position = UDim2.new(0.5, 0, 0, 552)
	board.root.Size = UDim2.fromOffset(210, 44)
	local boardIcon = Icons.slot(board.root, "leaderboard", 20)
	boardIcon.AnchorPoint = Vector2.new(0, 0.5)
	boardIcon.Position = UDim2.new(0, 14, 0.5, 0)
	board.root.Text = "      Leaderboard"
	board.root.Activated:Connect(function()
		local handler = leaderboardHandler
		if handler ~= nil then
			handler()
		end
	end)

	MenuController.registerScreen("home", screen, nil)
end

-- --------------------------------------------------------------------------
-- Menggambar HUD
-- --------------------------------------------------------------------------

local function weaponName(weaponId: string): string
	local def = Weapons[weaponId]
	return if def ~= nil then def.name else weaponId
end

function MenuController.syncHud()
	local level = levelLabel
	local coins = coinLabel
	local hint = loadoutHint
	if level == nil or coins == nil or hint == nil then
		return
	end

	local data = ProfileStore.get()
	if data == nil then
		level.Text = "Lv -"
		coins.Text = "..."
		hint.Text = "Memuat data pemain..."
		return
	end

	-- Angkanya saja. Kata "Lv" datang dari slot ikon di sebelahnya -- yang
	-- menampilkan teks cadangan "Lv" selama gambarnya belum ada -- dan menulis
	-- "Lv %d" di sini membuat HUD berbunyi "Lv Lv 2".
	level.Text = tostring(data.level)
	coins.Text = tostring(data.coins)
	hint.Text = "Senjata dipakai: " .. weaponName(data.equippedWeapon)
end

-- --------------------------------------------------------------------------
-- Papan tombol
-- --------------------------------------------------------------------------

local function topModal(): Frame?
	-- Dari belakang ke depan: yang terakhir dibuka yang paling atas, dan Esc
	-- harus menutup yang itu lebih dulu.
	for index = #modals, 1, -1 do
		local modal = modals[index]
		if modal.Visible then
			return modal
		end
	end
	return nil
end

local function bindKeyboard()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		-- `processed` benar saat ketikan sudah dimakan TextBox. Tanpa
		-- pemeriksaan ini, mengetik "1" di kotak password akan melompat ke
		-- layar Join Room di tengah pengisian.
		if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		if input.KeyCode == Enum.KeyCode.Escape then
			local modal = topModal()
			if modal ~= nil then
				modal.Visible = false
				return
			end
			if not MenuController.isLocked() and currentId ~= "home" then
				MenuController.go("home")
			end
			return
		end

		if currentId ~= "home" or MenuController.isLocked() then
			return
		end
		local digits = {
			[Enum.KeyCode.One] = 1,
			[Enum.KeyCode.Two] = 2,
			[Enum.KeyCode.Three] = 3,
			[Enum.KeyCode.Four] = 4,
		}
		local index = digits[input.KeyCode]
		if index ~= nil then
			MenuController.go(HOTKEYS[index])
		end
	end)
end

-- --------------------------------------------------------------------------
-- Siklus hidup
-- --------------------------------------------------------------------------

function MenuController.start()
	if started then
		return
	end
	started = true

	local screen = MenuKit.screenGui("Menu", 10)
	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	local stage = MenuKit.stage(screen, "Stage")
	stageFrame = stage

	toastHandle = MenuKit.toast(stage)
	buildHud(stage)
	buildHome(stage)

	bindKeyboard()

	ProfileStore.onChanged:Connect(function(_data)
		MenuController.syncHud()
	end)
	MenuController.syncHud()

	-- Satu denyut untuk seluruh menu, dipakai toast. Satu detik cukup: toast
	-- hidup 2,5 detik, jadi selisih terburuknya satu detik lebih lama.
	task.spawn(function()
		while true do
			task.wait(1)
			local handle = toastHandle
			if handle ~= nil then
				MenuKit.tickToast(handle)
			end
		end
	end)

	MenuController.go("home")
end

return MenuController
