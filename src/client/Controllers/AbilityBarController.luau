--!strict
-- AbilityBarController.luau — SELURUH HUD BAWAH: bar HP dan stamina, empat
-- kartu kemampuan, dan strip tombol gerakan.
--
-- KENAPA SATU FILE, BUKAN TIGA
--
-- Dulu bagian bawah layar digambar dua controller yang tidak saling kenal:
-- empat kotak kemampuan di sini, panel stamina plus baris petunjuk tombol di
-- `StanceController`. Keduanya memilih sendiri jaraknya dari tepi bawah, dan
-- karena tidak ada yang tahu tinggi yang lain, keduanya bertindihan di layar
-- -- terlihat jelas di tangkapan layar playtest 26 Desember 2026: tulisan
-- "Shift lari" tercetak menembus kartu "Ayun Lebar".
--
-- Shift sendiri sudah tidak ada lagi di strip itu: berlari jadi gratis dan
-- otomatis pada hari yang sama, jadi yang tersisa WASD, C, Q, dan Space.
--
-- Tata letak yang bertindihan tidak bisa diperbaiki dengan menggeser salah
-- satunya beberapa piksel, karena yang satu tidak pernah tahu kapan yang lain
-- berubah tinggi. Jadi sekarang SATU file memegang seluruh tumpukan bawah dan
-- menyusunnya dari satu bingkai induk: tiga baris, tingginya dijumlahkan di
-- satu tempat, dan tidak ada yang bisa menabrak siapa pun.
--
-- `StanceController` tinggal mengurus input: C, Q, dan tombol sentuh.
--
-- COOLDOWN DIHITUNG DI CLIENT, DIMULAI OLEH SERVER
--
-- Server mengirim satu pesan saat kemampuan dipakai: slot apa, dan cooldown
-- berapa detik. Sisanya dihitung di sini tiap frame. Server yang mengirim
-- sisa detik 60 kali per detik untuk empat slot kali empat pemain adalah 960
-- pesan per detik untuk angka yang bisa dihitung siapa pun dari dua angka.
--
-- Akibatnya bar ini bisa meleset beberapa puluh milidetik dari server, dan itu
-- tidak apa-apa: yang menolak serangan tetap server, dan dia punya toleransi
-- 50 ms justru untuk selisih semacam ini.
--
-- RUPANYA MENGIKUTI RANCANGAN DAFFA
--
-- Garis aksen tipis di puncak tiap kartu, satu warna per slot, lencana tombol
-- di kiri atas, sisa cooldown sebagai angka di kanan atas, dan tirai gelap
-- yang naik dari bawah. Bar HP berganti warna hijau, kuning, merah mengikuti
-- isinya, dengan tanda KRITIS di bawah 30 persen.
--
-- Yang TIDAK ada di rancangan tapi tetap digambar: bar stamina. Dia mekanik
-- yang hidup -- sprint dan dash memakannya -- dan menghapusnya dari layar
-- berarti pemain kehabisan tenaga tanpa pernah melihat sebabnya. Dibuat tipis
-- dan ditempel langsung di bawah bar HP supaya terbaca sebagai takaran kedua,
-- bukan sebagai panel tersendiri.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local MoveRules = require(Shared.Modules.MoveRules)
local Remotes = require(Shared.Remotes)
local Device = require(script.Parent.Parent.Common.Device)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local MatchStore = require(script.Parent.MatchStore)

local AbilityBarController = {}

local started = false

-- --------------------------------------------------------------------------
-- Ukuran
-- --------------------------------------------------------------------------

-- Lebar seluruh tumpukan. Satu angka untuk semua perangkat: yang membuatnya
-- muat di ponsel bukan angka kedua yang lebih kecil, melainkan `UIScale` di
-- bawah, yang mengecilkan tumpukan ini beserta seluruh isinya sekaligus.
--
-- Sempat ada angka kedua (560 untuk sentuh), dan itu keliru arah: dia
-- mempersempit kartu tanpa memendekkan tumpukannya, padahal yang langka di
-- ponsel yang dipegang mendatar adalah TINGGI, bukan lebar. Hasilnya kartu
-- yang namanya terpotong di layar yang tetap sesak.
local STACK_WIDTH = 700
local BOTTOM_MARGIN = 16

