--!strict
-- MenuKit.luau — bahasa visual menu lobby.
--
-- KENAPA INI TERPISAH DARI UiKit
--
-- `UiKit.luau` memakai palet abu-abu gelap dan sudut 8px: itu bahasa HUD
-- arena, yang harus hampir tidak terlihat supaya musuh dan pemain yang
-- menarik mata. Menu lobby kebalikannya -- dia satu-satunya hal di layar, jadi
-- dia navy pekat, sudut 28px, dan bergradien.
--
-- Dua bahasa itu tidak bisa tinggal di satu modul tanpa salah satunya kalah:
-- mengubah `UiKit.COLOR_PANEL` jadi navy akan mengubah HUD arena juga, dan HUD
-- yang ikut berganti warna bukan sesuatu yang diminta siapa pun. Jadi modul
-- ini berdiri sendiri dan `UiKit` tidak disentuh.
--
-- UKURAN PIKSEL TETAP, DI DALAM SATU KOTAK YANG DISKALA
--
-- Desainnya dibuat untuk layar 1440x720 dengan angka piksel tetap (kartu 250px,
-- panel radius 28px). Memindahkannya ke UDim2 berskala akan merusak proporsi:
-- radius sudut tidak ikut menyusut, jadi panel yang menyempit di layar kecil
-- akan terlihat seperti kapsul.
--
-- Yang dipakai di sini: seluruh menu digambar di dalam satu Frame berukuran
-- TETAP (`STAGE_WIDTH` x `STAGE_HEIGHT`) yang diberi satu `UIScale`. Layar
-- kecil menyusutkan seluruh kotak itu secara utuh -- teks, sudut, jarak, semua
-- dengan faktor yang sama -- jadi angka piksel dari mockup bisa dipakai apa
-- adanya dan hasilnya tetap sama bentuknya di layar mana pun.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AudioPlayer = require(script.Parent.AudioPlayer)

local MenuKit = {}

-- --------------------------------------------------------------------------
-- Palet dan ukuran
-- --------------------------------------------------------------------------

MenuKit.PANEL = Color3.fromRGB(27, 34, 69)
MenuKit.PANEL_2 = Color3.fromRGB(21, 27, 56)
MenuKit.CARD = Color3.fromRGB(34, 42, 85)
MenuKit.CARD_2 = Color3.fromRGB(40, 49, 99)
MenuKit.TEXT = Color3.fromRGB(238, 241, 255)
MenuKit.MUTED = Color3.fromRGB(140, 148, 199)
MenuKit.DIM = Color3.fromRGB(95, 103, 152)
MenuKit.BLUE = Color3.fromRGB(47, 107, 255)
MenuKit.BLUE_HOVER = Color3.fromRGB(74, 128, 255)
MenuKit.CYAN = Color3.fromRGB(58, 214, 255)
MenuKit.ORANGE = Color3.fromRGB(255, 157, 46)
MenuKit.PINK = Color3.fromRGB(255, 46, 154)
MenuKit.GREEN = Color3.fromRGB(62, 224, 143)
MenuKit.DARK_TEXT = Color3.fromRGB(11, 15, 36)

MenuKit.R_XL = 28
MenuKit.R_LG = 18
MenuKit.R_MD = 12
MenuKit.R_SM = 8

MenuKit.STAGE_WIDTH = 1280
MenuKit.STAGE_HEIGHT = 720

-- --------------------------------------------------------------------------
-- Dasar
-- --------------------------------------------------------------------------

