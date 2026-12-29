--!strict
-- FormController.luau — panel lima pilihan stat, dan pengumuman bentuk
-- senjata yang lahir darinya.
--
-- Menggantikan panel upgrade senjata yang lama. Yang hilang bersamanya: harga
-- cash, level 1 sampai 10, dan tiga kartu alur. Yang menggantikannya tiga
-- kartu tanpa harga yang muncul lima kali sepanjang match.
--
-- Panel inilah yang akhirnya membuat cash tidak punya tujuan, dan pada
-- 25 Desember 2026 cash serta Toko Match dicabut seluruhnya.
--
-- SEMUA ATURANNYA DI SERVER
--
-- Panel ini tidak menghitung apa pun. Stat mana yang masih boleh dipilih
-- datang sebagai daftar dari server (`available`), bukan disimpulkan dari
-- jumlah pilihan yang terlihat di sini. Client yang menyimpulkan sendiri
-- adalah client yang suatu hari akan menggambar kartu hidup untuk pilihan
-- yang pasti ditolak -- dan pemain menekannya berkali-kali tanpa tahu kenapa
-- tidak terjadi apa-apa.
--
-- PANEL INI TIDAK MENERIMA KLIK SAMA SEKALI
--
-- Pilihan dilakukan dengan tombol 1, 2, 3, dan cuma dengan itu. Kartunya
-- Frame, bukan TextButton, jadi dia tidak menelan klik yang lewat di atasnya.
--
-- Itu keputusan desain, bukan kekurangan. Versi sebelumnya melepas kursor ke
-- tengah layar supaya kartunya bisa diklik, dan selama panel terbuka pemain
-- kehilangan bidikan, badannya berhenti mengikuti kamera, lalu semuanya
-- dikunci lagi saat panel tertutup. Lima kali per match, tiap kali di tengah
-- wave dengan musuh yang tidak ikut berhenti. Sekarang mouse bergerak persis
-- seperti sebelum panel muncul: menembak tetap menembak, dan tangan kiri yang
-- memilih.
--
-- TAMPILANNYA
--
-- Mengikuti rancangan sci-fi yang dibuat Daffa: panel gelap dengan garis
-- neon di empat sudut, judul lebar, bar hitung mundur yang berubah merah di
-- detik terakhir, dan tiga kartu berwarna -- hijau toska untuk HP, biru untuk
-- kecepatan, merah untuk damage. Warna itu bukan hiasan: dia yang membuat
-- "yang kiri" bisa dikenali tanpa dibaca, dan dalam belasan detik membaca
-- adalah yang pertama ditinggalkan.
--
-- IKONNYA ASET GAMBAR
--
-- Tiga ikon neon -- hati berdetak, petir, pedang silang -- dibuat Daffa lalu
-- diunggah ke Roblox lewat Open Cloud, dan id-nya ditulis di `ICONS` di bawah.
--
-- Percobaan sebelumnya merakit ikon dari Frame yang diputar, dan itu dibuang:
-- hati dan petirnya cukup terbaca, tapi pedang silangnya tidak pernah berhenti
-- terlihat seperti huruf X. Bentuk bergaris tipis dengan pelindung tangan dan
-- bonggol bukan sesuatu yang bisa disusun dari kotak-kotak sebesar 56 piksel.
--
-- Gambarnya berlatar kotak, bukan tembus pandang, jadi `UICorner` memotongnya
-- jadi lingkaran. Yang tersisa keping bundar berwarna, dan itu justru lebih
-- rapi daripada tiga kotak abu-abu di dalam kartu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local FormRules = require(Shared.Modules.FormRules)
local Remotes = require(Shared.Remotes)
local Device = require(script.Parent.Parent.Common.Device)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local MatchStore = require(script.Parent.MatchStore)

local FormController = {}

local started = false

local PANEL_WIDTH = 640
local PANEL_HEIGHT = 362
local CARD_WIDTH = 180
local CARD_HEIGHT = 210
local CARD_GAP = 20
local CARDS_TOP = 124