local BARS_HEIGHT = 46
local CARD_HEIGHT = 84
local PILLS_HEIGHT = 26
local ROW_GAP = 10

-- Strip pil tidak dipasang di layar sentuh, dan ini membuang baris, bukan
-- sekadar mengecilkannya.
--
-- Isinya memang betul, tapi di ponsel semuanya sudah dikatakan di tempat lain:
-- tiap kartu sudah menuliskan "Ketuk" atau "Tahan" di badannya sendiri, tombol
-- JONGKOK dan DASH sudah bertuliskan namanya, dan stik gerak dengan geser
-- untuk melihat adalah dua hal yang dibawa Roblox sendiri ke setiap game
-- ponsel. Satu-satunya yang dibayar strip ini adalah 36 piksel tinggi di layar
-- yang tingginya cuma 440.
local SHOW_PILLS = not Device.isTouchOnly()

local BARS_TOP = 0
local CARDS_TOP = BARS_TOP + BARS_HEIGHT + ROW_GAP
local PILLS_TOP = CARDS_TOP + CARD_HEIGHT + ROW_GAP
local STACK_HEIGHT = if SHOW_PILLS then PILLS_TOP + PILLS_HEIGHT else CARDS_TOP + CARD_HEIGHT

local CARD_GAP = 12
local CARD_WIDTH = (STACK_WIDTH - CARD_GAP * 3) // 4

local PANEL_BG = Color3.fromRGB(11, 21, 37)
local TRACK_BG = Color3.fromRGB(9, 15, 28)
local EDGE = Color3.fromRGB(148, 163, 184)
local DIM = Color3.fromRGB(148, 163, 184)

local EMERALD = Color3.fromRGB(16, 185, 129)
local AMBER = Color3.fromRGB(245, 158, 11)
local RED = Color3.fromRGB(239, 68, 68)
local CYAN = Color3.fromRGB(0, 229, 255)
local ICE = Color3.fromRGB(56, 189, 248)

-- Satu warna per slot, dan warnanya tetap walaupun senjatanya berganti. Slot
-- yang warnanya ikut berubah akan memaksa pemain membaca ulang keempat kartu
-- tiap kali bentuknya naik; yang tetap bisa dikenali dari sudut mata.
local SLOT_TINTS: { [string]: Color3 } = {
	light = CYAN,
	heavy = AMBER,
	ranged = ICE,
	support = EMERALD,
}

-- Tombol apa yang ditekan untuk tiap slot. Ditulis di satu tempat supaya
-- label di layar tidak pernah bisa berbeda dengan yang dibaca InputController.
local KEYS: { [string]: string } = {
	light = "Klik",
	heavy = "Tahan",
	ranged = "Klik kanan",
	support = "F",
}

-- Dan tombol apa yang ditekan di layar sentuh. Daftar kedua, bukan satu daftar
-- yang ditulis ulang: label "Klik kanan" di ponsel bukan sekadar kurang tepat,
-- dia menyuruh pemain mencari sesuatu yang tidak ada di perangkatnya.
--
-- Di sentuh kartunya SENDIRI yang jadi tombolnya, jadi yang perlu diberitahu
-- cuma caranya: ketuk, atau tahan untuk lemparan yang makin jauh.
local TOUCH_KEYS: { [string]: string } = {
	light = "Ketuk",
	heavy = "Ketuk",
	ranged = "Tahan",
	support = "Ketuk",
}

local function keyLabel(slotName: string): string
	if Device.isTouchOnly() then
		return TOUCH_KEYS[slotName] or ""
	end
	return KEYS[slotName] or ""
end

-- Diisi `InputController` lewat `bindTouch`. TIDAK di-require dari sini:
-- `InputController` sudah me-require file ini untuk membaca cooldown, dan
-- me-require-nya balik akan membuat lingkaran yang gagal dimuat di runtime,
-- bukan di waktu analisis.
--
-- Dibaca saat tombolnya DITEKAN, bukan saat dibuat, jadi urutan start() kedua
-- controller tidak jadi syarat yang harus diingat orang.
export type TouchHandlers = {
	useSlot: (string) -> (),
	pressRanged: () -> (),
	releaseRanged: () -> (),
}

