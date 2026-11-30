--!strict
-- RoomController.luau — tiga layar: Join Room, Create Room, dan layar Room.
--
-- Kode room yang diketik tangan sudah TIDAK ADA sejak 2026-11-30. Teman
-- menemukan room lewat daftar, dan host yang ingin memilih siapa yang masuk
-- memasang password alih-alih merahasiakan kode. Bedanya bukan cuma cara
-- masuk: kode mengharuskan kedua orang bicara di luar game lebih dulu,
-- sementara daftar membuat orang asing bisa ikut -- dan itu yang dibutuhkan
-- game yang pemainnya belum banyak. Kodenya sendiri masih ada DI DALAM server
-- sebagai kunci MemoryStore; yang hilang cuma tampilannya ke pemain.
--
-- Yang menentukan layar mana yang tampil BUKAN tombol yang baru ditekan,
-- melainkan `RoomState` terakhir dari server. Itu disengaja: pemain bisa
-- terlempar keluar dari room oleh hal yang tidak dia lakukan -- room
-- kadaluarsa, host menutupnya, atau room berangkat -- dan layar yang digerakkan
-- tombol akan tetap menampilkan room yang sudah tidak ada. Jadi begitu
-- `RoomState` datang, `MenuController.lock` memaksa layar Room; begitu dia nil,
-- kuncinya dilepas dan pemain kembali ke Home.
--
-- Controller ini tidak menyimpan satu pun keputusan. Dia mengirim niat
-- (`CreateRoom`, `JoinRoom`, `SetRoomReady`, `StartRoom`, `LeaveRoom`) dan
-- menggambar apa pun yang dikirim balik server. Semua syarat -- room penuh,
-- belum semua siap, bukan host -- diputuskan server dan ditegakkan
-- `RoomRules`; yang di sini cuma mematikan tombolnya lebih awal supaya pemain
-- tidak menekan sesuatu yang pasti ditolak.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Difficulties = require(Shared.Modules.Difficulties)
local Remotes = require(Shared.Remotes)
local RoomRules = require(Shared.Modules.RoomRules)
local Weapons = require(Shared.Modules.Weapons)

local Common = script.Parent.Parent.Common
local Icons = require(Common.Icons)
local MenuKit = require(Common.MenuKit)
local ProfileStore = require(Common.ProfileStore)
local WeaponViewport = require(Common.WeaponViewport)

local MenuController = require(script.Parent.MenuController)

local RoomController = {}

local localPlayer = Players.LocalPlayer

-- Ukuran mengikuti mockup 1440x720 yang diskalakan ke panggung 1280x720:
-- dua panel bersebelahan, yang kanan tetap 320 dan yang kiri mengisi sisanya.
local CONTENT_WIDTH = 1180
local CONTENT_TOP = 70
local CONTENT_HEIGHT = 600
local SIDE_WIDTH = 320
local PANEL_GAP = 18
local MAIN_WIDTH = CONTENT_WIDTH - SIDE_WIDTH - PANEL_GAP

local ROOM_CARD_WIDTH = (MAIN_WIDTH - 48 - 12) // 2
local ROOM_CARD_HEIGHT = 104

-- Baris daftar dibuat sebanyak ini SEKALI, lalu dipakai ulang. Membuat dan
-- menghapus Instance tiap kali daftar disegarkan membuat seluruh daftar
-- berkedip tiap lima detik.
local LIST_ROWS = 20

-- Daftar disegarkan sendiri selama pemain berdiri di layar Join. 5 detik:
-- cukup cepat supaya room yang baru dibuat teman muncul tanpa diminta, dan
-- cukup lambat supaya tidak menabrak rate limit `ListRooms` yang 1 per detik.
local LIST_REFRESH_SECONDS = 5

local MAX_PLAYERS = RoomRules.MAX_PLAYERS

-- Aksi yang balasannya milik layar ini. `ActionResult` dipakai bersama panel
-- loadout, jadi tanpa daftar ini penolakan "Senjata itu belum kamu miliki"
-- akan muncul sebagai kegagalan membuat room.
local OWN_ACTIONS: { [string]: true } = {
	CreateRoom = true,
	JoinRoom = true,
	LeaveRoom = true,
	SetRoomReady = true,
	StartRoom = true,
}

type ListRow = {
	root: Frame,
	avatar: MenuKit.Avatar,
	name: TextLabel,
	detail: TextLabel,
	difficulty: TextLabel,
	lock: TextLabel,
	slots: MenuKit.Slots,
	count: TextLabel,
	join: MenuKit.Button,
}

type PlayerSlot = {
	root: Frame,
	crown: Frame,
	avatar: MenuKit.Avatar,
	name: TextLabel,
	detail: TextLabel,
	emptyText: TextLabel,
}

type ModeCard = {
	root: TextButton,
	stroke: UIStroke,
	badge: TextLabel,
}

local started = false

-- Layar Join
local filterChips: { [string]: MenuKit.Chip } = {}
local FILTER_ORDER = { "all", "normal", "hard", "open", "lock" }
local FILTER_LABELS: { [string]: string } = {
	all = "Semua",
	normal = "Normal",
	hard = "Hard",
	open = "Terbuka",
	lock = "Password",
}
local searchBox: TextBox? = nil
local listScroller: ScrollingFrame? = nil
local listRows: { ListRow } = {}
local emptyState: Frame? = nil
local joinWeaponLabel: TextLabel? = nil

-- Layar Create
local modeCards: { [string]: ModeCard } = {}
local accessButtons: { [string]: TextButton } = {}
local passwordWrap: Frame? = nil
local passwordBox: TextBox? = nil
local passwordError: TextLabel? = nil
local summaryMode: TextLabel? = nil
local summaryAccess: TextLabel? = nil
local createWeaponName: TextLabel? = nil
local createWeaponStat: TextLabel? = nil
local createWeaponView: WeaponViewport.Handle? = nil
local createButton: MenuKit.Button? = nil

-- Layar Room
local roomTitle: TextLabel? = nil
local roomBadge: TextLabel? = nil
local roomLockBadge: TextLabel? = nil
local countNumber: TextLabel? = nil
local countText: TextLabel? = nil
local playerSlots: { PlayerSlot } = {}
local readyButton: MenuKit.Button? = nil
local startButton: MenuKit.Button? = nil
local leaveButton: MenuKit.Button? = nil

-- Modal password
local passwordModal: MenuKit.Modal? = nil
local joinPromptText: TextLabel? = nil
local joinPasswordBox: TextBox? = nil
local joinPasswordError: TextLabel? = nil

-- Daftar room terakhir dari server, hasil saringannya, dan room terkunci yang
-- sedang ditunggu passwordnya.
--
-- `rooms` dan `visible` dipisah, dan itu bukan kemewahan: tombol Gabung pada
-- baris ke-n membaca `visible[n]`, sementara filter dan kotak cari bekerja
-- dari `rooms`. Kalau keduanya satu tabel, mengubah filter akan membuang room
-- yang tidak lolos saringan untuk selamanya, dan menekan "Semua" setelahnya
-- menampilkan daftar yang makin pendek sampai pemain menekan Segarkan.
local rooms: { RoomRules.RoomSummary } = {}
local visible: { RoomRules.RoomSummary } = {}
local pendingLocked: string? = nil