local PANEL_BG = Color3.fromRGB(10, 16, 30)
local CARD_BG = Color3.fromRGB(13, 20, 36)
local EDGE = Color3.fromRGB(56, 189, 248)
local DIM = Color3.fromRGB(148, 163, 184)

-- Satu warna per stat, dipakai ulang oleh nomor, ikon, keterangan, dan titik.
local TINTS: { [string]: Color3 } = {
	hp = Color3.fromRGB(0, 245, 196),
	speed = Color3.fromRGB(0, 168, 255),
	damage = Color3.fromRGB(255, 77, 77),
}

local ICON_SIZE = 64

-- Id aset gambar tiap stat. Decal yang diunggah lewat Open Cloud; ketiganya
-- sudah lolos moderasi Roblox pada 26 Desember 2026.
local ICONS: { [string]: string } = {
	hp = "rbxassetid://102811649210528",
	speed = "rbxassetid://125036445714286",
	damage = "rbxassetid://134181548897235",
}

local LABELS: { [string]: string } = {
	hp = "HP",
	speed = "KECEPATAN",
	damage = "DAMAGE",
}

-- Detik tersisa saat bar dan angka berubah merah. Empat, bukan setengah
-- jalan: peringatan yang menyala terlalu awal berhenti dibaca sebagai
-- peringatan.
local URGENT_SECONDS = 4

type Card = {
	root: Frame,
	stroke: UIStroke,
	badge: TextLabel,
	icon: ImageLabel,
	name: TextLabel,
	desc: TextLabel,
	dots: TextLabel,
	stack: TextLabel,
}

local gui: ScreenGui? = nil
local panel: Frame? = nil
local titleLabel: TextLabel? = nil
local subLabel: TextLabel? = nil
local timerFill: Frame? = nil
local timerBadge: TextLabel? = nil
local footerLabel: TextLabel? = nil
local banner: TextLabel? = nil
local cards: { [string]: Card } = {}

-- Kapan hitungan mundur terakhir diterima, dan dari angka berapa. Sisa
-- detiknya dihitung client dari dua angka ini, bukan ditunggu dari server
-- tiap detik: satu pesan per detik per pemain untuk angka yang cuma turun
-- satu adalah lalu lintas yang tidak membeli apa pun.
local deadlineAt = 0
local deadlineFrom = 1
local bannerUntil = 0

-- Jumlah pilihan tiap stat pada gambar TERAKHIR. Dipakai cuma untuk tahu
-- kartu mana yang baru saja bertambah, supaya kilatannya jatuh di kartu yang
-- benar tanpa perlu pesan tambahan dari server.
local lastCounts: { [string]: number } = { hp = 0, speed = 0, damage = 0 }

local function describe(stat: string): string
	if stat == "hp" then
		return string.format("+%d HP maksimum", FormRules.HP_PER_PICK)
	elseif stat == "speed" then
		return string.format(
			"+%d%% kecepatan",
			math.floor((FormRules.SPEED_MULT_PER_PICK - 1) * 100 + 0.5)
		)
	end
	return string.format(
		"+%d%% damage",
		math.floor((FormRules.DAMAGE_MULT_PER_PICK - 1) * 100 + 0.5)
	)
end

-- Titik terisi untuk tiap pilihan yang sudah dipakai, titik kosong untuk sisa.
-- Lebih cepat dibaca daripada "2/3" saat pemain cuma punya beberapa detik --
-- angkanya tetap ditulis di bawahnya untuk yang ingin memastikan.
local function pipsFor(count: number): string
	local text = ""
	for index = 1, FormRules.MAX_PER_STAT do
		text ..= if index <= count then "●" else "○"
	end
	return text
end

local function countOf(picks: { [string]: number }, stat: string): number
	local value = picks[stat]
	return if type(value) == "number" then value else 0
end

-- --------------------------------------------------------------------------
-- Potongan gambar
-- --------------------------------------------------------------------------