local touchHandlers: TouchHandlers? = nil

-- Strip paling bawah. Tombolnya tidak ditangani di sini -- `StanceController`
-- dan Roblox sendiri yang menanganinya -- jadi daftar ini murni penanda, dan
-- satu-satunya yang dibaca dari tombolnya adalah apakah dia sedang ditekan.
type Pill = {
	root: Frame,
	box: Frame,
	key: TextLabel,
	text: TextLabel,
	codes: { Enum.KeyCode },
}

local PILL_DEFS: { { key: string, text: string, codes: { Enum.KeyCode } } } = {
	{
		key = "WASD",
		text = "Gerak",
		codes = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D },
	},
	{
		key = "C",
		text = "Jongkok",
		codes = { Enum.KeyCode.C, Enum.KeyCode.LeftControl },
	},
	{ key = "Q", text = "Dash", codes = { Enum.KeyCode.Q } },
	{ key = "Space", text = "Lompat", codes = { Enum.KeyCode.Space } },
}

-- Strip yang sama untuk pemain sentuh. Isinya bukan terjemahan satu per satu
-- dari yang di atas, melainkan jawaban atas pertanyaan yang berbeda: pemain PC
-- bertanya "tombol mana", pemain ponsel bertanya "bagian layar yang mana".
--
-- `codes` sengaja kosong. Sorotan pil dibaca dari `IsKeyDown`, dan di
-- perangkat tanpa keyboard tidak ada yang pernah ditekan -- daftar kosong
-- membuat sorotan itu mati dengan sendirinya, tanpa satu pun cabang if
-- tambahan di loop tiap frame.
local TOUCH_PILL_DEFS: { { key: string, text: string, codes: { Enum.KeyCode } } } = {
	{ key = "Stik", text = "Gerak", codes = {} },
	{ key = "Geser", text = "Bidik", codes = {} },
	{ key = "Kartu", text = "Serang", codes = {} },
	{ key = "Kanan", text = "Jongkok, dash, lompat", codes = {} },
}

local function pillDefs(): { { key: string, text: string, codes: { Enum.KeyCode } } }
	if Device.isTouchOnly() then
		return TOUCH_PILL_DEFS
	end
	return PILL_DEFS
end

type Slot = {
	frame: Frame,
	stroke: UIStroke,
	title: TextLabel,
	key: TextLabel,
	cover: Frame,
	timer: TextLabel,
	readyAt: number,
	cooldown: number,
}

local gui: ScreenGui? = nil
local slots: { [string]: Slot } = {}
local pills: { Pill } = {}
local shownWeaponId: string? = nil

local hpFill: Frame? = nil
local hpTrack: Frame? = nil
local hpValue: TextLabel? = nil
local hpTag: TextLabel? = nil
local staminaFill: Frame? = nil

local function currentWeaponId(): string
	local state = MatchStore.getFormState()
	if state == nil then
		return "weapon_starter"
	end
	return state.weaponId or state.formId or "weapon_starter"
end

-- --------------------------------------------------------------------------
-- Potongan gambar
-- --------------------------------------------------------------------------

local function label(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	text: string,
	font: Enum.Font,
	textSize: number,
	color: Color3
): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.Position = position
	item.Size = size
	item.BackgroundTransparency = 1
	item.Font = font
	item.TextSize = textSize
	item.TextColor3 = color
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Text = text
	item.Parent = parent
	return item
end

local function block(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	transparency: number,
	radius: number
): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency
	frame.BorderSizePixel = 0
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = frame

	return frame
end