-- Snapshot room terakhir dari server, atau nil kalau pemain tidak di room mana
-- pun. SATU-SATUNYA sumber kebenaran untuk layar mana yang tampil.
local room: any = nil
local chosenDifficulty: string = "normal"
local chosenAccess: "open" | "lock" = "open"
local activeFilter: string = "all"

local function isHost(): boolean
	return room ~= nil and room.hostUserId == localPlayer.UserId
end

local function myMember(): any
	if room == nil then
		return nil
	end
	for _, member in room.members do
		if member.userId == localPlayer.UserId then
			return member
		end
	end
	return nil
end

local function difficultyName(id: string): string
	local def = Difficulties[id]
	return if def ~= nil then def.name else id
end

local function weaponName(weaponId: string): string
	local def = Weapons[weaponId]
	return if def ~= nil then def.name else weaponId
end

local function weaponLine(weaponId: string): string
	local def = Weapons[weaponId]
	if def == nil then
		return "senjata tak dikenal"
	end
	return string.format(
		"damage %d · %s",
		def.baseDamage,
		if def.kind == "melee" then "jarak dekat" else "jarak jauh"
	)
end

local function equippedWeapon(): string
	local data = ProfileStore.get()
	return if data ~= nil then data.equippedWeapon else "weapon_starter"
end

-- --------------------------------------------------------------------------
-- Bagian yang dipakai beberapa layar
-- --------------------------------------------------------------------------

-- Baris jejak di kiri atas tiap layar: tombol kembali + "Menu > <layar>".
local function buildCrumb(parent: Instance, title: string)
	local row = Instance.new("Frame")
	row.Name = "Crumb"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 36)
	row.Parent = parent

	local back = Instance.new("TextButton")
	back.Name = "Back"
	back.Text = ""
	back.AutoButtonColor = false
	back.BackgroundColor3 = MenuKit.CARD
	back.BorderSizePixel = 0
	back.Size = UDim2.fromOffset(36, 36)
	back.Parent = row
	MenuKit.corner(back, 10)
	local backIcon = Icons.slot(back, "back", 18)
	backIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	backIcon.Position = UDim2.fromScale(0.5, 0.5)
	back.Activated:Connect(function()
		MenuController.go("home")
	end)
	back.MouseEnter:Connect(function()
		back.BackgroundColor3 = MenuKit.CARD_2
	end)
	back.MouseLeave:Connect(function()
		back.BackgroundColor3 = MenuKit.CARD
	end)

	local text = MenuKit.body(row, "Text", "Menu  >  " .. title)
	text.Position = UDim2.fromOffset(48, 0)
	text.Size = UDim2.new(1, -48, 1, 0)
	text.TextColor3 = MenuKit.MUTED
	text.TextSize = 14
end

type InfoBox = { root: Frame, body: TextLabel }

local function buildInfoBox(parent: Instance, title: string, body: string, height: number): InfoBox
	local box = Instance.new("Frame")
	box.Name = "Info_" .. title
	box.BackgroundColor3 = MenuKit.PANEL_2
	box.BorderSizePixel = 0
	box.Size = UDim2.new(1, 0, 0, height)
	box.Parent = parent
	MenuKit.corner(box, MenuKit.R_MD)
	MenuKit.padding(box, 14)

	local heading = MenuKit.body(box, "Title", title)
	heading.Font = Enum.Font.GothamBold
	heading.TextSize = 14
	heading.Size = UDim2.new(1, 0, 0, 18)

	local text = MenuKit.sub(box, "Body", body)
	text.Position = UDim2.fromOffset(0, 24)
	text.Size = UDim2.new(1, 0, 1, -24)
	text.TextSize = 13

	return { root = box, body = text }
end

-- --------------------------------------------------------------------------
-- Layar Join
-- --------------------------------------------------------------------------

local function askPassword(summary: RoomRules.RoomSummary)
	local modal = passwordModal
	local prompt = joinPromptText
	local box = joinPasswordBox
	local err = joinPasswordError
	if modal == nil or prompt == nil or box == nil or err == nil then
		return
	end
	pendingLocked = summary.code
	prompt.Text = string.format("Room milik %s minta password dari host.", summary.hostName)
	box.Text = ""
	err.Text = ""
	modal.overlay.Visible = true
	box:CaptureFocus()
end

local function buildListRow(parent: Instance, index: number): ListRow
	local card = MenuKit.card(parent, "Row" .. index)
	card.LayoutOrder = index
	card.Visible = false
	MenuKit.padding(card, 16)

	local avatar = MenuKit.avatar(card, "Avatar", 36)

	local name = MenuKit.body(card, "Name", "")
	name.Position = UDim2.fromOffset(46, 0)
	name.Size = UDim2.new(1, -170, 0, 18)
	name.Font = Enum.Font.GothamBold
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local detail = MenuKit.label(card, "Detail", "")
	detail.Position = UDim2.fromOffset(46, 18)
	detail.Size = UDim2.new(1, -170, 0, 16)
	detail.TextSize = 12

	local difficulty = MenuKit.badge(card, "Difficulty", "NORMAL", "normal")
	difficulty.AnchorPoint = Vector2.new(1, 0)
	difficulty.Position = UDim2.fromScale(1, 0)

	local lock = MenuKit.badge(card, "Lock", "PASSWORD", "lock")
	lock.AnchorPoint = Vector2.new(1, 0)
	lock.Position = UDim2.new(1, 0, 0, 26)
	lock.Visible = false

	local slots = MenuKit.slots(card, "Slots", MAX_PLAYERS)
	slots.root.AnchorPoint = Vector2.new(0, 1)
	slots.root.Position = UDim2.new(0, 0, 1, -14)

	local count = MenuKit.label(card, "Count", "")
	count.AnchorPoint = Vector2.new(0, 1)
	count.Position = UDim2.new(0, MAX_PLAYERS * 32 + 6, 1, -8)
	count.Size = UDim2.fromOffset(50, 16)
	count.TextSize = 12

	local join = MenuKit.button(card, "Join", "Gabung", "primary")
	join.root.AnchorPoint = Vector2.new(1, 1)
	join.root.Position = UDim2.fromScale(1, 1)
	join.root.Size = UDim2.fromOffset(112, 36)
	join.root.TextSize = 14

	-- Baris dipakai ulang, jadi tombolnya TIDAK boleh menyimpan room yang
	-- dipegangnya saat dibuat. Yang dibaca saat diklik adalah `visible[index]`
	-- pada saat itu -- isi slot nomor ini sekarang, bukan room yang kebetulan
	-- ada di sini lima detik lalu. Tanpa ini, daftar yang tersegarkan tepat
	-- sebelum klik akan memasukkan pemain ke room yang salah.
	join.root.Activated:Connect(function()
		if not join.enabled then
			return
		end
		local summary = visible[index]
		if summary == nil then
			return
		end
		if summary.locked then
			askPassword(summary)
			return
		end
		Remotes.Events.JoinRoom:FireServer(summary.code, nil)
	end)

	return {
		root = card,
		avatar = avatar,
		name = name,
		detail = detail,
		difficulty = difficulty,
		lock = lock,
		slots = slots,
		count = count,
		join = join,
	}
end

