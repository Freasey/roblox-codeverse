--!strict
-- RoomController.luau — layar awal dan layar room di place lobby.
--
-- Dua layar, satu panel yang ditukar isinya:
--
--   AWAL  : buat room (pilih kesulitan, password opsional), DAFTAR room yang
--           sedang menunggu, plus tombol papan skor.
--   ROOM  : nama host, daftar anggota beserta siapa yang sudah siap, tombol
--           siap, tombol berangkat (host), dan tombol keluar.
--
-- Kode room yang diketik tangan sudah TIDAK ADA sejak 2026-11-30. Teman
-- menemukan room lewat daftar, dan host yang ingin memilih siapa yang masuk
-- memasang password alih-alih merahasiakan kode. Bedanya bukan cuma cara
-- masuk: kode mengharuskan kedua orang bicara di luar game lebih dulu,
-- sementara daftar membuat orang asing bisa ikut -- dan itu yang dibutuhkan
-- game yang pemainnya belum banyak.
--
-- Yang menentukan layar mana yang tampil BUKAN tombol yang baru ditekan,
-- melainkan `RoomState` terakhir dari server. Itu disengaja: pemain bisa
-- terlempar keluar dari room oleh hal yang tidak dia lakukan -- room
-- kadaluarsa, host menutupnya, atau room berangkat -- dan layar yang digerakkan
-- tombol akan tetap menampilkan room yang sudah tidak ada.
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

local LeaderboardController = require(script.Parent.LeaderboardController)
local ProfileStore = require(script.Parent.Parent.Common.ProfileStore)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local RoomController = {}

local localPlayer = Players.LocalPlayer

local PANEL_WIDTH = 420
local PANEL_HEIGHT = 360
local MEMBER_HEIGHT = 30

-- Layar awal lebih besar dari layar room: dia memuat daftar yang harus bisa
-- dibaca sekilas, sementara layar room cuma memuat empat nama.
local HOME_WIDTH = 520
local HOME_HEIGHT = 486
local LIST_ROW_HEIGHT = 38

-- Baris daftar dibuat sebanyak ini SEKALI, lalu dipakai ulang. Membuat dan
-- menghapus Instance tiap kali daftar disegarkan membuat seluruh daftar
-- berkedip tiap lima detik.
local LIST_ROWS = 20

-- Daftar disegarkan sendiri selama pemain berdiri di layar awal. 5 detik:
-- cukup cepat supaya room yang baru dibuat teman muncul tanpa diminta, dan
-- cukup lambat supaya tidak menabrak rate limit `ListRooms` yang 1 per detik.
local LIST_REFRESH_SECONDS = 5

-- Urutan dipatok, bukan dari iterasi tabel: urutan iterasi tabel Luau tidak
-- dijamin, jadi tanpa daftar ini tombol kesulitan bisa bertukar tempat tiap
-- kali client dibuka.
local DIFFICULTY_ORDER = { "normal", "hard" }

-- Aksi yang balasannya milik panel ini. `ActionResult` dipakai bersama panel
-- loadout, jadi tanpa daftar ini penolakan "Senjata itu belum kamu miliki"
-- akan muncul di baris status room.
local OWN_ACTIONS: { [string]: true } = {
	CreateRoom = true,
	JoinRoom = true,
	LeaveRoom = true,
	SetRoomReady = true,
	StartRoom = true,
}

type MemberRow = {
	root: Frame,
	name: TextLabel,
	detail: TextLabel,
}

type ListRow = {
	root: Frame,
	name: TextLabel,
	detail: TextLabel,
	join: TextButton,
}

local gui: ScreenGui? = nil
local homeFrame: Frame? = nil
local roomFrame: Frame? = nil

local difficultyButtons: { [string]: TextButton } = {}
local createButton: TextButton? = nil
local refreshButton: TextButton? = nil
local listFrame: ScrollingFrame? = nil
local listRows: { ListRow } = {}
local listEmptyLabel: TextLabel? = nil
local joinPasswordBox: TextBox? = nil
local joinConfirm: TextButton? = nil
local joinPrompt: TextLabel? = nil
local boardButton: TextButton? = nil
local homeStatus: TextLabel? = nil