local function textLabel(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	text: string,
	font: Enum.Font,
	textSize: number,
	color: Color3
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = textSize
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.Text = text
	label.Parent = parent
	return label
end

-- Garis neon di satu sudut: dua batang tipis, bukan satu gambar. Sudut yang
-- digambar begini ikut benar di resolusi mana pun dan tidak menunggu aset.
local function cornerAccent(parent: Instance, name: string, x: number, y: number)
	local horizontal = Instance.new("Frame")
	horizontal.Name = name .. "H"
	horizontal.AnchorPoint = Vector2.new(x, y)
	horizontal.Position = UDim2.fromScale(x, y)
	horizontal.Size = UDim2.fromOffset(20, 3)
	horizontal.BackgroundColor3 = EDGE
	horizontal.BorderSizePixel = 0
	horizontal.Parent = parent

	local vertical = Instance.new("Frame")
	vertical.Name = name .. "V"
	vertical.AnchorPoint = Vector2.new(x, y)
	vertical.Position = UDim2.fromScale(x, y)
	vertical.Size = UDim2.fromOffset(3, 20)
	vertical.BackgroundColor3 = EDGE
	vertical.BorderSizePixel = 0
	vertical.Parent = parent
end

-- Dideklarasikan di depan karena dua hal yang jauh berjauhan di file ini
-- memanggilnya: tombol sentuh yang dipasang di `buildCard` (di sini), dan
-- penangan tombol angka di `start()` (di bawah). Isinya ditulis di bawah,
-- bersama penjagaannya.
local choose: (stat: string) -> ()

local function buildCard(parent: Instance, stat: string, index: number): Card
	local tint = TINTS[stat] or EDGE

	local root = Instance.new("Frame")
	root.Name = stat
	root.Position = UDim2.fromOffset(
		(PANEL_WIDTH - (CARD_WIDTH * 3 + CARD_GAP * 2)) // 2 + (index - 1) * (CARD_WIDTH + CARD_GAP),
		CARDS_TOP
	)
	root.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
	root.BackgroundColor3 = CARD_BG
	root.BackgroundTransparency = 0.1
	root.BorderSizePixel = 0
	root.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.Color = tint
	stroke.Thickness = 1.5
	stroke.Transparency = 0.5
	stroke.Parent = root

	-- Nomor tombolnya, dan inilah satu-satunya cara memilih kartu ini.
	-- Ditaruh paling atas dan diberi kotak sendiri supaya terbaca sebagai
	-- tombol yang harus ditekan, bukan sebagai nomor urut kartu.
	local badgeBox = Instance.new("Frame")
	badgeBox.Name = "BadgeBox"
	badgeBox.AnchorPoint = Vector2.new(0.5, 0)
	badgeBox.Position = UDim2.new(0.5, 0, 0, 12)
	badgeBox.Size = UDim2.fromOffset(34, 22)
	badgeBox.BackgroundColor3 = tint
	badgeBox.BackgroundTransparency = 0.85
	badgeBox.BorderSizePixel = 0
	badgeBox.Parent = root

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0, 6)
	badgeCorner.Parent = badgeBox

	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Color = tint
	badgeStroke.Thickness = 1
	badgeStroke.Transparency = 0.45
	badgeStroke.Parent = badgeBox

	local badge = textLabel(
		badgeBox,
		"Badge",
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 1),
		if Device.isTouchOnly() then "TAP" else tostring(index),
		Enum.Font.GothamBold,
		14,
		tint
	)

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 38)
	icon.Size = UDim2.fromOffset(ICON_SIZE, ICON_SIZE)
	icon.BackgroundTransparency = 1
	icon.Image = ICONS[stat] or ""
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = root

	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(1, 0)
	iconCorner.Parent = icon

	local name = textLabel(
		root,
		"Name",
		UDim2.fromOffset(0, 104),
		UDim2.new(1, 0, 0, 24),
		LABELS[stat] or stat,
		Enum.Font.Michroma,
		15,
		UiKit.COLOR_TEXT
	)

	local desc = textLabel(
		root,
		"Desc",
		UDim2.fromOffset(0, 130),
		UDim2.new(1, 0, 0, 20),
		describe(stat),
		Enum.Font.GothamMedium,
		14,
		tint
	)

	local dots = textLabel(
		root,
		"Dots",
		UDim2.fromOffset(0, 160),
		UDim2.new(1, 0, 0, 20),
		pipsFor(0),
		Enum.Font.GothamBold,
		18,
		tint
	)

	local stack = textLabel(
		root,
		"Stack",
		UDim2.fromOffset(0, 182),
		UDim2.new(1, 0, 0, 16),
		string.format("0/%d stack", FormRules.MAX_PER_STAT),
		Enum.Font.Gotham,
		12,
		DIM
	)

	-- KARTU INI BISA DIKETUK, DI LAYAR SENTUH SAJA.
	--
	-- Komentar di kepala file ini menjelaskan kenapa panelnya TIDAK menerima
	-- klik: kursor harus tetap terkunci di tengah supaya pemain tidak
	-- kehilangan bidikan lima kali per match. Alasan itu masih berlaku penuh,
	-- dan cuma berlaku untuk perangkat yang PUNYA kursor.
	--
	-- Di ponsel tidak ada kursor untuk dikunci dan tidak ada angka 1, 2, 3
	-- untuk ditekan. Tanpa tombol ini pemain sentuh menatap panel yang
	-- menghitung mundur dan tidak punya satu pun cara untuk menjawabnya; yang
	-- terjadi tiap kali adalah HP yang diambilkan server saat waktunya habis.
	--
	-- `choose` sendiri yang menolak pilihan yang tidak sah, sama persis dengan
	-- jalur tombol angka. Tombol ini cuma cara lain menekan pintu yang sama.
	if Device.isTouchOnly() then
		local tap = Instance.new("TextButton")
		tap.Name = "Tap"
		tap.Text = ""
		tap.BackgroundTransparency = 1
		tap.BorderSizePixel = 0
		tap.AutoButtonColor = false
		tap.Size = UDim2.fromScale(1, 1)
		tap.ZIndex = 30
		tap.Parent = root

		tap.Activated:Connect(function()
			choose(stat)
		end)
	end

	return {
		root = root,
		stroke = stroke,
		badge = badge,
		icon = icon,
		name = name,
		desc = desc,
		dots = dots,
		stack = stack,
	}