local function buildBars(parent: Instance)
	local row = Instance.new("Frame")
	row.Name = "Bars"
	row.Position = UDim2.fromOffset(0, BARS_TOP)
	row.Size = UDim2.new(1, 0, 0, BARS_HEIGHT)
	row.BackgroundTransparency = 1
	row.Parent = parent

	label(
		row,
		"HpTitle",
		UDim2.fromOffset(2, 0),
		UDim2.fromOffset(40, 16),
		"HP",
		Enum.Font.Michroma,
		13,
		Color3.fromRGB(241, 245, 249)
	)

	local tag = label(
		row,
		"Tag",
		UDim2.fromOffset(46, 1),
		UDim2.fromOffset(60, 14),
		"KRITIS",
		Enum.Font.GothamBold,
		11,
		RED
	)
	tag.Visible = false
	hpTag = tag

	local value = label(
		row,
		"HpValue",
		UDim2.new(1, -200, 0, 0),
		UDim2.fromOffset(198, 16),
		"",
		Enum.Font.GothamBold,
		14,
		EMERALD
	)
	value.TextXAlignment = Enum.TextXAlignment.Right
	hpValue = value

	local track =
		block(row, "HpTrack", UDim2.fromOffset(0, 18), UDim2.new(1, 0, 0, 14), TRACK_BG, 0.1, 3)
	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = EMERALD
	trackStroke.Thickness = 1
	trackStroke.Transparency = 0.6
	trackStroke.Parent = track
	hpTrack = track

	hpFill = block(track, "Fill", UDim2.fromOffset(2, 2), UDim2.new(1, -4, 1, -4), EMERALD, 0, 2)

	-- Stamina: tipis, tanpa judul, menempel di bawah bar HP. Dia takaran
	-- kedua, bukan panel kedua.
	local staminaTrack =
		block(row, "StaminaTrack", UDim2.fromOffset(0, 36), UDim2.new(1, 0, 0, 6), TRACK_BG, 0.1, 3)
	staminaFill =
		block(staminaTrack, "Fill", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), ICE, 0.15, 3)
end