-- Daftar room terakhir dari server, dan room terkunci yang sedang ditunggu
-- passwordnya. Keduanya milik LAYAR, bukan milik server: server tidak pernah
-- tahu baris mana yang sedang dipilih pemain.
local rooms: { RoomRules.RoomSummary } = {}
local pendingLocked: string? = nil

local codeLabel: TextLabel? = nil
local roomStatus: TextLabel? = nil
local memberRows: { MemberRow } = {}
local readyButton: TextButton? = nil
local startButton: TextButton? = nil
local leaveButton: TextButton? = nil

-- Snapshot room terakhir dari server, atau nil kalau pemain tidak di room mana
-- pun. SATU-SATUNYA sumber kebenaran untuk layar mana yang tampil.
local room: any = nil
local chosenDifficulty = "normal"
local started = false

local NOTICE_SECONDS = 5
local noticeText: string? = nil
local noticeOk = false
local noticeUntil = 0

local function setNotice(text: string, ok: boolean)
	noticeText = text
	noticeOk = ok
	noticeUntil = os.clock() + NOTICE_SECONDS
end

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

-- --------------------------------------------------------------------------
-- Membangun UI
-- --------------------------------------------------------------------------

-- Kotak isian teks. Dibuat langsung, bukan lewat UiKit: dua pemakainya di file
-- ini satu-satunya tempat di seluruh game yang menerima ketikan pemain, jadi
-- helper untuk dua pemakai cuma memindahkan kodenya tanpa mengurangi apa pun.
local function textBox(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	placeholder: string
): TextBox
	local box = Instance.new("TextBox")
	box.Name = name
	box.Position = position
	box.Size = size
	box.BackgroundColor3 = UiKit.COLOR_BG
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Gotham
	box.TextSize = 14
	box.TextColor3 = UiKit.COLOR_TEXT
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = UiKit.COLOR_MUTED
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Parent = parent
	return box
end