end

local function build()
	if gui ~= nil then
		return
	end

	local screen = UiKit.screenGui("FormGui", 7)
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT)
	frame.BackgroundColor3 = PANEL_BG
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = screen
	panel = frame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = EDGE
	stroke.Thickness = 1
	stroke.Transparency = 0.55
	stroke.Parent = frame

	cornerAccent(frame, "TL", 0, 0)
	cornerAccent(frame, "TR", 1, 0)
	cornerAccent(frame, "BL", 0, 1)
	cornerAccent(frame, "BR", 1, 1)

	titleLabel = textLabel(
		frame,
		"Title",
		UDim2.fromOffset(0, 26),
		UDim2.new(1, 0, 0, 30),
		"PILIH PENINGKATAN",
		Enum.Font.Michroma,
		22,
		UiKit.COLOR_TEXT
	)

	subLabel = textLabel(
		frame,
		"Sub",
		UDim2.fromOffset(0, 62),
		UDim2.new(1, 0, 0, 20),
		"",
		Enum.Font.GothamMedium,
		14,
		DIM
	)

	-- Bar hitung mundur. Waktu yang tinggal sepertiga terbaca dari panjangnya
	-- sebelum angkanya sempat dibaca, dan itu yang dibutuhkan di detik-detik
	-- terakhir.
	local track = Instance.new("Frame")
	track.Name = "TimerTrack"
	track.Position = UDim2.fromOffset(110, 94)
	track.Size = UDim2.fromOffset(360, 10)
	track.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	track.BorderSizePixel = 0
	track.Parent = frame

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track

	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = EDGE
	trackStroke.Thickness = 1
	trackStroke.Transparency = 0.7
	trackStroke.Parent = track

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = TINTS.speed
	fill.BorderSizePixel = 0
	fill.Parent = track
	timerFill = fill

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	timerBadge = textLabel(
		frame,
		"TimerBadge",
		UDim2.fromOffset(478, 88),
		UDim2.fromOffset(60, 20),
		"",
		Enum.Font.Code,
		14,
		EDGE
	);
	(timerBadge :: TextLabel).TextXAlignment = Enum.TextXAlignment.Left

	for index, stat in FormRules.STATS do
		cards[stat] = buildCard(frame, stat, index)
	end

	footerLabel = textLabel(
		frame,
		"Footer",
		UDim2.fromOffset(24, CARDS_TOP + CARD_HEIGHT + 2),
		UDim2.new(1, -48, 0, 32),
		"",
		Enum.Font.Gotham,
		12,
		DIM
	);
	(footerLabel :: TextLabel).TextWrapped = true

	-- Pengumuman bentuk senjata. Panel terpisah dan bukan baris di dalam panel
	-- pilihan, karena dia muncul justru SESUDAH panel pilihan menghilang.
	local note = textLabel(
		screen,
		"Banner",
		UDim2.new(0.5, -220, 0.22, 0),
		UDim2.fromOffset(440, 40),
		"",
		Enum.Font.Michroma,
		18,
		UiKit.COLOR_GOOD
	)
	note.Visible = false
	banner = note