local function buildCards(parent: Instance)
	for index, slotName in Abilities.SLOTS do
		local tint = SLOT_TINTS[slotName] or CYAN

		local frame = block(
			parent,
			slotName,
			UDim2.fromOffset((index - 1) * (CARD_WIDTH + CARD_GAP), CARDS_TOP),
			UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
			PANEL_BG,
			0.18,
			4
		)
		frame.ClipsDescendants = true

		local stroke = Instance.new("UIStroke")
		stroke.Color = EDGE
		stroke.Thickness = 1
		stroke.Transparency = 0.75
		stroke.Parent = frame

		-- Garis aksen di puncak kartu. Dua piksel, dan itu yang membedakan
		-- empat kotak abu-abu dari empat tombol yang punya watak sendiri.
		block(frame, "Accent", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 2), tint, 0.1, 0)

		local keyBox = block(
			frame,
			"KeyBox",
			UDim2.fromOffset(10, 12),
			UDim2.fromOffset(0, 18),
			Color3.fromRGB(30, 41, 59),
			0.1,
			3
		)
		keyBox.AutomaticSize = Enum.AutomaticSize.X

		local keyStroke = Instance.new("UIStroke")
		keyStroke.Color = tint
		keyStroke.Thickness = 1
		keyStroke.Transparency = 0.55
		keyStroke.Parent = keyBox

		local keyPad = Instance.new("UIPadding")
		keyPad.PaddingLeft = UDim.new(0, 6)
		keyPad.PaddingRight = UDim.new(0, 6)
		keyPad.Parent = keyBox

		local key = label(
			keyBox,
			"Key",
			UDim2.fromScale(0, 0),
			UDim2.fromScale(0, 1),
			keyLabel(slotName),
			Enum.Font.GothamBold,
			11,
			tint
		)
		key.AutomaticSize = Enum.AutomaticSize.X

		local timer = label(
			frame,
			"Timer",
			UDim2.new(1, -58, 0, 12),
			UDim2.fromOffset(48, 18),
			"",
			Enum.Font.Code,
			13,
			tint
		)
		timer.TextXAlignment = Enum.TextXAlignment.Right
		timer.ZIndex = 20

		local title = label(
			frame,
			"Title",
			UDim2.fromOffset(10, CARD_HEIGHT - 32),
			UDim2.new(1, -20, 0, 22),
			"",
			Enum.Font.Michroma,
			13,
			Color3.fromRGB(248, 250, 252)
		)
		title.TextTruncate = Enum.TextTruncate.AtEnd

		-- Tirai gelap yang menutupi kartu selama cooldown, menyusut dari atas
		-- ke bawah. Tingginya yang berubah, bukan warnanya: perubahan bentuk
		-- terbaca di sudut mata, perubahan warna tidak.
		local cover = Instance.new("Frame")
		cover.Name = "Cover"
		cover.BackgroundColor3 = Color3.fromRGB(3, 7, 18)
		cover.BackgroundTransparency = 0.2
		cover.BorderSizePixel = 0
		cover.AnchorPoint = Vector2.new(0, 1)
		cover.Position = UDim2.fromScale(0, 1)
		cover.Size = UDim2.fromScale(1, 0)
		cover.ZIndex = 10
		cover.Parent = frame

		-- Garis di bibir tirai. Tanpa ini tepi atasnya cuma batas gelap ke
		-- kurang gelap, dan pergerakannya nyaris tidak terlihat.
		local lip = block(cover, "Lip", UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, 2), tint, 0.15, 0)
		lip.ZIndex = 11

		-- TOMBOLNYA ADALAH KARTUNYA.
		--
		-- Di layar sentuh tiap kartu mendapat satu TextButton tembus pandang
		-- seukuran penuh kartunya. Bukan baris tombol baru di tempat lain:
		-- kartunya sudah ada di layar, sudah menunjukkan nama kemampuannya dan
		-- sisa cooldown-nya, dan satu-satunya yang kurang adalah bisa ditekan.
		-- Menambah tombol kelima sampai kedelapan berarti dua tempat yang
		-- mengatakan hal yang sama dan satu layar yang kehabisan ruang.
		--
		-- ZIndex 30 menaruhnya di atas tirai cooldown (10) dan angka timer
		-- (20). Tekanan di kartu yang masih cooldown tetap sampai ke `send`,
		-- dan `send` sendiri yang menolaknya -- sama persis dengan klik mouse
		-- di PC, jadi tidak ada aturan kedua yang bisa menyimpang.
		--
		-- Di PC tombol ini TIDAK DIBUAT SAMA SEKALI. Kalau dibuat, dia akan
		-- menelan klik yang jatuh di atas kartu: `processed` jadi true, dan
		-- `InputController` sengaja mengabaikan input yang sudah dipakai UI.
		-- Pemain PC akan menemukan satu pita selebar 700 piksel di bawah layar
		-- yang menolak setiap serangan.
		if Device.isTouchOnly() then
			local tap = Instance.new("TextButton")
			tap.Name = "Tap"
			tap.Text = ""
			tap.BackgroundTransparency = 1
			tap.BorderSizePixel = 0
			tap.AutoButtonColor = false
			tap.Size = UDim2.fromScale(1, 1)
			tap.ZIndex = 30
			tap.Parent = frame

			if slotName == "ranged" then
				-- Lemparan: lamanya jari menempel ITULAH jauhnya lemparan,
				-- jadi di sini yang dibaca tekan dan lepasnya, bukan
				-- ketukannya. Jari yang tergelincir keluar dari kartu diurus
				-- `InputController` lewat `InputEnded` global.
				tap.MouseButton1Down:Connect(function()
					local handlers = touchHandlers
					if handlers ~= nil then
						handlers.pressRanged()
					end
				end)
				tap.MouseButton1Up:Connect(function()
					local handlers = touchHandlers
					if handlers ~= nil then
						handlers.releaseRanged()
					end
				end)
			else
				tap.Activated:Connect(function()
					local handlers = touchHandlers
					if handlers ~= nil then
						handlers.useSlot(slotName)
					end
				end)
			end
		end

		slots[slotName] = {
			frame = frame,
			stroke = stroke,
			title = title,
			key = key,
			cover = cover,
			timer = timer,
			readyAt = 0,
			cooldown = 0,
		}
	end
end