function MenuKit.screenGui(name: string, displayOrder: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	-- Place lobby tidak punya karakter, jadi tidak ada tombol Roblox di atas
	-- yang perlu dihindari. Menu memakai seluruh layar.
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder
	return gui
end

-- Kotak berukuran tetap yang menampung satu layar menu, lengkap dengan UIScale
-- yang mengikuti ukuran viewport. Semua isi layar jadi anak dari sini.
function MenuKit.stage(parent: Instance, name: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(MenuKit.STAGE_WIDTH, MenuKit.STAGE_HEIGHT)
	frame.Parent = parent

	local scale = Instance.new("UIScale")
	scale.Parent = frame

	local camera = Workspace.CurrentCamera

	local function fit()
		local viewport = if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
		if viewport.X <= 0 or viewport.Y <= 0 then
			return
		end
		-- Tidak pernah DIPERBESAR melebihi 1. Desainnya digambar untuk 1280
		-- lebar; di monitor 2560 piksel, membesarkannya dua kali akan membuat
		-- judul setinggi 136 piksel dan teks keterangan setebal jari.
		scale.Scale =
			math.min(1, viewport.X / MenuKit.STAGE_WIDTH, viewport.Y / MenuKit.STAGE_HEIGHT)
	end

	fit()
	if camera ~= nil then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	return frame
end

function MenuKit.corner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

-- Garis tepi tipis. Transparansi, bukan warna gelap: panel menu bertumpuk di
-- atas latar arena yang terang-gelapnya berubah saat kamera bergerak, dan
-- garis yang warnanya dipatok akan hilang di salah satu ujungnya.
function MenuKit.stroke(parent: Instance, transparency: number, color: Color3?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(255, 255, 255)
	stroke.Thickness = 1
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function MenuKit.padding(parent: Instance, all: number): UIPadding
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, all)
	pad.PaddingBottom = UDim.new(0, all)
	pad.PaddingLeft = UDim.new(0, all)
	pad.PaddingRight = UDim.new(0, all)
	pad.Parent = parent
	return pad
end

-- Jarak KIRI-KANAN saja.
--
-- Dipisah dari `padding` karena perbedaannya pernah menghapus teks: badge
-- setinggi 22 piksel yang diberi `padding(9)` menyisakan 4 piksel untuk
-- teksnya, dan yang terlihat di layar bukan "teks kecil" melainkan kotak
-- berwarna kosong. Semua elemen satu baris -- badge, kotak isian, toast --
-- memakai yang ini; yang punya beberapa baris memakai `padding`.
function MenuKit.padX(parent: Instance, amount: number): UIPadding
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, amount)
	pad.PaddingRight = UDim.new(0, amount)
	pad.Parent = parent
	return pad
end

function MenuKit.list(parent: Instance, direction: Enum.FillDirection, gap: number): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
	return layout
end

function MenuKit.grid(parent: Instance, cell: Vector2, gap: Vector2): UIGridLayout
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(cell.X, cell.Y)
	layout.CellPadding = UDim2.fromOffset(gap.X, gap.Y)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
	return layout
end

-- --------------------------------------------------------------------------
-- Panel dan kartu
-- --------------------------------------------------------------------------

function MenuKit.panel(parent: Instance, name: string, radius: number?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = MenuKit.PANEL
	frame.BorderSizePixel = 0
	frame.Parent = parent
	MenuKit.corner(frame, radius or MenuKit.R_XL)
	MenuKit.stroke(frame, 0.94)
	return frame
end

function MenuKit.card(parent: Instance, name: string, radius: number?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = MenuKit.CARD
	frame.BorderSizePixel = 0
	frame.Parent = parent
	MenuKit.corner(frame, radius or MenuKit.R_LG)
	MenuKit.stroke(frame, 0.94)
	return frame
end

-- Cahaya lembut di belakang elemen unggulan.
--
-- Mockup memakai gradien RADIAL berbentuk heksagon. Roblox tidak punya gradien
-- radial sama sekali -- `UIGradient` hanya linear -- dan membuatnya butuh satu
-- gambar yang harus diunggah. Yang dipakai di sini: gradien linear dari atas
-- ke bawah dengan transparansi menanjak di kedua ujung. Bukan heksagon, tapi
-- fungsinya sama: memberi sumber cahaya di belakang objek supaya dia terangkat
-- dari panel, tanpa menambah satu pun aset.
function MenuKit.glow(parent: Instance, name: string, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = 0
	frame.Parent = parent

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = frame

	MenuKit.corner(frame, 120)
	return frame
end

-- --------------------------------------------------------------------------
-- Teks
-- --------------------------------------------------------------------------

local function newText(
	parent: Instance,
	name: string,
	text: string,
	size: number,
	font: Enum.Font,
	color: Color3
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = size
	label.TextColor3 = color
	label.Text = text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = parent
	return label
end

function MenuKit.heading(parent: Instance, name: string, text: string): TextLabel
	return newText(parent, name, text, 26, Enum.Font.GothamBold, MenuKit.TEXT)
end

function MenuKit.body(parent: Instance, name: string, text: string): TextLabel
	return newText(parent, name, text, 15, Enum.Font.Gotham, MenuKit.TEXT)
end

function MenuKit.sub(parent: Instance, name: string, text: string): TextLabel
	local label = newText(parent, name, text, 14, Enum.Font.Gotham, MenuKit.MUTED)
	label.TextWrapped = true
	label.TextYAlignment = Enum.TextYAlignment.Top
	return label
end

function MenuKit.label(parent: Instance, name: string, text: string): TextLabel
	return newText(parent, name, text, 13, Enum.Font.GothamMedium, MenuKit.MUTED)
end

-- --------------------------------------------------------------------------
-- Tombol
-- --------------------------------------------------------------------------

export type ButtonStyle = "primary" | "outline" | "ghost"

export type Button = {
	root: TextButton,
	style: ButtonStyle,
	enabled: boolean,
}

local STYLE_FILL: { [string]: Color3 } = {
	primary = MenuKit.BLUE,
	outline = MenuKit.PANEL_2,
	ghost = MenuKit.CARD,
}

local STYLE_TEXT: { [string]: Color3 } = {
	primary = Color3.fromRGB(255, 255, 255),
	outline = Color3.fromRGB(143, 176, 255),
	ghost = MenuKit.MUTED,
}

function MenuKit.button(parent: Instance, name: string, text: string, style: ButtonStyle): Button
	local button = Instance.new("TextButton")
	button.Name = name
	button.BackgroundColor3 = STYLE_FILL[style]
	button.BackgroundTransparency = if style == "outline" then 1 else 0
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Enum.Font.GothamBold
	button.TextSize = 15
	button.TextColor3 = STYLE_TEXT[style]
	button.Text = text
	button.Size = UDim2.fromOffset(160, 44)
	button.Parent = parent

	MenuKit.corner(button, MenuKit.R_SM)
	if style == "outline" then
		local stroke = MenuKit.stroke(button, 0, MenuKit.BLUE)
		stroke.Thickness = 1.5
	end

	local handle: Button = { root = button, style = style, enabled = true }

	-- Hover digambar sendiri, bukan lewat `AutoButtonColor`. AutoButtonColor
	-- menggelapkan warna latar, dan pada tombol `outline` yang latarnya
	-- transparan, yang tergelapkan adalah ketiadaan -- jadi tombolnya tidak
	-- bereaksi sama sekali saat disentuh kursor.
	button.MouseEnter:Connect(function()
		if not handle.enabled then
			return
		end
		if style == "primary" then
			button.BackgroundColor3 = MenuKit.BLUE_HOVER
		elseif style == "outline" then
			button.BackgroundTransparency = 0.88
		else
			button.TextColor3 = MenuKit.TEXT
		end
	end)
	button.MouseLeave:Connect(function()
		if not handle.enabled then
			return
		end
		if style == "primary" then
			button.BackgroundColor3 = MenuKit.BLUE
		elseif style == "outline" then
			button.BackgroundTransparency = 1
		else
			button.TextColor3 = MenuKit.MUTED
		end
	end)

	-- Bunyi klik dipasang DI SINI, satu kali, bukan di tiap layar yang membuat
	-- tombol. Delapan belas layar yang masing-masing mengingat membunyikan
	-- klik berarti delapan belas kesempatan untuk lupa, dan tombol yang satu
	-- berbunyi sementara tombol di sebelahnya diam terbaca sebagai kerusakan.
	--
	-- `Activated` tidak ditembakkan saat `Active = false`, dan `setEnabled`
	-- yang mematikan tombol juga mematikan itu -- jadi tombol yang sedang
	-- dinonaktifkan tidak berbunyi tanpa perlu diperiksa di sini.
	button.Activated:Connect(AudioPlayer.click)

	return handle
end

-- Tombol dimatikan secara visual DAN fungsional sekaligus. Dua-duanya perlu:
-- yang cuma terlihat redup tetap mengirim remote yang pasti ditolak server,
-- dan yang cuma `Active = false` masih terlihat seperti tombol yang menunggu
-- ditekan.
function MenuKit.setEnabled(handle: Button, enabled: boolean)
	handle.enabled = enabled
	handle.root.Active = enabled
	handle.root.Selectable = enabled
	if enabled then
		handle.root.BackgroundColor3 = STYLE_FILL[handle.style]
		handle.root.BackgroundTransparency = if handle.style == "outline" then 1 else 0
		handle.root.TextColor3 = STYLE_TEXT[handle.style]
		handle.root.TextTransparency = 0
	else
		handle.root.BackgroundColor3 = STYLE_FILL[handle.style]
		handle.root.BackgroundTransparency = if handle.style == "outline" then 1 else 0.55
		handle.root.TextColor3 = STYLE_TEXT[handle.style]
		handle.root.TextTransparency = 0.55
	end
end

function MenuKit.setText(handle: Button, text: string)
	handle.root.Text = text
end

-- Tombol kecil berbentuk pil: filter daftar room, pilihan kualitas grafik,
-- tombol "Ganti" di ringkasan.
export type Chip = { root: TextButton, on: boolean }

function MenuKit.chip(parent: Instance, name: string, text: string): Chip
	local button = Instance.new("TextButton")
	button.Name = name
	button.BackgroundColor3 = MenuKit.CARD
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Enum.Font.GothamMedium
	button.TextSize = 14
	button.TextColor3 = MenuKit.MUTED
	button.Text = text
	button.Size = UDim2.fromOffset(90, 34)
	button.Parent = parent
	MenuKit.corner(button, MenuKit.R_SM)
	button.Activated:Connect(AudioPlayer.click)
	return { root = button, on = false }
end

function MenuKit.setChip(chip: Chip, on: boolean)
	chip.on = on
	chip.root.BackgroundColor3 = if on then MenuKit.BLUE else MenuKit.CARD
	chip.root.TextColor3 = if on then Color3.fromRGB(255, 255, 255) else MenuKit.MUTED
end

-- --------------------------------------------------------------------------
-- Isian dan penanda
-- --------------------------------------------------------------------------

function MenuKit.field(parent: Instance, name: string, placeholder: string): TextBox
	local box = Instance.new("TextBox")
	box.Name = name
	box.BackgroundColor3 = MenuKit.PANEL_2
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Gotham
	box.TextSize = 15
	box.TextColor3 = MenuKit.TEXT
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = MenuKit.DIM
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Size = UDim2.fromOffset(240, 46)
	box.Parent = parent

	MenuKit.corner(box, MenuKit.R_MD)
	local stroke = MenuKit.stroke(box, 0.9)
	MenuKit.padX(box, 14)

	box.Focused:Connect(function()
		stroke.Color = MenuKit.BLUE
		stroke.Transparency = 0
	end)
	box.FocusLost:Connect(function()
		stroke.Color = Color3.fromRGB(255, 255, 255)
		stroke.Transparency = 0.9
	end)

	return box
end

export type BadgeKind = "normal" | "hard" | "lock" | "neutral"

local BADGE_FILL: { [string]: Color3 } = {
	normal = MenuKit.CYAN,
	hard = MenuKit.PINK,
	lock = MenuKit.ORANGE,
	neutral = MenuKit.MUTED,
}

-- Penanda kecil: NORMAL, HARD, PASSWORD.
--
-- Latarnya warna aksen dengan transparansi tinggi, teksnya warna aksen penuh
-- -- sama seperti `rgba(58,214,255,.14)` di mockup. Transparansi, bukan warna
-- navy yang sudah dicampur tangan, supaya satu badge bisa dipakai di atas
-- panel maupun di atas kartu yang warnanya berbeda.
function MenuKit.badge(parent: Instance, name: string, text: string, kind: BadgeKind): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundColor3 = BADGE_FILL[kind]
	label.BackgroundTransparency = 0.86
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 11
	label.TextColor3 = BADGE_FILL[kind]
	label.Text = text
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 22)
	label.Parent = parent
	MenuKit.corner(label, 6)
	MenuKit.padX(label, 9)
	return label
end

function MenuKit.setBadge(label: TextLabel, text: string, kind: BadgeKind)
	label.Text = text
	label.BackgroundColor3 = BADGE_FILL[kind]
	label.TextColor3 = BADGE_FILL[kind]
end

-- Empat batang kecil yang menunjukkan isi room. Lebih cepat dibaca sekilas
-- daripada "2/4", dan keduanya tetap ditampilkan berdampingan di kartu room.
export type Slots = { root: Frame, pips: { Frame } }

function MenuKit.slots(parent: Instance, name: string, count: number): Slots
	local root = Instance.new("Frame")
	root.Name = name
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(count * 32, 8)
	root.Parent = parent
	MenuKit.list(root, Enum.FillDirection.Horizontal, 6)

	local pips: { Frame } = {}
	for index = 1, count do
		local pip = Instance.new("Frame")
		pip.Name = "Pip" .. index
		pip.LayoutOrder = index
		pip.BackgroundColor3 = MenuKit.PANEL_2
		pip.BorderSizePixel = 0
		pip.Size = UDim2.fromOffset(26, 8)
		pip.Parent = root
		MenuKit.corner(pip, 4)
		table.insert(pips, pip)
	end

	return { root = root, pips = pips }
end

function MenuKit.setSlots(slots: Slots, filled: number)
	for index, pip in slots.pips do
		pip.BackgroundColor3 = if index <= filled then MenuKit.BLUE else MenuKit.PANEL_2
	end
end

-- Avatar bulat. Inisial dulu, kepala pemain kalau thumbnail-nya sudah datang.
--
-- `GetUserThumbnailAsync` YIELD lewat jaringan dan bisa gagal, jadi dia tidak
-- pernah dipanggil di jalur menggambar: inisial digambar langsung, permintaan
-- thumbnail berjalan di belakang, dan gambar menutupi inisial hanya kalau
-- berhasil. Daftar room yang menunggu empat permintaan jaringan sebelum
-- menampilkan apa pun akan terasa rusak.
export type Avatar = { root: Frame, initials: TextLabel, image: ImageLabel }

function MenuKit.avatar(parent: Instance, name: string, size: number): Avatar
	local root = Instance.new("Frame")
	root.Name = name
	root.BackgroundColor3 = MenuKit.ORANGE
	root.BorderSizePixel = 0
	root.Size = UDim2.fromOffset(size, size)
	root.Parent = parent
	MenuKit.corner(root, size // 2)

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 135
	gradient.Color = ColorSequence.new(Color3.fromRGB(255, 210, 122), MenuKit.ORANGE)
	gradient.Parent = root

	local initials = Instance.new("TextLabel")
	initials.Name = "Initials"
	initials.BackgroundTransparency = 1
	initials.Size = UDim2.fromScale(1, 1)
	initials.Font = Enum.Font.GothamBlack
	initials.TextSize = math.max(10, math.floor(size * 0.36))
	initials.TextColor3 = Color3.fromRGB(58, 34, 0)
	initials.Text = ""
	initials.Parent = root

	local image = Instance.new("ImageLabel")
	image.Name = "Headshot"
	image.BackgroundTransparency = 1
	image.ImageTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Parent = root
	MenuKit.corner(image, size // 2)

	return { root = root, initials = initials, image = image }
end

local headshotCache: { [number]: string } = {}

function MenuKit.setAvatar(avatar: Avatar, displayName: string, userId: number?)
	local trimmed = string.gsub(displayName, "%s", "")
	avatar.initials.Text = string.upper(string.sub(trimmed, 1, 2))
	avatar.image.ImageTransparency = 1

	if userId == nil or userId <= 0 then
		return
	end

	local cached = headshotCache[userId]
	if cached ~= nil then
		avatar.image.Image = cached
		avatar.image.ImageTransparency = 0
		return
	end

	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(
				userId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
		end)
		if not ok or type(content) ~= "string" then
			return
		end
		headshotCache[userId] = content
		-- Baris daftar dipakai ulang, jadi baris yang diminta thumbnail-nya
		-- bisa sudah menampilkan pemain lain saat jawabannya datang. Inisial
		-- diperiksa ulang supaya kepala orang lain tidak menempel di nama yang
		-- salah.
		if avatar.initials.Text == string.upper(string.sub(trimmed, 1, 2)) then
			avatar.image.Image = content
			avatar.image.ImageTransparency = 0
		end
	end)
end

-- --------------------------------------------------------------------------
-- Batang statistik
-- --------------------------------------------------------------------------

export type Bar = { root: Frame, fill: Frame }

function MenuKit.bar(parent: Instance, name: string): Bar
	local root = Instance.new("Frame")
	root.Name = name
	root.BackgroundColor3 = MenuKit.PANEL_2
	root.BorderSizePixel = 0
	root.Size = UDim2.new(1, 0, 0, 8)
	root.Parent = parent
	MenuKit.corner(root, 4)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = MenuKit.BLUE
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = root
	MenuKit.corner(fill, 4)

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(MenuKit.BLUE, MenuKit.CYAN)
	gradient.Parent = fill

	return { root = root, fill = fill }
end

function MenuKit.setBar(bar: Bar, fraction: number)
	bar.fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
end

-- --------------------------------------------------------------------------
-- Pemberitahuan singkat
-- --------------------------------------------------------------------------

export type Toast = { root: Frame, text: TextLabel, until_: number }

local TOAST_SECONDS = 2.5

function MenuKit.toast(parent: Instance): Toast
	local root = Instance.new("Frame")
	root.Name = "Toast"
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -30)
	root.Size = UDim2.fromOffset(420, 46)
	root.AutomaticSize = Enum.AutomaticSize.X
	root.BackgroundColor3 = MenuKit.PANEL
	root.BorderSizePixel = 0
	root.Visible = false
	root.ZIndex = 50
	root.Parent = parent
	MenuKit.corner(root, MenuKit.R_MD)
	MenuKit.stroke(root, 0.88)

	local text = newText(root, "Text", "", 15, Enum.Font.GothamBold, MenuKit.TEXT)
	text.Size = UDim2.fromScale(1, 1)
	text.TextXAlignment = Enum.TextXAlignment.Center
	MenuKit.padX(text, 20)

	return { root = root, text = text, until_ = 0 }
end

function MenuKit.showToast(toast: Toast, message: string, bad: boolean)
	toast.text.Text = message
	toast.text.TextColor3 = if bad then MenuKit.PINK else MenuKit.TEXT
	toast.root.Visible = true
	toast.until_ = os.clock() + TOAST_SECONDS
end

-- Dipanggil dari denyut satu detik milik controller, bukan dari `task.delay`.
--
-- `task.delay` yang menyembunyikan toast akan menyembunyikan toast BERIKUTNYA
-- kalau dua pesan datang berdekatan -- yang kedua baru tampil setengah detik
-- lalu ikut hilang bersama timer pesan pertama. Dengan tenggat yang disimpan,
-- pesan terakhir selalu dapat waktu penuhnya.
function MenuKit.tickToast(toast: Toast)
	if toast.root.Visible and os.clock() >= toast.until_ then
		toast.root.Visible = false
	end
end

-- --------------------------------------------------------------------------
-- Modal
-- --------------------------------------------------------------------------

export type Modal = { overlay: Frame, panel: Frame }

-- Latar gelap yang menutupi seluruh layar plus satu panel di tengahnya.
--
-- Overlay-nya BUKAN sekadar hiasan: dia Frame yang menangkap klik, jadi tombol
-- di belakang modal tidak bisa ditekan tanpa menutup modal lebih dulu. Modal
-- password yang bisa ditembus kliknya akan membiarkan pemain menekan "Gabung"
-- pada room lain sementara kotak passwordnya masih terbuka.
function MenuKit.modal(parent: Instance, name: string, width: number, height: number): Modal
	local overlay = Instance.new("Frame")
	overlay.Name = name
	overlay.BackgroundColor3 = Color3.fromRGB(8, 10, 35)
	overlay.BackgroundTransparency = 0.4
	overlay.BorderSizePixel = 0
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Visible = false
	overlay.ZIndex = 40
	overlay.Active = true
	overlay.Parent = parent

	local panel = MenuKit.panel(overlay, "Panel")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(width, height)
	panel.ZIndex = 41

	return { overlay = overlay, panel = panel }
end

-- --------------------------------------------------------------------------
-- Gerak
-- --------------------------------------------------------------------------

local POP_TIME = 0.22

-- Layar yang baru muncul naik sedikit sambil memudar masuk. Satu tween, bukan
-- animasi berantai: ini jarak antara "layar berganti" dan "layar berkedip
-- ganti", dan lebih dari itu cuma membuat menu terasa lambat.
function MenuKit.pop(frame: GuiObject)
	local target = frame.Position
	frame.Position = target + UDim2.fromOffset(0, 12)
	TweenService:Create(frame, TweenInfo.new(POP_TIME, Enum.EasingStyle.Quad), {
		Position = target,
	}):Play()
end

return MenuKit