end

-- --------------------------------------------------------------------------
-- Gambar ulang
-- --------------------------------------------------------------------------

-- Kilatan satu kartu saat pilihannya masuk. Umpan balik untuk tombol yang
-- tidak bisa ditekan: tanpa ini satu-satunya tanda bahwa tombol 1 benar-benar
-- sampai adalah titik yang bertambah, dan titik kecil di kartu yang tidak
-- disentuh mouse mudah terlewat.
local function flash(card: Card, tint: Color3)
	card.stroke.Transparency = 0
	card.stroke.Thickness = 3
	TweenService:Create(card.stroke, TweenInfo.new(0.45), { Transparency = 0.5, Thickness = 1.5 })
		:Play()
	card.root.BackgroundColor3 = tint:Lerp(CARD_BG, 0.75)
	TweenService:Create(card.root, TweenInfo.new(0.45), { BackgroundColor3 = CARD_BG }):Play()
end

local function setCardEnabled(card: Card, stat: string, enabled: boolean)
	local tint = TINTS[stat] or EDGE
	local shown = if enabled then tint else DIM
	card.badge.TextColor3 = shown
	-- Ikon yang mati diredupkan, bukan dikelabukan: gambarnya sudah punya
	-- warnanya sendiri, dan menimpanya dengan abu-abu membuat garis neonnya
	-- hilang sama sekali.
	card.icon.ImageTransparency = if enabled then 0 else 0.7
	card.desc.TextColor3 = shown
	card.dots.TextColor3 = shown
	card.stroke.Color = shown
	card.name.TextColor3 = if enabled then UiKit.COLOR_TEXT else DIM
	card.root.BackgroundTransparency = if enabled then 0.1 else 0.45
end