local function renderJoin()
	local scroller = listScroller
	local empty = emptyState
	local weaponText = joinWeaponLabel
	if scroller == nil or empty == nil or weaponText == nil then
		return
	end

	local equipped = equippedWeapon()
	weaponText.Text =
		string.format("%s\nIkut ke arena dan terkunci setelah berangkat.", weaponName(equipped))

	local query = string.lower(if searchBox ~= nil then searchBox.Text else "")
	query = string.match(query, "^%s*(.-)%s*$") or ""

	-- Disaring ke tabel terpisah, bukan dengan melompati baris saat
	-- menggambar: indeks baris harus sama artinya dengan indeks tabel yang
	-- dibaca tombol Gabung, dan saringan yang diterapkan saat menggambar akan
	-- membuat baris ketiga di layar mengirim room keempat dari daftar.
	table.clear(visible)
	for _, summary in rooms do
		-- Satu `keep` yang dihitung dari satu nilai, bukan rantai
		-- `activeFilter == x and summary.y ~= z`. Rantai itu membuat
		-- penyempitan tipe Luau menyimpulkan `difficultyId` sudah pasti
		-- "normal" di cabang kedua, dan membandingkannya dengan "hard" jadi
		-- TypeError -- padahal logikanya benar.
		local keep = true
		if activeFilter == "normal" then
			keep = summary.difficultyId == "normal"
		elseif activeFilter == "hard" then
			keep = summary.difficultyId == "hard"
		elseif activeFilter == "open" then
			keep = not summary.locked
		elseif activeFilter == "lock" then
			keep = summary.locked
		end
		if not keep then
			continue
		end
		if query ~= "" and string.find(string.lower(summary.hostName), query, 1, true) == nil then
			continue
		end
		table.insert(visible, summary)
	end

	local loaded = ProfileStore.get() ~= nil
	local count = math.min(#visible, LIST_ROWS)
	empty.Visible = count == 0

	for index, row in listRows do
		local summary = visible[index]
		if summary == nil or index > count then
			row.root.Visible = false
			continue
		end
		row.root.Visible = true

		MenuKit.setAvatar(row.avatar, summary.hostName, nil)
		row.name.Text = summary.hostName
		row.detail.Text = string.format("Room %s", difficultyName(summary.difficultyId))

		local hard = summary.difficultyId == "hard"
		MenuKit.setBadge(
			row.difficulty,
			string.upper(difficultyName(summary.difficultyId)),
			if hard then "hard" else "normal"
		)
		row.lock.Visible = summary.locked

		MenuKit.setSlots(row.slots, summary.memberCount)
		row.count.Text = string.format("%d/%d", summary.memberCount, summary.maxPlayers)

		local full = summary.memberCount >= summary.maxPlayers
		if full then
			MenuKit.setText(row.join, "Penuh")
			MenuKit.setEnabled(row.join, false)
		elseif not ProfileStore.hasDifficulty(summary.difficultyId) then
			-- Room Hard tetap TERLIHAT walaupun belum terbuka, dengan tombol
			-- mati. Menyembunyikannya membuat pemain mengira tidak ada yang
			-- bermain Hard; menampilkannya memberi tahu bahwa mode itu ada dan
			-- bisa dibuka.
			MenuKit.setText(row.join, "Terkunci")
			MenuKit.setEnabled(row.join, false)
		else
			MenuKit.setText(row.join, if summary.locked then "Password" else "Gabung")
			MenuKit.setEnabled(row.join, loaded)
		end
	end

	local perColumn = math.ceil(count / 2)
	scroller.CanvasSize = UDim2.fromOffset(0, perColumn * (ROOM_CARD_HEIGHT + 12))
end

local function buildJoin(stage: Frame)
	local screen = Instance.new("Frame")
	screen.Name = "Join"
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromScale(1, 1)
	screen.Parent = stage

	local main = MenuKit.panel(screen, "Main")
	main.AnchorPoint = Vector2.new(0.5, 0)
	main.Position = UDim2.new(0.5, -(SIDE_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	main.Size = UDim2.fromOffset(MAIN_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(main, 24)

	buildCrumb(main, "Join Room")

	local refresh = MenuKit.button(main, "Refresh", "Segarkan", "ghost")
	refresh.root.AnchorPoint = Vector2.new(1, 0)
	refresh.root.Position = UDim2.fromScale(1, 0)
	refresh.root.Size = UDim2.fromOffset(130, 36)
	refresh.root.TextSize = 14
	refresh.root.Activated:Connect(function()
		Remotes.Events.ListRooms:FireServer()
		MenuController.toast("Daftar room diperbarui", false)
	end)

	local heading = MenuKit.heading(main, "Heading", "Room yang menunggu")
	heading.Position = UDim2.fromOffset(0, 52)
	heading.Size = UDim2.new(1, 0, 0, 30)

	local sub = MenuKit.sub(
		main,
		"Sub",
		"Pilih room lalu tekan Gabung. Room berpassword butuh password dari host."
	)
	sub.Position = UDim2.fromOffset(0, 84)
	sub.Size = UDim2.new(1, 0, 0, 20)

	local filterRow = Instance.new("Frame")
	filterRow.Name = "Filters"
	filterRow.BackgroundTransparency = 1
	filterRow.Position = UDim2.fromOffset(0, 116)
	filterRow.Size = UDim2.new(1, -280, 0, 34)
	filterRow.Parent = main
	MenuKit.list(filterRow, Enum.FillDirection.Horizontal, 8)

	for index, key in FILTER_ORDER do
		local chip = MenuKit.chip(filterRow, "Filter_" .. key, FILTER_LABELS[key])
		chip.root.LayoutOrder = index
		chip.root.Size = UDim2.fromOffset(if key == "all" then 76 else 92, 34)
		chip.root.Activated:Connect(function()
			activeFilter = key
			for otherKey, other in filterChips do
				MenuKit.setChip(other, otherKey == key)
			end
			-- Digambar ulang dari `RoomList` terakhir, bukan dengan meminta
			-- ulang ke server: saringan adalah urusan layar, dan meminta ulang
			-- tiap kali chip ditekan cuma membakar jatah rate limit untuk
			-- menyaring data yang sudah ada di tangan.
			renderJoin()
		end)
		filterChips[key] = chip
	end
	MenuKit.setChip(filterChips.all, true)

	local search = MenuKit.field(main, "Search", "Cari nama host")
	search.AnchorPoint = Vector2.new(1, 0)
	search.Position = UDim2.new(1, 0, 0, 116)
	search.Size = UDim2.fromOffset(260, 34)
	search.TextSize = 14
	search:GetPropertyChangedSignal("Text"):Connect(renderJoin)
	searchBox = search

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "List"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Position = UDim2.fromOffset(0, 164)
	scroller.Size = UDim2.new(1, 0, 1, -164)
	scroller.CanvasSize = UDim2.fromOffset(0, 0)
	scroller.ScrollBarThickness = 6
	scroller.ScrollBarImageColor3 = MenuKit.CARD_2
	scroller.Parent = main
	listScroller = scroller

	MenuKit.grid(scroller, Vector2.new(ROOM_CARD_WIDTH, ROOM_CARD_HEIGHT), Vector2.new(12, 12))

	for index = 1, LIST_ROWS do
		table.insert(listRows, buildListRow(scroller, index))
	end

	-- Keadaan kosong digambar sekali lalu disembunyikan, bukan dibuat saat
	-- dibutuhkan: daftar kosong adalah keadaan yang paling sering dilihat
	-- pemain di game yang belum banyak pemainnya, dan dia harus muncul
	-- seketika. Dia juga HARUS di luar UIGridLayout -- sel grid akan
	-- memaksanya selebar satu kartu room.
	local emptyHolder = Instance.new("Frame")
	emptyHolder.Name = "EmptyHolder"
	emptyHolder.BackgroundTransparency = 1
	emptyHolder.Position = UDim2.fromOffset(0, 164)
	emptyHolder.Size = UDim2.new(1, 0, 1, -164)
	emptyHolder.Visible = false
	emptyHolder.Parent = main
	emptyState = emptyHolder

	local emptyIcon = Icons.slot(emptyHolder, "empty_rooms", 96)
	emptyIcon.AnchorPoint = Vector2.new(0.5, 0)
	emptyIcon.Position = UDim2.new(0.5, 0, 0, 40)

	local emptyTitle = MenuKit.body(emptyHolder, "Title", "Belum ada room yang menunggu")
	emptyTitle.AnchorPoint = Vector2.new(0.5, 0)
	emptyTitle.Position = UDim2.new(0.5, 0, 0, 148)
	emptyTitle.Size = UDim2.new(1, 0, 0, 22)
	emptyTitle.Font = Enum.Font.GothamBold
	emptyTitle.TextSize = 16
	emptyTitle.TextXAlignment = Enum.TextXAlignment.Center

	local emptySub =
		MenuKit.sub(emptyHolder, "Sub", "Coba segarkan, ubah filter, atau buat room sendiri.")
	emptySub.AnchorPoint = Vector2.new(0.5, 0)
	emptySub.Position = UDim2.new(0.5, 0, 0, 174)
	emptySub.Size = UDim2.new(1, 0, 0, 20)
	emptySub.TextXAlignment = Enum.TextXAlignment.Center

	local emptyCreate = MenuKit.button(emptyHolder, "Create", "Buat room", "primary")
	emptyCreate.root.AnchorPoint = Vector2.new(0.5, 0)
	emptyCreate.root.Position = UDim2.new(0.5, 0, 0, 206)
	emptyCreate.root.Activated:Connect(function()
		MenuController.go("create")
	end)

	-- Panel kanan ------------------------------------------------------------
	local side = MenuKit.panel(screen, "Side")
	side.AnchorPoint = Vector2.new(0.5, 0)
	side.Position = UDim2.new(0.5, (MAIN_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	side.Size = UDim2.fromOffset(SIDE_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(side, 24)

	buildInfoBox(
		side,
		"Aturan room",
		string.format(
			"Match mulai %d detik setelah tiba di arena. Maksimal %d pemain per room.",
			RoomRules.WARMUP_SECONDS,
			MAX_PLAYERS
		),
		96
	)

	local weaponBox = buildInfoBox(side, "Senjata kamu", "", 100)
	weaponBox.root.Position = UDim2.fromOffset(0, 110)
	joinWeaponLabel = weaponBox.body

	local sideCreate = MenuKit.button(side, "CreateOwn", "Buat room sendiri", "outline")
	sideCreate.root.AnchorPoint = Vector2.new(0.5, 1)
	sideCreate.root.Position = UDim2.fromScale(0.5, 1)
	sideCreate.root.Size = UDim2.new(1, 0, 0, 44)
	sideCreate.root.Activated:Connect(function()
		MenuController.go("create")
	end)

	MenuController.registerScreen("join", screen, function()
		Remotes.Events.ListRooms:FireServer()
		renderJoin()
	end)
end

-- --------------------------------------------------------------------------
-- Layar Create
-- --------------------------------------------------------------------------

local function renderCreate()
	local modeText = summaryMode
	local accessText = summaryAccess
	local weaponTitle = createWeaponName
	local weaponStat = createWeaponStat
	local create = createButton
	local wrap = passwordWrap
	if
		modeText == nil
		or accessText == nil
		or weaponTitle == nil
		or weaponStat == nil
		or create == nil
		or wrap == nil
	then
		return
	end

	-- Kesulitan yang dipilih bisa jadi terkunci kalau datanya baru selesai
	-- dimuat setelah pemain menekan kartunya. Dikembalikan ke normal tanpa
	-- pesan: dia tidak pernah bisa memilihnya dengan sengaja.
	if not ProfileStore.hasDifficulty(chosenDifficulty) then
		chosenDifficulty = "normal"
	end

	for id, card in modeCards do
		local unlocked = ProfileStore.hasDifficulty(id)
		local selected = id == chosenDifficulty
		card.stroke.Color = if selected then MenuKit.BLUE else Color3.fromRGB(255, 255, 255)
		card.stroke.Transparency = if selected then 0 else 0.94
		card.root.BackgroundTransparency = if unlocked then 0 else 0.5
		if unlocked then
			local kind: MenuKit.BadgeKind = if id == "hard" then "hard" else "normal"
			MenuKit.setBadge(card.badge, string.upper(difficultyName(id)), kind)
		else
			MenuKit.setBadge(card.badge, "TERKUNCI", "lock")
		end
	end

	for key, button in accessButtons do
		local on = key == chosenAccess
		button.BackgroundTransparency = if on then 0 else 1
		button.TextColor3 = if on then MenuKit.TEXT else MenuKit.MUTED
	end

	wrap.Visible = chosenAccess == "lock"

	modeText.Text = difficultyName(chosenDifficulty)
	accessText.Text = if chosenAccess == "open" then "Terbuka" else "Pakai password"

	local weaponId = equippedWeapon()
	weaponTitle.Text = weaponName(weaponId)
	weaponStat.Text = weaponLine(weaponId)

	local view = createWeaponView
	if view ~= nil then
		WeaponViewport.setWeapon(view, weaponId)
	end

	MenuKit.setEnabled(create, ProfileStore.get() ~= nil)
end

local function buildModeCard(parent: Instance, id: string, index: number, blurb: string)
	local button = Instance.new("TextButton")
	button.Name = "Mode_" .. id
	button.LayoutOrder = index
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundColor3 = MenuKit.CARD
	button.BorderSizePixel = 0
	button.Parent = parent
	MenuKit.corner(button, MenuKit.R_LG)
	local stroke = MenuKit.stroke(button, 0.94)
	stroke.Thickness = 2
	MenuKit.padding(button, 20)

	local glow = MenuKit.glow(button, "Glow", if id == "hard" then MenuKit.PINK else MenuKit.CYAN)
	glow.AnchorPoint = Vector2.new(1, 0)
	glow.Position = UDim2.new(1, 24, 0, -24)
	glow.Size = UDim2.fromOffset(170, 190)

	local badge = MenuKit.badge(button, "Tag", string.upper(id), "normal")
	badge.ZIndex = 2

	local art = Icons.slot(button, "mode_" .. id, 72)
	art.AnchorPoint = Vector2.new(1, 0)
	art.Position = UDim2.fromScale(1, 0)
	art.ZIndex = 2

	local title = MenuKit.body(button, "Title", difficultyName(id))
	title.AnchorPoint = Vector2.new(0, 1)
	title.Position = UDim2.new(0, 0, 1, -44)
	title.Size = UDim2.new(1, 0, 0, 24)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 20
	title.ZIndex = 2

	local note = MenuKit.sub(button, "Note", blurb)
	note.AnchorPoint = Vector2.new(0, 1)
	note.Position = UDim2.fromScale(0, 1)
	note.Size = UDim2.new(0.8, 0, 0, 40)
	note.TextSize = 13
	note.ZIndex = 2

	button.Activated:Connect(function()
		if not ProfileStore.hasDifficulty(id) then
			MenuController.toast("Mode " .. difficultyName(id) .. " belum terbuka", true)
			return
		end
		chosenDifficulty = id
		renderCreate()
	end)

	modeCards[id] = { root = button, stroke = stroke, badge = badge }
end

local function submitCreate()
	local create = createButton
	local errLabel = passwordError
	local pwBox = passwordBox
	if create == nil or errLabel == nil or pwBox == nil then
		return
	end
	if not create.enabled then
		return
	end
	errLabel.Text = ""

	if chosenAccess == "open" then
		Remotes.Events.CreateRoom:FireServer(chosenDifficulty, "")
		return
	end

	-- Panjang password diperiksa di client JUGA, bukan hanya di server. Bukan
	-- sebagai pengamanan -- `RoomRules.normalizePassword` yang menegakkannya
	-- dan client tidak pernah dipercaya -- melainkan supaya kesalahan yang
	-- pasti ditolak terbaca tepat di bawah kotaknya, bukan sebagai pesan
	-- melayang yang muncul sedetik kemudian di seberang layar.
	local normalized = RoomRules.normalizePassword(pwBox.Text)
	if normalized == nil then
		errLabel.Text = string.format(
			"Password %d sampai %d karakter.",
			RoomRules.PASSWORD_MIN,
			RoomRules.PASSWORD_MAX
		)
		return
	end
	Remotes.Events.CreateRoom:FireServer(chosenDifficulty, normalized)
end

local function buildCreate(stage: Frame)
	local screen = Instance.new("Frame")
	screen.Name = "Create"
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromScale(1, 1)
	screen.Parent = stage

	local main = MenuKit.panel(screen, "Main")
	main.AnchorPoint = Vector2.new(0.5, 0)
	main.Position = UDim2.new(0.5, -(SIDE_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	main.Size = UDim2.fromOffset(MAIN_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(main, 24)

	buildCrumb(main, "Create Room")

	local heading = MenuKit.heading(main, "Heading", "Buat room")
	heading.Position = UDim2.fromOffset(0, 52)
	heading.Size = UDim2.new(1, 0, 0, 30)

	local sub = MenuKit.sub(main, "Sub", "Atur mode dan akses, lalu tunggu pemain lain bergabung.")
	sub.Position = UDim2.fromOffset(0, 84)
	sub.Size = UDim2.new(1, 0, 0, 20)

	local modeLabel = MenuKit.label(main, "ModeLabel", "Mode")
	modeLabel.Position = UDim2.fromOffset(0, 118)
	modeLabel.Size = UDim2.new(1, 0, 0, 18)

	local modeRow = Instance.new("Frame")
	modeRow.Name = "Modes"
	modeRow.BackgroundTransparency = 1
	modeRow.Position = UDim2.fromOffset(0, 142)
	modeRow.Size = UDim2.new(1, 0, 0, 170)
	modeRow.Parent = main
	local modeCardWidth = (MAIN_WIDTH - 48 - 14) // 2
	MenuKit.grid(modeRow, Vector2.new(modeCardWidth, 170), Vector2.new(14, 0))

	buildModeCard(modeRow, "normal", 1, "Wave bertahap, cocok untuk latihan dan grinding koin.")
	buildModeCard(
		modeRow,
		"hard",
		2,
		"Monster lebih cepat dan tebal. Terbuka setelah tamat Normal."
	)

	local accessLabel = MenuKit.label(main, "AccessLabel", "Akses room")
	accessLabel.Position = UDim2.fromOffset(0, 330)
	accessLabel.Size = UDim2.new(1, 0, 0, 18)

	local seg = Instance.new("Frame")
	seg.Name = "Access"
	seg.BackgroundColor3 = MenuKit.PANEL_2
	seg.BorderSizePixel = 0
	seg.Position = UDim2.fromOffset(0, 354)
	seg.Size = UDim2.fromOffset(424, 48)
	seg.Parent = main
	MenuKit.corner(seg, MenuKit.R_MD)
	MenuKit.padding(seg, 4)
	local segLayout = MenuKit.list(seg, Enum.FillDirection.Horizontal, 4)
	segLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	local accessEntries: { { key: "open" | "lock", text: string } } = {
		{ key = "open", text = "Terbuka" },
		{ key = "lock", text = "Pakai password" },
	}
	for index, entry in accessEntries do
		local button = Instance.new("TextButton")
		button.Name = "Access_" .. entry.key
		button.LayoutOrder = index
		button.Text = entry.text
		button.AutoButtonColor = false
		button.BackgroundColor3 = MenuKit.CARD_2
		button.BackgroundTransparency = 1
		button.BorderSizePixel = 0
		button.Font = Enum.Font.GothamBold
		button.TextSize = 15
		button.TextColor3 = MenuKit.MUTED
		button.Size = UDim2.fromOffset(204, 40)
		button.Parent = seg
		MenuKit.corner(button, 9)
		button.Activated:Connect(function()
			chosenAccess = entry.key
			renderCreate()
			if entry.key == "lock" then
				local box = passwordBox
				if box ~= nil then
					box:CaptureFocus()
				end
			end
		end)
		accessButtons[entry.key] = button
	end

	local wrap = Instance.new("Frame")
	wrap.Name = "PasswordWrap"
	wrap.BackgroundTransparency = 1
	wrap.Position = UDim2.fromOffset(0, 414)
	wrap.Size = UDim2.new(1, 0, 0, 96)
	wrap.Visible = false
	wrap.Parent = main
	passwordWrap = wrap

	local pwLabel = MenuKit.label(
		wrap,
		"Label",
		string.format(
			"Password (%d sampai %d karakter)",
			RoomRules.PASSWORD_MIN,
			RoomRules.PASSWORD_MAX
		)
	)
	pwLabel.Size = UDim2.new(1, 0, 0, 18)

	-- Password room TIDAK disembunyikan jadi titik-titik, dan itu disengaja:
	-- host membacakannya ke temannya, jadi dia harus bisa melihat apa yang dia
	-- ketik. Yang dijaga password ini cuma siapa yang boleh masuk room, bukan
	-- akun siapa pun.
	local box = MenuKit.field(wrap, "Password", "Masukkan password room")
	box.Position = UDim2.fromOffset(0, 24)
	box.Size = UDim2.fromOffset(424, 46)
	box.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitCreate()
		end
	end)
	passwordBox = box

	local err = MenuKit.label(wrap, "Error", "")
	err.Position = UDim2.fromOffset(0, 74)
	err.Size = UDim2.new(1, 0, 0, 18)
	err.TextColor3 = MenuKit.PINK
	passwordError = err

	-- Panel kanan ------------------------------------------------------------
	local side = MenuKit.panel(screen, "Side")
	side.AnchorPoint = Vector2.new(0.5, 0)
	side.Position = UDim2.new(0.5, (MAIN_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	side.Size = UDim2.fromOffset(SIDE_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(side, 24)

	local summaryLabel = MenuKit.label(side, "SummaryLabel", "Ringkasan")
	summaryLabel.Size = UDim2.new(1, 0, 0, 18)

	local function summaryRow(index: number, title: string, value: string): TextLabel
		local row = Instance.new("Frame")
		row.Name = "Row" .. index
		row.BackgroundTransparency = 1
		row.Position = UDim2.fromOffset(0, 26 + (index - 1) * 34)
		row.Size = UDim2.new(1, 0, 0, 30)
		row.Parent = side

		local name = MenuKit.label(row, "Name", title)
		name.Size = UDim2.fromScale(0.45, 1)
		name.TextSize = 14

		local text = MenuKit.body(row, "Value", value)
		text.AnchorPoint = Vector2.new(1, 0)
		text.Position = UDim2.fromScale(1, 0)
		text.Size = UDim2.fromScale(0.55, 1)
		text.Font = Enum.Font.GothamBold
		text.TextSize = 14
		text.TextXAlignment = Enum.TextXAlignment.Right

		local line = Instance.new("Frame")
		line.Name = "Line"
		line.AnchorPoint = Vector2.new(0, 1)
		line.Position = UDim2.fromScale(0, 1)
		line.Size = UDim2.new(1, 0, 0, 1)
		line.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		line.BackgroundTransparency = 0.94
		line.BorderSizePixel = 0
		line.Parent = row

		return text
	end

	summaryMode = summaryRow(1, "Mode", "Normal")
	summaryAccess = summaryRow(2, "Akses", "Terbuka")
	summaryRow(3, "Pemain", string.format("Maks. %d", MAX_PLAYERS))
	summaryRow(4, "Mulai", string.format("%d detik di arena", RoomRules.WARMUP_SECONDS))

	local weaponLabel = MenuKit.label(side, "WeaponLabel", "Senjata yang dibawa")
	weaponLabel.Position = UDim2.fromOffset(0, 182)
	weaponLabel.Size = UDim2.new(1, 0, 0, 18)

	local mini = MenuKit.card(side, "WeaponMini", MenuKit.R_MD)
	mini.Position = UDim2.fromOffset(0, 206)
	mini.Size = UDim2.new(1, 0, 0, 74)
	MenuKit.padding(mini, 12)

	local viewHolder = Instance.new("Frame")
	viewHolder.Name = "View"
	viewHolder.BackgroundColor3 = MenuKit.PANEL_2
	viewHolder.BorderSizePixel = 0
	viewHolder.Size = UDim2.fromOffset(50, 50)
	viewHolder.Parent = mini
	MenuKit.corner(viewHolder, 10)
	createWeaponView = WeaponViewport.new(viewHolder, 50)

	local name = MenuKit.body(mini, "Name", "")
	name.Position = UDim2.fromOffset(60, 2)
	name.Size = UDim2.new(1, -140, 0, 18)
	name.Font = Enum.Font.GothamBold
	createWeaponName = name

	local stat = MenuKit.label(mini, "Stat", "")
	stat.Position = UDim2.fromOffset(60, 22)
	stat.Size = UDim2.new(1, -140, 0, 28)
	stat.TextSize = 12
	stat.TextWrapped = true
	createWeaponStat = stat

	local change = MenuKit.chip(mini, "Change", "Ganti")
	change.root.AnchorPoint = Vector2.new(1, 0.5)
	change.root.Position = UDim2.fromScale(1, 0.5)
	change.root.Size = UDim2.fromOffset(66, 32)
	change.root.Activated:Connect(function()
		MenuController.go("loadout")
	end)

	local create = MenuKit.button(side, "Create", "Buat room", "primary")
	create.root.AnchorPoint = Vector2.new(0.5, 1)
	create.root.Position = UDim2.fromScale(0.5, 1)
	create.root.Size = UDim2.new(1, 0, 0, 50)
	create.root.Activated:Connect(submitCreate)
	createButton = create

	MenuController.registerScreen("create", screen, renderCreate)
end

-- --------------------------------------------------------------------------
-- Layar Room
-- --------------------------------------------------------------------------

local function renderRoom()
	local title = roomTitle
	local badge = roomBadge
	local lockBadge = roomLockBadge
	local number = countNumber
	local text = countText
	local ready = readyButton
	local start = startButton
	local leave = leaveButton
	if
		title == nil
		or badge == nil
		or lockBadge == nil
		or number == nil
		or text == nil
		or ready == nil
		or start == nil
		or leave == nil
		or room == nil
	then
		return
	end

	-- Nama host, bukan kode. Itu yang dilihat orang lain di daftar room, jadi
	-- itu juga yang dilihat anggotanya di sini -- supaya "room siapa ini"
	-- punya jawaban yang sama di kedua layar.
	local hostName = "?"
	for _, member in room.members do
		if member.userId == room.hostUserId then
			hostName = member.name
			break
		end
	end
	title.Text = "Room " .. hostName

	local kind: MenuKit.BadgeKind = if room.difficultyId == "hard" then "hard" else "normal"
	MenuKit.setBadge(badge, string.upper(difficultyName(room.difficultyId)), kind)
	lockBadge.Visible = room.locked == true

	for index, slot in playerSlots do
		local member = room.members[index]
		if member == nil then
			slot.root.BackgroundTransparency = 1
			slot.emptyText.Visible = true
			slot.avatar.root.Visible = false
			slot.name.Visible = false
			slot.detail.Visible = false
			slot.crown.Visible = false
			continue
		end
		slot.root.BackgroundTransparency = 0
		slot.emptyText.Visible = false
		slot.avatar.root.Visible = true
		slot.name.Visible = true
		slot.detail.Visible = true
		slot.crown.Visible = member.userId == room.hostUserId

		MenuKit.setAvatar(slot.avatar, member.name, member.userId)
		slot.name.Text = if member.userId == localPlayer.UserId then "Kamu" else member.name
		slot.name.TextColor3 = if member.userId == localPlayer.UserId
			then MenuKit.CYAN
			else MenuKit.TEXT
		slot.detail.Text = string.format(
			"%s\n%s",
			weaponName(member.weaponId),
			if member.ready then "siap" else "belum siap"
		)
		slot.detail.TextColor3 = if member.ready then MenuKit.GREEN else MenuKit.MUTED
	end

	local me = myMember()
	local amReady = me ~= nil and me.ready
	local waiting = room.status == "waiting"

	MenuKit.setText(ready, if amReady then "Batal siap" else "Siap")
	MenuKit.setEnabled(ready, waiting)
	MenuKit.setEnabled(leave, waiting)

	-- Tombol berangkat MATI untuk yang bukan host, bukan disembunyikan: yang
	-- hilang terbaca sebagai fitur yang tidak ada, sementara yang mati plus
	-- keterangan di bawahnya terbaca sebagai "bukan giliranmu".
	local canStart, reason = RoomRules.canStart(room :: RoomRules.Room)
	MenuKit.setText(
		start,
		if isHost()
			then string.format("Berangkat (%d/%d)", #room.members, MAX_PLAYERS)
			else "Menunggu host berangkat"
	)
	MenuKit.setEnabled(start, isHost() and canStart and waiting)

	if room.status == "launching" then
		number.Text = "--"
		number.TextColor3 = MenuKit.GREEN
		text.Text = "Room berangkat. Arena sedang disiapkan."
		return
	end

	number.Text = string.format("%d/%d", #room.members, MAX_PLAYERS)
	number.TextColor3 = MenuKit.TEXT
	if isHost() then
		text.Text = if canStart then "Semua siap. Tekan Berangkat." else tostring(reason)
	elseif amReady then
		text.Text = "Menunggu host memberangkatkan."
	else
		text.Text = "Tekan Siap kalau sudah siap."
	end
end

local function buildPlayerSlot(parent: Instance, index: number): PlayerSlot
	local card = MenuKit.card(parent, "Slot" .. index)
	card.LayoutOrder = index

	-- Slot kosong digambar sebagai kartu yang SAMA, cuma latarnya dimatikan
	-- dan garis tepinya dibiarkan. Satu bentuk untuk dua keadaan membuat empat
	-- slot selalu sejajar, dan menghapus seluruh kelas bug tata letak yang
	-- muncul kalau pemain ketiga keluar sementara yang keempat masih ada.
	local empty = MenuKit.sub(card, "Empty", "Slot kosong\nmenunggu pemain")
	empty.Size = UDim2.fromScale(1, 1)
	empty.TextXAlignment = Enum.TextXAlignment.Center
	empty.TextYAlignment = Enum.TextYAlignment.Center
	empty.TextColor3 = MenuKit.DIM
	empty.TextSize = 13

	local crown = Icons.slot(card, "crown", 20)
	crown.AnchorPoint = Vector2.new(0.5, 0)
	crown.Position = UDim2.new(0.5, 0, 0, 12)

	local avatar = MenuKit.avatar(card, "Avatar", 56)
	avatar.root.AnchorPoint = Vector2.new(0.5, 0)
	avatar.root.Position = UDim2.new(0.5, 0, 0, 38)

	local name = MenuKit.body(card, "Name", "")
	name.AnchorPoint = Vector2.new(0.5, 0)
	name.Position = UDim2.new(0.5, 0, 0, 102)
	name.Size = UDim2.new(1, -12, 0, 18)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 14
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local detail = MenuKit.label(card, "Detail", "")
	detail.AnchorPoint = Vector2.new(0.5, 0)
	detail.Position = UDim2.new(0.5, 0, 0, 122)
	detail.Size = UDim2.new(1, -12, 0, 34)
	detail.TextSize = 12
	detail.TextXAlignment = Enum.TextXAlignment.Center
	detail.TextYAlignment = Enum.TextYAlignment.Top
	detail.TextWrapped = true

	return {
		root = card,
		crown = crown,
		avatar = avatar,
		name = name,
		detail = detail,
		emptyText = empty,
	}
end

local function buildRoom(stage: Frame)
	local screen = Instance.new("Frame")
	screen.Name = "Room"
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromScale(1, 1)
	screen.Parent = stage

	local card = MenuKit.panel(screen, "Card")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(900, 470)
	MenuKit.padding(card, 28)

	local glow = MenuKit.glow(card, "Glow", MenuKit.BLUE)
	glow.AnchorPoint = Vector2.new(0.5, 0)
	glow.Position = UDim2.new(0.5, 0, 0, -30)
	glow.Size = UDim2.fromOffset(340, 300)

	local title = MenuKit.body(card, "Title", "Room")
	title.Size = UDim2.fromOffset(230, 24)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.ZIndex = 2
	roomTitle = title

	local badge = MenuKit.badge(card, "Mode", "NORMAL", "normal")
	badge.Position = UDim2.fromOffset(238, 2)
	badge.ZIndex = 2
	roomBadge = badge

	local lockBadge = MenuKit.badge(card, "Lock", "PASSWORD", "lock")
	lockBadge.Position = UDim2.fromOffset(330, 2)
	lockBadge.Visible = false
	lockBadge.ZIndex = 2
	roomLockBadge = lockBadge

	local leave = MenuKit.button(card, "Leave", "Keluar room", "ghost")
	leave.root.AnchorPoint = Vector2.new(1, 0)
	leave.root.Position = UDim2.fromScale(1, 0)
	leave.root.Size = UDim2.fromOffset(140, 36)
	leave.root.TextSize = 14
	leave.root.ZIndex = 2
	leave.root.Activated:Connect(function()
		if not leave.enabled then
			return
		end
		Remotes.Events.LeaveRoom:FireServer()
	end)
	leaveButton = leave

	local number = MenuKit.body(card, "Count", "--")
	number.AnchorPoint = Vector2.new(0.5, 0)
	number.Position = UDim2.new(0.5, 0, 0, 50)
	number.Size = UDim2.new(1, 0, 0, 68)
	number.Font = Enum.Font.GothamBlack
	number.TextSize = 58
	number.TextXAlignment = Enum.TextXAlignment.Center
	number.ZIndex = 2
	countNumber = number

	local text = MenuKit.sub(card, "CountText", "")
	text.AnchorPoint = Vector2.new(0.5, 0)
	text.Position = UDim2.new(0.5, 0, 0, 122)
	text.Size = UDim2.new(1, 0, 0, 22)
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.ZIndex = 2
	countText = text

	local grid = Instance.new("Frame")
	grid.Name = "Players"
	grid.BackgroundTransparency = 1
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.Position = UDim2.new(0.5, 0, 0, 158)
	grid.Size = UDim2.new(1, 0, 0, 168)
	grid.ZIndex = 2
	grid.Parent = card
	local slotWidth = (900 - 56 - 14 * (MAX_PLAYERS - 1)) // MAX_PLAYERS
	MenuKit.grid(grid, Vector2.new(slotWidth, 168), Vector2.new(14, 0))

	for index = 1, MAX_PLAYERS do
		table.insert(playerSlots, buildPlayerSlot(grid, index))
	end

	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.BackgroundTransparency = 1
	actions.AnchorPoint = Vector2.new(0.5, 0)
	actions.Position = UDim2.new(0.5, 0, 0, 342)
	actions.Size = UDim2.new(1, 0, 0, 48)
	actions.ZIndex = 2
	actions.Parent = card
	local actionLayout = MenuKit.list(actions, Enum.FillDirection.Horizontal, 12)
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	-- Tombol Siap TIDAK ada di mockup, dan tetap dibangun di sini. Tanpa dia
	-- room tidak bisa berangkat sama sekali: `RoomRules.canStart` mensyaratkan
	-- semua anggota menandai dirinya siap, dan host tidak diberi keistimewaan
	-- apa pun soal itu. Mockup-nya memang lebih bersih, tapi yang lebih bersih
	-- di sini berarti tombol Berangkat yang tidak pernah bisa ditekan.
	local ready = MenuKit.button(actions, "Ready", "Siap", "outline")
	ready.root.LayoutOrder = 1
	ready.root.Size = UDim2.fromOffset(170, 48)
	ready.root.ZIndex = 2
	ready.root.Activated:Connect(function()
		if not ready.enabled then
			return
		end
		local me = myMember()
		Remotes.Events.SetRoomReady:FireServer(not (me ~= nil and me.ready))
	end)
	readyButton = ready

	local start = MenuKit.button(actions, "Start", "Berangkat", "primary")
	start.root.LayoutOrder = 2
	start.root.Size = UDim2.fromOffset(250, 48)
	start.root.ZIndex = 2
	start.root.Activated:Connect(function()
		if not start.enabled then
			return
		end
		Remotes.Events.StartRoom:FireServer()
	end)
	startButton = start

	local note = MenuKit.sub(
		card,
		"Note",
		string.format(
			"Senjata terkunci setelah berangkat. Match mulai %d detik setelah tiba di arena.",
			RoomRules.WARMUP_SECONDS
		)
	)
	note.AnchorPoint = Vector2.new(0.5, 1)
	note.Position = UDim2.fromScale(0.5, 1)
	note.Size = UDim2.new(1, 0, 0, 20)
	note.TextXAlignment = Enum.TextXAlignment.Center
	note.ZIndex = 2

	MenuController.registerScreen("room", screen, renderRoom)
end

-- --------------------------------------------------------------------------
-- Modal password
-- --------------------------------------------------------------------------

local function confirmJoin()
	local code = pendingLocked
	local box = joinPasswordBox
	local err = joinPasswordError
	local modal = passwordModal
	if code == nil or box == nil or err == nil or modal == nil then
		return
	end
	local normalized = RoomRules.normalizePassword(box.Text)
	if normalized == nil then
		err.Text = "Password belum diisi."
		return
	end
	err.Text = ""
	modal.overlay.Visible = false
	Remotes.Events.JoinRoom:FireServer(code, normalized)
end

local function buildPasswordModal(stage: Frame)
	local modal = MenuKit.modal(stage, "PasswordModal", 420, 300)
	passwordModal = modal
	MenuController.registerModal(modal.overlay)

	local panel = modal.panel
	MenuKit.padding(panel, 26)

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Text = ""
	close.AutoButtonColor = false
	close.BackgroundTransparency = 1
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(28, 28)
	close.ZIndex = 2
	close.Parent = panel
	local closeIcon = Icons.slot(close, "close", 22)
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.Position = UDim2.fromScale(0.5, 0.5)
	close.Activated:Connect(function()
		modal.overlay.Visible = false
		pendingLocked = nil
	end)

	local heading = MenuKit.heading(panel, "Title", "Room berpassword")
	heading.Size = UDim2.new(1, -36, 0, 28)
	heading.TextSize = 22

	local prompt = MenuKit.sub(panel, "Prompt", "Masukkan password dari host.")
	prompt.Position = UDim2.fromOffset(0, 36)
	prompt.Size = UDim2.new(1, 0, 0, 44)
	joinPromptText = prompt

	local box = MenuKit.field(panel, "Password", "Password")
	box.Position = UDim2.fromOffset(0, 90)
	box.Size = UDim2.new(1, 0, 0, 46)
	-- Enter mengirim, supaya kotak password bisa diselesaikan tanpa pindah ke
	-- mouse. `enterPressed` dibedakan dari kehilangan fokus biasa: pemain yang
	-- mengklik ke luar kotak sedang membatalkan, bukan mengirim.
	box.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			confirmJoin()
		end
	end)
	joinPasswordBox = box

	local err = MenuKit.label(panel, "Error", "")
	err.Position = UDim2.fromOffset(0, 142)
	err.Size = UDim2.new(1, 0, 0, 18)
	err.TextColor3 = MenuKit.PINK
	joinPasswordError = err

	local confirm = MenuKit.button(panel, "Confirm", "Gabung", "primary")
	confirm.root.AnchorPoint = Vector2.new(0.5, 1)
	confirm.root.Position = UDim2.fromScale(0.5, 1)
	confirm.root.Size = UDim2.new(1, 0, 0, 48)
	confirm.root.Activated:Connect(confirmJoin)
end

-- --------------------------------------------------------------------------
-- Siklus hidup
-- --------------------------------------------------------------------------

function RoomController.render()
	if room ~= nil then
		renderRoom()
		return
	end
	local current = MenuController.current()
	if current == "join" then
		renderJoin()
	elseif current == "create" then
		renderCreate()
	end
end

function RoomController.start()
	if started then
		return
	end
	started = true

	local stage = MenuController.stage()
	buildJoin(stage)
	buildCreate(stage)
	buildRoom(stage)
	buildPasswordModal(stage)

	renderCreate()
	renderJoin()

	Remotes.Events.RoomState.OnClientEvent:Connect(function(payload: unknown)
		-- nil berarti "kamu tidak di room mana pun", dan itu kabar yang sah --
		-- bukan paket rusak. Dia dikirim saat pemain keluar, saat room
		-- kadaluarsa, dan tepat sebelum teleport.
		if payload == nil then
			room = nil
			pendingLocked = nil
			-- Kembali ke Home berarti daftarnya sudah basi: room yang barusan
			-- ditinggalkan masih tercantum, dan room yang terisi selama pemain
			-- di dalam belum terlihat. Diminta ulang sekarang, bukan menunggu
			-- denyut lima detik berikutnya.
			Remotes.Events.ListRooms:FireServer()
			MenuController.lock(nil)
			return
		end
		if type(payload) ~= "table" then
			return
		end
		room = payload
		MenuController.lock("room")
		renderRoom()
	end)

	Remotes.Events.RoomList.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		rooms = payload :: { RoomRules.RoomSummary }
		if room == nil then
			renderJoin()
		end
	end)

	Remotes.Events.ActionResult.OnClientEvent:Connect(function(raw: unknown)
		if type(raw) ~= "table" then
			return
		end
		local data = raw :: { [string]: unknown }
		if type(data.action) ~= "string" or type(data.ok) ~= "boolean" then
			return
		end
		local action = data.action :: string
		if not OWN_ACTIONS[action] then
			return
		end
		local ok = data.ok :: boolean
		local reason = if type(data.reason) == "string" then data.reason :: string else nil

		-- Penolakan JoinRoom atas room terkunci hampir selalu berarti
		-- passwordnya salah, dan modalnya sudah tertutup saat jawaban ini
		-- datang. Dibuka kembali dengan pesannya di dalam, supaya pemain bisa
		-- langsung mencoba lagi tanpa mencari barisnya di daftar.
		local modal = passwordModal
		local err = joinPasswordError
		if
			not ok
			and action == "JoinRoom"
			and pendingLocked ~= nil
			and modal ~= nil
			and err ~= nil
		then
			err.Text = reason or "Ditolak server."
			modal.overlay.Visible = true
			RoomController.render()
			return
		end

		if ok and action == "JoinRoom" then
			pendingLocked = nil
		end
		MenuController.toast(reason or (if ok then "Beres." else "Ditolak server."), not ok)
		RoomController.render()
	end)

	ProfileStore.onChanged:Connect(function(_data)
		RoomController.render()
	end)

	-- Daftar disegarkan sendiri, tapi HANYA selama pemain berdiri di layar
	-- Join. Pemain yang sedang melihat Loadout atau sudah di dalam room tidak
	-- melihat daftar sama sekali, jadi memintanya di sana cuma membakar jatah
	-- rate limit yang dia butuhkan begitu dia kembali.
	Remotes.Events.ListRooms:FireServer()
	task.spawn(function()
		while true do
			task.wait(LIST_REFRESH_SECONDS)
			if room == nil and MenuController.current() == "join" then
				Remotes.Events.ListRooms:FireServer()
			end
		end
	end)
end

return RoomController