local function buildHome(screen: ScreenGui)
	local frame = UiKit.panel(
		screen,
		"Home",
		UDim2.new(0.5, -HOME_WIDTH // 2, 0.5, -HOME_HEIGHT // 2),
		UDim2.fromOffset(HOME_WIDTH, HOME_HEIGHT)
	)
	local inner = HOME_WIDTH - 40

	local title = UiKit.label(
		frame,
		"Title",
		UDim2.fromOffset(20, 16),
		UDim2.fromOffset(inner, 28),
		"CODEVERSE"
	)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 22

	local subtitle = UiKit.label(
		frame,
		"Subtitle",
		UDim2.fromOffset(20, 44),
		UDim2.fromOffset(inner, 18),
		"Buat room sendiri, atau gabung room yang sedang menunggu."
	)
	subtitle.TextSize = 13
	subtitle.TextColor3 = UiKit.COLOR_MUTED

	-- Buat room ---------------------------------------------------------
	local createTitle = UiKit.label(
		frame,
		"CreateTitle",
		UDim2.fromOffset(20, 76),
		UDim2.fromOffset(inner, 16),
		"Buat room"
	)
	createTitle.TextSize = 12
	createTitle.TextColor3 = UiKit.COLOR_MUTED

	local difficultyWidth = (inner - 8) // #DIFFICULTY_ORDER
	for index, difficultyId in DIFFICULTY_ORDER do
		local def = Difficulties[difficultyId]
		if def == nil then
			continue
		end
		local button = UiKit.button(
			frame,
			"Difficulty" .. difficultyId,
			UDim2.fromOffset(20 + (index - 1) * (difficultyWidth + 8), 94),
			UDim2.fromOffset(difficultyWidth, 28),
			def.name
		)
		button.Activated:Connect(function()
			if not button.Active then
				return
			end
			chosenDifficulty = difficultyId
			RoomController.render()
		end)
		difficultyButtons[difficultyId] = button
	end

	local passwordBox = textBox(
		frame,
		"CreatePassword",
		UDim2.fromOffset(20, 130),
		UDim2.fromOffset(inner - 148, 30),
		"Password (kosongkan kalau room terbuka)"
	)

	local create = UiKit.button(
		frame,
		"Create",
		UDim2.new(1, -128, 0, 130),
		UDim2.fromOffset(108, 30),
		"Buat room"
	)
	create.Activated:Connect(function()
		if not create.Active then
			return
		end
		-- Password dikirim apa adanya. Yang memutuskan "kosong berarti room
		-- terbuka" `RoomRules.normalizePassword` di server, dan client tidak
		-- boleh ikut memutuskannya: dua tempat yang menafsirkan kotak kosong
		-- akan berselisih pada hari salah satunya diubah.
		Remotes.Events.CreateRoom:FireServer(chosenDifficulty, passwordBox.Text)
	end)

	-- Daftar room -------------------------------------------------------
	local listTitle = UiKit.label(
		frame,
		"ListTitle",
		UDim2.fromOffset(20, 174),
		UDim2.fromOffset(inner - 110, 16),
		"Room yang menunggu"
	)
	listTitle.TextSize = 12
	listTitle.TextColor3 = UiKit.COLOR_MUTED

	local refresh = UiKit.button(
		frame,
		"Refresh",
		UDim2.new(1, -120, 0, 170),
		UDim2.fromOffset(100, 24),
		"Segarkan"
	)
	refresh.TextSize = 12
	refresh.Activated:Connect(function()
		if not refresh.Active then
			return
		end
		Remotes.Events.ListRooms:FireServer()
	end)

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "List"
	scroller.Position = UDim2.fromOffset(20, 196)
	scroller.Size = UDim2.fromOffset(inner, 170)
	scroller.BackgroundColor3 = UiKit.COLOR_BG
	scroller.BorderSizePixel = 0
	scroller.ScrollBarThickness = 6
	scroller.CanvasSize = UDim2.new()
	scroller.Parent = frame

	local empty = UiKit.label(
		scroller,
		"Empty",
		UDim2.fromOffset(12, 12),
		UDim2.fromOffset(inner - 24, 40),
		"Belum ada room yang menunggu. Buat sendiri di atas."
	)
	empty.TextSize = 13
	empty.TextWrapped = true
	empty.TextColor3 = UiKit.COLOR_MUTED

	local rowWidth = inner - 12
	for index = 1, LIST_ROWS do
		local row = UiKit.panel(
			scroller,
			"Row" .. index,
			UDim2.fromOffset(0, (index - 1) * LIST_ROW_HEIGHT),
			UDim2.fromOffset(rowWidth, LIST_ROW_HEIGHT - 4)
		)
		row.BackgroundColor3 = UiKit.COLOR_PANEL
		row.Visible = false

		local name =
			UiKit.label(row, "Name", UDim2.fromOffset(10, 4), UDim2.fromOffset(240, 16), "")
		name.TextSize = 13

		local detail =
			UiKit.label(row, "Detail", UDim2.fromOffset(10, 19), UDim2.fromOffset(240, 13), "")
		detail.TextSize = 11
		detail.TextColor3 = UiKit.COLOR_MUTED

		local join =
			UiKit.button(row, "Join", UDim2.new(1, -96, 0, 5), UDim2.fromOffset(86, 24), "Gabung")
		join.TextSize = 12
		-- Baris dibaca dari `rooms` SAAT DIKLIK, bukan ditangkap saat dibuat.
		-- Baris ini dipakai ulang untuk room yang berbeda tiap kali daftar
		-- disegarkan, jadi id yang ditangkap sekali akan menunjuk ke room yang
		-- sudah lama hilang.
		join.Activated:Connect(function()
			if not join.Active then
				return
			end
			local summary = rooms[index]
			if summary == nil then
				return
			end
			if summary.locked then
				-- Terkunci: belum dikirim ke server. Yang terjadi cuma membuka
				-- kotak password di bawah daftar.
				pendingLocked = summary.code
				RoomController.render()
				local box = joinPasswordBox
				if box ~= nil then
					box.Text = ""
					box:CaptureFocus()
				end
				return
			end
			Remotes.Events.JoinRoom:FireServer(summary.code, nil)
		end)

		listRows[index] = { root = row, name = name, detail = detail, join = join }
	end

	-- Password untuk room terkunci --------------------------------------
	--
	-- Baris ini cuma muncul setelah pemain menekan Gabung pada room yang
	-- terkunci. Ditaruh di luar daftar, bukan di dalam barisnya: kotak isian
	-- yang tumbuh di tengah daftar menggeser semua baris di bawahnya, dan
	-- pemain kehilangan room yang barusan dia lihat.
	local prompt =
		UiKit.label(frame, "JoinPrompt", UDim2.fromOffset(20, 374), UDim2.fromOffset(inner, 16), "")
	prompt.TextSize = 12
	prompt.TextColor3 = UiKit.COLOR_WARN
	prompt.Visible = false

	local joinBox = textBox(
		frame,
		"JoinPassword",
		UDim2.fromOffset(20, 392),
		UDim2.fromOffset(inner - 148, 30),
		"Password room"
	)
	joinBox.Visible = false

	local confirm = UiKit.button(
		frame,
		"JoinConfirm",
		UDim2.new(1, -128, 0, 392),
		UDim2.fromOffset(108, 30),
		"Masuk"
	)
	confirm.Visible = false

	local function submitLocked()
		local code = pendingLocked
		if code == nil or not confirm.Active then
			return
		end
		Remotes.Events.JoinRoom:FireServer(code, joinBox.Text)
	end
	confirm.Activated:Connect(submitLocked)
	joinBox.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitLocked()
		end
	end)

	-- Status dan papan ---------------------------------------------------
	local status =
		UiKit.label(frame, "Status", UDim2.fromOffset(20, 428), UDim2.fromOffset(inner, 30), "")
	status.TextSize = 13
	status.TextWrapped = true
	status.TextColor3 = UiKit.COLOR_MUTED

	local board = UiKit.button(
		frame,
		"Board",
		UDim2.fromOffset(20, HOME_HEIGHT - 44),
		UDim2.fromOffset(inner, 28),
		"Papan wave tertinggi"
	)
	board.Activated:Connect(function()
		LeaderboardController.setVisible(not LeaderboardController.isVisible())
		RoomController.render()
	end)

	homeFrame = frame
	createButton = create
	refreshButton = refresh
	listFrame = scroller
	listEmptyLabel = empty
	joinPasswordBox = joinBox
	joinConfirm = confirm
	joinPrompt = prompt
	boardButton = board
	homeStatus = status