local function buildPills(parent: Instance)
	if not SHOW_PILLS then
		return
	end

	-- Lebar tiap pil TIDAK dihitung tangan. Panjang kata "Jongkok" dan
	-- "WASD" berbeda di tiap font dan tiap ukuran layar, dan lebar yang
	-- ditulis sebagai angka akan memotong salah satunya suatu hari. Dua
	-- UIListLayout mengurusnya: satu menata isi tiap pil, satu menata pilnya
	-- di tengah baris.
	local row = Instance.new("Frame")
	row.Name = "Pills"
	row.Position = UDim2.fromOffset(0, PILLS_TOP)
	row.Size = UDim2.new(1, 0, 0, PILLS_HEIGHT)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.Padding = UDim.new(0, 6)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = row

	for index, def in pillDefs() do
		local root = block(
			row,
			"Pill" .. def.key,
			UDim2.fromScale(0, 0),
			UDim2.fromOffset(0, PILLS_HEIGHT),
			PANEL_BG,
			0.25,
			99
		)
		root.AutomaticSize = Enum.AutomaticSize.X
		root.LayoutOrder = index

		local stroke = Instance.new("UIStroke")
		stroke.Color = EDGE
		stroke.Thickness = 1
		stroke.Transparency = 0.7
		stroke.Parent = root

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 10)
		pad.Parent = root

		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.Padding = UDim.new(0, 6)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = root

		local box = block(
			root,
			"KeyBox",
			UDim2.fromScale(0, 0),
			UDim2.fromOffset(0, 16),
			Color3.fromRGB(30, 41, 59),
			0.1,
			3
		)
		box.AutomaticSize = Enum.AutomaticSize.X
		box.LayoutOrder = 1

		local boxPad = Instance.new("UIPadding")
		boxPad.PaddingLeft = UDim.new(0, 5)
		boxPad.PaddingRight = UDim.new(0, 5)
		boxPad.Parent = box

		local key = label(
			box,
			"Key",
			UDim2.fromScale(0, 0),
			UDim2.fromScale(0, 1),
			def.key,
			Enum.Font.GothamBold,
			10,
			Color3.fromRGB(248, 250, 252)
		)
		key.AutomaticSize = Enum.AutomaticSize.X

		local text = label(
			root,
			"Text",
			UDim2.fromScale(0, 0),
			UDim2.fromScale(0, 1),
			def.text,
			Enum.Font.Gotham,
			11,
			DIM
		)
		text.AutomaticSize = Enum.AutomaticSize.X
		text.LayoutOrder = 2

		table.insert(pills, { root = root, box = box, key = key, text = text, codes = def.codes })
	end
end

local function build()
	if gui ~= nil then
		return
	end

	local screen = UiKit.screenGui("AbilityBar", 6)
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen

	local stack = Instance.new("Frame")
	stack.Name = "Stack"
	stack.AnchorPoint = Vector2.new(0.5, 1)
	stack.Position = UDim2.new(0.5, 0, 1, -BOTTOM_MARGIN)
	stack.Size = UDim2.fromOffset(STACK_WIDTH, STACK_HEIGHT)
	stack.BackgroundTransparency = 1
	stack.Parent = screen

	-- Satu `UIScale` untuk seluruh tumpukan, bukan angka yang dikecilkan satu
	-- per satu di tiap baris di atas. Dia mengecilkan bingkai ini beserta
	-- semua keturunannya sekaligus: ukuran, jarak, ukuran huruf, dan -- yang
	-- paling penting -- tombol tembus pandang di tiap kartu, yang tetap persis
	-- sebesar kartu yang terlihat. Angka yang dikecilkan sendiri-sendiri akan
	-- membuat salah satunya tertinggal suatu hari, dan yang tertinggal itu
	-- jadi tombol yang meleset dari gambarnya.
	--
	-- Titik jangkarnya di tengah bawah, jadi tumpukan yang mengecil tetap
	-- menempel di tepi bawah layar, tidak melayang ke tengah.
	local scale = Instance.new("UIScale")
	scale.Parent = stack
	Device.bindHudScale(function(value: number)
		scale.Scale = value
	end)

	buildBars(stack)
	buildCards(stack)
	buildPills(stack)
end

-- --------------------------------------------------------------------------
-- Gambar ulang
-- --------------------------------------------------------------------------

-- Nama tiap slot diperbarui saat bentuk senjata berganti.
local function relabel()
	local weaponId = currentWeaponId()
	if weaponId == shownWeaponId then
		return
	end
	shownWeaponId = weaponId

	for slotName, slot in slots do
		local ability = Abilities.get(weaponId, slotName)
		if ability == nil then
			slot.frame.Visible = false
			continue
		end
		slot.frame.Visible = true
		slot.title.Text = (ability :: Abilities.Ability).name
	end
end

local function humanoid(): Humanoid?
	local character = Players.LocalPlayer.Character
	if character == nil then
		return nil
	end
	local found = character:FindFirstChildOfClass("Humanoid")
	return found