local function render()
	local frame = panel
	local title = titleLabel
	local sub = subLabel
	local footer = footerLabel
	if frame == nil or title == nil or sub == nil or footer == nil then
		return
	end

	local state = MatchStore.getFormState()
	if state == nil then
		frame.Visible = false
		return
	end

	frame.Visible = state.pending

	local picks = state.picks :: { [string]: number }
	local available: { [string]: boolean } = {}
	for _, stat in state.available do
		available[stat] = true
	end

	for stat, card in cards do
		local count = countOf(picks, stat)
		card.dots.Text = pipsFor(count)
		card.stack.Text = string.format("%d/%d stack", count, FormRules.MAX_PER_STAT)
		setCardEnabled(card, stat, state.pending and available[stat] == true)

		if count > (lastCounts[stat] or 0) and state.pending then
			flash(card, TINTS[stat] or EDGE)
		end
		lastCounts[stat] = count
	end

	local index = state.pickIndex or (FormRules.total(picks :: any) + 1)
	title.Text = string.format("PILIH PENINGKATAN %d/%d", index, state.picksTotal)

	local heading = state.headingTo
	if heading ~= nil then
		footer.Text = string.format(
			"Tiga pilihan yang sama sudah lengkap — di wave %d senjatamu jadi %s.",
			FormRules.FORM_WAVE,
			Abilities.nameOf(heading)
		)
	else
		footer.Text = string.format(
			"Stat yang lebih dulu sampai tiga menentukan senjatamu di wave %d: damage jadi %s, kecepatan jadi %s, HP jadi %s.",
			FormRules.FORM_WAVE,
			Abilities.nameOf(FormRules.FORM_OF.damage),
			Abilities.nameOf(FormRules.FORM_OF.speed),
			Abilities.nameOf(FormRules.FORM_OF.hp)
		)
	end
end

local function tick()
	local frame = panel
	local sub = subLabel
	local fill = timerFill
	local badgeLabel = timerBadge

	if frame ~= nil and frame.Visible and sub ~= nil and fill ~= nil and badgeLabel ~= nil then
		local remaining = math.max(0, deadlineAt - os.clock())
		local urgent = remaining <= URGENT_SECONDS

		sub.Text =
			string.format("%.0f detik — kalau tidak memilih, HP yang diambilkan", remaining)
		badgeLabel.Text = string.format("[%.0fs]", remaining)
		badgeLabel.TextColor3 = if urgent then TINTS.damage else EDGE

		local fraction = if deadlineFrom > 0 then math.clamp(remaining / deadlineFrom, 0, 1) else 0
		fill.Size = UDim2.fromScale(fraction, 1)
		fill.BackgroundColor3 = if urgent then TINTS.damage else TINTS.speed
	end

	local note = banner
	if note ~= nil and note.Visible and os.clock() >= bannerUntil then
		note.Visible = false
	end
end

-- --------------------------------------------------------------------------
-- Pilihan
-- --------------------------------------------------------------------------

-- Tombol angka untuk tiap pilihan, dalam urutan `FormRules.STATS`.
local NUMBER_KEYS: { Enum.KeyCode } = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three }

-- Penjagaannya ada di sini dan bukan di pemanggilnya: panel harus sedang
-- terbuka, dan stat itu harus masih boleh dipilih menurut server. Penolakan
-- yang tidak pernah terlihat pemain bukan penjagaan, cuma lalu lintas.
function choose(stat: string)
	local state = MatchStore.getFormState()
	if state == nil or not state.pending then
		return
	end
	for _, allowed in state.available do
		if allowed == stat then
			Remotes.Events.ChooseStat:FireServer(stat)
			return
		end
	end
end

function FormController.start()
	if started then
		return
	end
	started = true

	build()
	render()

	local lastFormId: string? = nil

	MatchStore.onFormState:Connect(function(state)
		if state.pending then
			deadlineAt = os.clock() + state.seconds
			deadlineFrom = math.max(state.seconds, 1)
		end

		-- Bentuk baru diumumkan sekali, bukan tiap kali keadaan dikirim ulang.
		local formId = state.formId
		if formId ~= nil and formId ~= lastFormId then
			lastFormId = formId
			local note = banner
			if note ~= nil then
				note.Text = string.format("Senjatamu sekarang: %s", Abilities.nameOf(formId))
				note.Visible = true
				bannerUntil = os.clock() + 6
			end
		end

		render()
	end)

	RunService.RenderStepped:Connect(tick)

	-- `processed` true berarti input sudah dipakai UI, misalnya pemain sedang
	-- mengetik di kotak chat. Angka 1 di dalam kalimat chat tidak boleh ikut
	-- memilih peningkatan permanen.
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		for index, key in NUMBER_KEYS do
			if input.KeyCode == key then
				local stat = FormRules.STATS[index]
				if stat ~= nil then
					choose(stat)
				end
				return
			end
		end
	end)
end

return FormController