end

local function buildRoom(screen: ScreenGui)
	local frame = UiKit.panel(
		screen,
		"Room",
		UDim2.new(0.5, -PANEL_WIDTH // 2, 0.5, -PANEL_HEIGHT // 2),
		UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT)
	)
	frame.Visible = false

	local caption = UiKit.label(
		frame,
		"Caption",
		UDim2.fromOffset(20, 16),
		UDim2.fromOffset(PANEL_WIDTH - 40, 16),
		"Room"
	)
	caption.TextSize = 12
	caption.TextColor3 = UiKit.COLOR_MUTED

	-- Dulu di sini ada kode lima huruf berukuran 32pt, dibuat besar supaya bisa
	-- dibacakan ke teman lewat suara. Dia hilang bersama cara masuknya: teman
	-- sekarang menemukan room ini di daftar, jadi tidak ada lagi yang perlu
	-- dibacakan. Yang menggantikannya nama host -- satu-satunya hal yang
	-- dipakai orang untuk mengenali room ini di daftar itu.
	local code = UiKit.label(
		frame,
		"Title",
		UDim2.fromOffset(20, 34),
		UDim2.fromOffset(PANEL_WIDTH - 40, 30),
		"Room"
	)
	code.Font = Enum.Font.GothamBold
	code.TextSize = 24
	code.TextColor3 = UiKit.COLOR_ACCENT

	local status = UiKit.label(
		frame,
		"Status",
		UDim2.fromOffset(20, 74),
		UDim2.fromOffset(PANEL_WIDTH - 40, 32),
		""
	)
	status.TextSize = 13
	status.TextWrapped = true
	status.TextColor3 = UiKit.COLOR_MUTED

	-- Baris anggota dibuat SEBANYAK BATAS MAKSIMAL sekali di sini, lalu
	-- disembunyikan yang tidak terpakai. Membuat dan menghapus Instance tiap
	-- kali ada orang masuk berarti UI berkedip tiap detik saat polling
	-- menyegarkan room.
	for index = 1, RoomRules.MAX_PLAYERS do
		local row = UiKit.panel(
			frame,
			"Member" .. index,
			UDim2.fromOffset(20, 112 + (index - 1) * (MEMBER_HEIGHT + 6)),
			UDim2.fromOffset(PANEL_WIDTH - 40, MEMBER_HEIGHT)
		)
		row.BackgroundColor3 = UiKit.COLOR_BG
		row.Visible = false

		local name =
			UiKit.label(row, "Name", UDim2.fromOffset(10, 6), UDim2.fromOffset(180, 18), "")
		name.TextSize = 13

		local detail =
			UiKit.label(row, "Detail", UDim2.new(1, -200, 0, 6), UDim2.fromOffset(190, 18), "")
		detail.TextSize = 12
		detail.TextXAlignment = Enum.TextXAlignment.Right
		detail.TextColor3 = UiKit.COLOR_MUTED

		table.insert(memberRows, { root = row, name = name, detail = detail })
	end

	local rowsBottom = 112 + RoomRules.MAX_PLAYERS * (MEMBER_HEIGHT + 6)

	local ready = UiKit.button(
		frame,
		"Ready",
		UDim2.fromOffset(20, rowsBottom + 8),
		UDim2.fromOffset((PANEL_WIDTH - 48) // 2, 32),
		"Siap"
	)
	ready.Activated:Connect(function()
		if not ready.Active then
			return
		end
		local me = myMember()
		local next = if me == nil then true else not me.ready
		Remotes.Events.SetRoomReady:FireServer(next)
	end)

	local start = UiKit.button(
		frame,
		"Start",
		UDim2.new(1, -20 - (PANEL_WIDTH - 48) // 2, 0, rowsBottom + 8),
		UDim2.fromOffset((PANEL_WIDTH - 48) // 2, 32),
		"Berangkat"
	)
	start.Activated:Connect(function()
		if not start.Active then
			return
		end
		Remotes.Events.StartRoom:FireServer()
	end)

	local leave = UiKit.button(
		frame,
		"Leave",
		UDim2.fromOffset(20, rowsBottom + 48),
		UDim2.fromOffset(PANEL_WIDTH - 40, 26),
		"Keluar dari room"
	)
	leave.Activated:Connect(function()
		if not leave.Active then
			return
		end
		Remotes.Events.LeaveRoom:FireServer()
	end)

	roomFrame = frame
	codeLabel = code
	roomStatus = status
	readyButton = ready
	startButton = start
	leaveButton = leave
end

local function build()
	if gui ~= nil then
		return
	end
	-- DisplayOrder 30, di atas panel loadout (20): layar room adalah layar
	-- utama place ini, dan panel loadout yang menutupinya akan membuat pemain
	-- kehilangan tombol berangkat.
	local screen = UiKit.screenGui("CodeVerseRoom", 30)
	buildHome(screen)
	buildRoom(screen)
	screen.Parent = localPlayer:WaitForChild("PlayerGui")
	gui = screen
end

-- --------------------------------------------------------------------------
-- Menggambar
-- --------------------------------------------------------------------------

local function weaponName(weaponId: string): string
	local def = Weapons[weaponId]
	return if def ~= nil then def.name else weaponId
end

local function renderHome()
	local frame = homeFrame
	local status = homeStatus
	local create = createButton
	local refresh = refreshButton
	local scroller = listFrame
	local empty = listEmptyLabel
	local prompt = joinPrompt
	local joinBox = joinPasswordBox
	local confirm = joinConfirm
	local board = boardButton
	if
		frame == nil
		or status == nil
		or create == nil
		or refresh == nil
		or scroller == nil
		or empty == nil
		or prompt == nil
		or joinBox == nil
		or confirm == nil
		or board == nil
	then
		return
	end

	local data = ProfileStore.get()
	local loaded = data ~= nil

	for difficultyId, button in difficultyButtons do
		local unlocked = ProfileStore.hasDifficulty(difficultyId)
		local def = Difficulties[difficultyId]
		local name = if def ~= nil then def.name else difficultyId
		button.Text = if unlocked then name else name .. " (terkunci)"
		UiKit.setButtonEnabled(button, unlocked and difficultyId ~= chosenDifficulty)
	end

	-- Kesulitan yang dipilih bisa jadi terkunci kalau datanya baru selesai
	-- dimuat setelah pemain menekan tombolnya. Dikembalikan ke normal tanpa
	-- pesan: dia tidak pernah bisa memilihnya dengan sengaja.
	if not ProfileStore.hasDifficulty(chosenDifficulty) then
		chosenDifficulty = "normal"
	end

	UiKit.setButtonEnabled(create, loaded)
	UiKit.setButtonEnabled(refresh, true)
	board.Text = if LeaderboardController.isVisible() then "Tutup papan" else "Papan wave tertinggi"

	-- Daftar room --------------------------------------------------------
	--
	-- Baris yang tidak terpakai disembunyikan, bukan dihapus. Kalau room lebih
	-- banyak dari jumlah baris yang dibuat, sisanya tidak ditampilkan -- dan
	-- itu disengaja: daftar yang lebih panjang dari ini tidak akan dibaca
	-- siapa pun sampai bawah, dan tombol Segarkan selalu ada.
	local shown = math.min(#rooms, LIST_ROWS)
	empty.Visible = #rooms == 0
	for index, row in listRows do
		local summary = rooms[index]
		if summary == nil or index > shown then
			row.root.Visible = false
			continue
		end
		row.root.Visible = true

		local def = Difficulties[summary.difficultyId]
		local difficultyName = if def ~= nil then def.name else summary.difficultyId

		row.name.Text = summary.hostName
		row.name.TextColor3 = if summary.code == pendingLocked
			then UiKit.COLOR_ACCENT
			else UiKit.COLOR_TEXT

		-- "terkunci" ditulis sebagai KATA, bukan gembok. Font Gotham milik
		-- Roblox tidak punya glyph untuk bentuk geometri seperti itu, dan yang
		-- muncul di layar kotak kosong -- yang terbaca sebagai teks rusak,
		-- bukan sebagai penanda. Pelajaran yang sama sudah pernah dicatat di
		-- panel lobby soal karakter penanda pilihan.
		row.detail.Text = string.format(
			"%s · %d/%d%s",
			difficultyName,
			summary.memberCount,
			summary.maxPlayers,
			if summary.locked then " · terkunci" else ""
		)

		row.join.Text = if summary.locked then "Password" else "Gabung"
		UiKit.setButtonEnabled(row.join, loaded)
	end
	scroller.CanvasSize = UDim2.fromOffset(0, shown * LIST_ROW_HEIGHT)

	-- Password untuk room terkunci ---------------------------------------
	local locked = pendingLocked
	-- Room yang ditunggu passwordnya bisa hilang dari daftar di antara dua
	-- penyegaran: dia penuh, berangkat, atau host-nya keluar. Kotaknya ditutup
	-- daripada meminta password untuk sesuatu yang sudah tidak ada.
	if locked ~= nil then
		local stillThere = false
		for _, summary in rooms do
			if summary.code == locked then
				stillThere = true
				break
			end
		end
		if not stillThere then
			pendingLocked = nil
			locked = nil
		end
	end

	prompt.Visible = locked ~= nil
	joinBox.Visible = locked ~= nil
	confirm.Visible = locked ~= nil
	if locked ~= nil then
		local hostName = "?"
		for _, summary in rooms do
			if summary.code == locked then
				hostName = summary.hostName
				break
			end
		end
		prompt.Text = string.format("Room %s terkunci. Masukkan passwordnya.", hostName)
		UiKit.setButtonEnabled(confirm, loaded)
	end

	-- Status --------------------------------------------------------------
	local message = noticeText
	if message ~= nil then
		status.Text = message
		status.TextColor3 = if noticeOk then UiKit.COLOR_GOOD else UiKit.COLOR_BAD
	elseif not loaded then
		status.Text = "Memuat data kamu..."
		status.TextColor3 = UiKit.COLOR_MUTED
	else
		status.Text = string.format(
			"Match mulai %d detik setelah room berangkat. Maksimal %d pemain per room.",
			RoomRules.WARMUP_SECONDS,
			RoomRules.MAX_PLAYERS
		)
		status.TextColor3 = UiKit.COLOR_MUTED
	end
end

local function renderRoom()
	local frame = roomFrame
	local code = codeLabel
	local status = roomStatus
	local ready = readyButton
	local start = startButton
	local leave = leaveButton
	if
		frame == nil
		or code == nil
		or status == nil
		or ready == nil
		or start == nil
		or leave == nil
	then
		return
	end
	if room == nil then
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
	code.Text = string.format("Room %s", hostName)

	local difficultyDef = Difficulties[room.difficultyId]
	local difficultyName = if difficultyDef ~= nil then difficultyDef.name else room.difficultyId

	for index, row in memberRows do
		local member = room.members[index]
		if member == nil then
			row.root.Visible = false
			continue
		end
		row.root.Visible = true

		local tag = if member.userId == room.hostUserId then " (host)" else ""
		row.name.Text = member.name .. tag
		row.name.TextColor3 = if member.userId == localPlayer.UserId
			then UiKit.COLOR_ACCENT
			else UiKit.COLOR_TEXT

		row.detail.Text = string.format(
			"%s · %s",
			weaponName(member.weaponId),
			if member.ready then "siap" else "belum siap"
		)
		row.detail.TextColor3 = if member.ready then UiKit.COLOR_GOOD else UiKit.COLOR_MUTED
	end

	local me = myMember()
	local amReady = me ~= nil and me.ready
	ready.Text = if amReady then "Batal siap" else "Siap"
	UiKit.setButtonEnabled(ready, room.status == "waiting")

	-- Tombol berangkat MATI untuk yang bukan host, bukan disembunyikan: yang
	-- hilang terbaca sebagai fitur yang tidak ada, sementara yang mati plus
	-- baris status di bawahnya terbaca sebagai "bukan giliranmu".
	local canStart = RoomRules.canStart(room :: RoomRules.Room)
	UiKit.setButtonEnabled(start, isHost() and canStart and room.status == "waiting")
	UiKit.setButtonEnabled(leave, room.status == "waiting")

	local notice = noticeText
	if notice ~= nil then
		status.Text = notice
		status.TextColor3 = if noticeOk then UiKit.COLOR_GOOD else UiKit.COLOR_BAD
		return
	end

	status.TextColor3 = UiKit.COLOR_MUTED
	if room.status == "launching" then
		status.Text = "Berangkat ke arena..."
		status.TextColor3 = UiKit.COLOR_GOOD
	elseif not isHost() then
		status.Text = string.format(
			"%s%s · menunggu host memberangkatkan.",
			difficultyName,
			if room.locked then " · terkunci" else ""
		)
	else
		local _, reason = RoomRules.canStart(room :: RoomRules.Room)
		-- Host diberi tahu room-nya terkunci: dialah yang harus membagikan
		-- passwordnya ke orang yang dia mau ajak.
		local lockNote = if room.locked then " · terkunci" else ""
		status.Text = if canStart
			then string.format("%s%s · semua siap, tekan Berangkat.", difficultyName, lockNote)
			else string.format("%s%s · %s", difficultyName, lockNote, tostring(reason))
	end
end

-- Dipanggil dari dalam file ini dan dari handler remote, jadi dia bagian dari
-- API modul ini walaupun cuma dipakai di sini.
function RoomController.render()
	if noticeText ~= nil and os.clock() >= noticeUntil then
		noticeText = nil
	end

	local home = homeFrame
	local frame = roomFrame
	if home == nil or frame == nil then
		return
	end

	-- Satu sumber kebenaran, satu baris: ada room berarti layar room.
	local inRoom = room ~= nil
	home.Visible = not inRoom
	frame.Visible = inRoom

	if inRoom then
		renderRoom()
	else
		renderHome()
	end
end

-- --------------------------------------------------------------------------
-- Siklus hidup
-- --------------------------------------------------------------------------

function RoomController.start()
	if started then
		return
	end
	started = true

	build()
	RoomController.render()

	Remotes.Events.RoomState.OnClientEvent:Connect(function(payload: unknown)
		-- nil berarti "kamu tidak di room mana pun", dan itu kabar yang sah --
		-- bukan paket rusak. Dia dikirim saat pemain keluar, saat room
		-- kadaluarsa, dan tepat sebelum teleport.
		if payload == nil then
			room = nil
			-- Kembali ke layar awal berarti daftarnya sudah basi: room yang
			-- barusan ditinggalkan masih tercantum, dan room yang terisi
			-- selama pemain di dalam belum terlihat. Diminta ulang sekarang,
			-- bukan menunggu denyut lima detik berikutnya.
			Remotes.Events.ListRooms:FireServer()
			RoomController.render()
			return
		end
		if type(payload) ~= "table" then
			return
		end
		room = payload
		RoomController.render()
	end)

	Remotes.Events.RoomList.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		rooms = payload :: { RoomRules.RoomSummary }
		RoomController.render()
	end)

	Remotes.Events.ActionResult.OnClientEvent:Connect(function(raw: unknown)
		if type(raw) ~= "table" then
			return
		end
		local data = raw :: { [string]: unknown }
		if type(data.action) ~= "string" or type(data.ok) ~= "boolean" then
			return
		end
		if not OWN_ACTIONS[data.action :: string] then
			return
		end
		local ok = data.ok :: boolean
		local reason = if type(data.reason) == "string" then data.reason :: string else nil
		if ok then
			setNotice(reason or "Beres.", true)
		else
			setNotice(reason or "Ditolak server.", false)
		end
		RoomController.render()
	end)

	ProfileStore.onChanged:Connect(function(_data)
		RoomController.render()
	end)

	-- Baris pemberitahuan punya batas waktu, dan tidak ada satu pun kejadian
	-- yang menandai habisnya. Tanpa denyut ini, pesan terakhir menempel di
	-- layar sampai ada hal lain yang memicu render.
	task.spawn(function()
		while true do
			task.wait(1)
			if noticeText ~= nil then
				RoomController.render()
			end
		end
	end)

	-- Daftar disegarkan sendiri, tapi HANYA selama pemain berdiri di layar
	-- awal. Pemain yang sudah di dalam room tidak melihat daftar sama sekali,
	-- jadi memintanya di sana cuma membakar jatah rate limit yang dia
	-- butuhkan begitu dia keluar.
	Remotes.Events.ListRooms:FireServer()
	task.spawn(function()
		while true do
			task.wait(LIST_REFRESH_SECONDS)
			if room == nil then
				Remotes.Events.ListRooms:FireServer()
			end
		end
	end)
end

return RoomController