end

local function tickBars()
	local fill = hpFill
	local track = hpTrack
	local value = hpValue
	local tag = hpTag
	if fill == nil or track == nil or value == nil or tag == nil then
		return
	end

	local human = humanoid()
	local health = if human ~= nil then human.Health else 0
	local maxHealth = if human ~= nil and human.MaxHealth > 0 then human.MaxHealth else 100
	local fraction = math.clamp(health / maxHealth, 0, 1)

	local tint = if fraction < 0.3 then RED elseif fraction < 0.55 then AMBER else EMERALD

	fill.Size = UDim2.new(fraction, -4, 1, -4)
	fill.BackgroundColor3 = tint
	value.Text = string.format("%d / %d", math.floor(health + 0.5), math.floor(maxHealth + 0.5))
	value.TextColor3 = tint
	tag.Visible = fraction < 0.3

	local stroke = track:FindFirstChildOfClass("UIStroke")
	if stroke ~= nil then
		stroke.Color = tint
	end

	local stamFill = staminaFill
	if stamFill ~= nil then
		local character = Players.LocalPlayer.Character
		local stamina = if character ~= nil then character:GetAttribute("Stamina") else nil
		local amount = if type(stamina) == "number" then stamina else MoveRules.MAX_STAMINA
		stamFill.Size = UDim2.fromScale(math.clamp(amount / MoveRules.MAX_STAMINA, 0, 1), 1)
	end
end

local function tickPills()
	for _, pill in pills do
		local down = false
		for _, code in pill.codes do
			if UserInputService:IsKeyDown(code) then
				down = true
				break
			end
		end
		pill.root.BackgroundColor3 = if down then EMERALD else PANEL_BG
		pill.root.BackgroundTransparency = if down then 0.72 else 0.25
		pill.text.TextColor3 = if down then Color3.fromRGB(255, 255, 255) else DIM
	end
end

local function tick()
	local now = os.clock()
	for _, slot in slots do
		local remaining = slot.readyAt - now
		if remaining <= 0 then
			if slot.cover.Size.Y.Scale ~= 0 then
				slot.cover.Size = UDim2.fromScale(1, 0)
				slot.timer.Text = ""
				slot.stroke.Transparency = 0.75
			end
			continue
		end
		local ratio = if slot.cooldown > 0 then remaining / slot.cooldown else 0
		slot.cover.Size = UDim2.fromScale(1, math.clamp(ratio, 0, 1))
		slot.timer.Text = string.format("%.1fd", remaining)
		slot.stroke.Transparency = 0.9
	end

	tickBars()
	tickPills()
end

function AbilityBarController.start()
	if started then
		return
	end
	started = true

	build()
	relabel()

	MatchStore.onFormState:Connect(relabel)

	Remotes.Events.AbilityState.OnClientEvent:Connect(function(raw: unknown)
		if type(raw) ~= "table" then
			return
		end
		local payload = raw :: { [string]: unknown }
		local slotName = payload.slot
		local cooldown = payload.cooldown
		if type(slotName) ~= "string" or type(cooldown) ~= "number" then
			return
		end
		local slot = slots[slotName]
		if slot == nil then
			return
		end
		slot.cooldown = cooldown
		slot.readyAt = os.clock() + cooldown
	end)

	RunService.RenderStepped:Connect(tick)
end

-- Dipanggil `InputController.start()`. Lihat `TouchHandlers` di atas untuk
-- alasan kenapa arahnya begini dan bukan sebaliknya.
function AbilityBarController.bindTouch(handlers: TouchHandlers)
	touchHandlers = handlers
end

-- Dibaca InputController: tombol yang masih cooldown tidak dikirim ke server
-- sama sekali. Bukan demi keamanan -- server tetap menolaknya -- melainkan
-- supaya klik yang tertolak tidak ikut menghabiskan jatah rate limit, dan
-- supaya tahan-klik yang gagal tidak membatalkan serangan ringan berikutnya.
function AbilityBarController.isReady(slotName: string): boolean
	local slot = slots[slotName]
	if slot == nil then
		return true
	end
	return os.clock() >= slot.readyAt
end

return AbilityBarController
