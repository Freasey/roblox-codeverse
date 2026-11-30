--!strict
-- RoomController.luau — layar awal dan layar room di place lobby.
--
-- Dua layar, satu panel yang ditukar isinya:
--
--   AWAL  : buat room (pilih kesulitan) atau gabung room (ketik kode),
--           plus tombol papan skor.
--   ROOM  : kode room yang bisa dibacakan ke teman, daftar anggota beserta
--           siapa yang sudah siap, tombol siap, tombol berangkat (host), dan
--           tombol keluar.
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

local gui: ScreenGui? = nil
local homeFrame: Frame? = nil
local roomFrame: Frame? = nil

local difficultyButtons: { [string]: TextButton } = {}
local createButton: TextButton? = nil
local joinButton: TextButton? = nil
local boardButton: TextButton? = nil
local homeStatus: TextLabel? = nil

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

local function buildHome(screen: ScreenGui)
	local frame = UiKit.panel(
		screen,
		"Home",
		UDim2.new(0.5, -PANEL_WIDTH // 2, 0.5, -PANEL_HEIGHT // 2),
		UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT)
	)

	local title = UiKit.label(
		frame,
		"Title",
		UDim2.fromOffset(20, 18),
		UDim2.fromOffset(PANEL_WIDTH - 40, 28),
		"CODEVERSE"
	)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 22

	local subtitle = UiKit.label(
		frame,
		"Subtitle",
		UDim2.fromOffset(20, 46),
		UDim2.fromOffset(PANEL_WIDTH - 40, 18),
		"Buat room untuk temanmu, atau masuk pakai kode."
	)
	subtitle.TextSize = 13
	subtitle.TextColor3 = UiKit.COLOR_MUTED

	-- Buat room ---------------------------------------------------------
	local createTitle = UiKit.label(
		frame,
		"CreateTitle",
		UDim2.fromOffset(20, 80),
		UDim2.fromOffset(PANEL_WIDTH - 40, 16),
		"Buat room"
	)
	createTitle.TextSize = 12
	createTitle.TextColor3 = UiKit.COLOR_MUTED

	local buttonWidth = (PANEL_WIDTH - 48) // #DIFFICULTY_ORDER
	for index, difficultyId in DIFFICULTY_ORDER do
		local def = Difficulties[difficultyId]
		if def == nil then
			continue
		end
		local button = UiKit.button(
			frame,
			"Difficulty" .. difficultyId,
			UDim2.fromOffset(20 + (index - 1) * (buttonWidth + 8), 100),
			UDim2.fromOffset(buttonWidth, 28),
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

	local create = UiKit.button(
		frame,
		"Create",
		UDim2.fromOffset(20, 136),
		UDim2.fromOffset(PANEL_WIDTH - 40, 32),
		"Buat room"
	)
	create.Activated:Connect(function()
		if not create.Active then
			return
		end
		Remotes.Events.CreateRoom:FireServer(chosenDifficulty)
	end)

	-- Gabung room -------------------------------------------------------
	local joinTitle = UiKit.label(
		frame,
		"JoinTitle",
		UDim2.fromOffset(20, 184),
		UDim2.fromOffset(PANEL_WIDTH - 40, 16),
		"Gabung room"
	)
	joinTitle.TextSize = 12
	joinTitle.TextColor3 = UiKit.COLOR_MUTED

	-- TextBox dibuat langsung, bukan lewat UiKit: ini satu-satunya tempat di
	-- seluruh game yang menerima ketikan pemain, jadi menambah helper untuk
	-- satu pemakai cuma memindahkan kodenya tanpa mengurangi apa pun.
	local box = Instance.new("TextBox")
	box.Name = "Code"
	box.Position = UDim2.fromOffset(20, 204)
	box.Size = UDim2.fromOffset(PANEL_WIDTH - 148, 32)
	box.BackgroundColor3 = UiKit.COLOR_BG
	box.BorderSizePixel = 0
	box.Font = Enum.Font.GothamBold
	box.TextSize = 18
	box.TextColor3 = UiKit.COLOR_TEXT
	box.PlaceholderText = string.rep("-", RoomRules.CODE_LENGTH)
	box.PlaceholderColor3 = UiKit.COLOR_MUTED
	box.Text = ""
	box.ClearTextOnFocus = false
	-- Batasnya longgar (bukan tepat CODE_LENGTH) supaya pemain yang menempel
	-- kode berisi spasi tidak terpotong di tengah. Yang merapikannya
	-- `RoomRules.normalizeCode` di server, yang memang sudah membuang spasi.
	box.TextEditable = true
	box.Parent = frame

	local join =
		UiKit.button(frame, "Join", UDim2.new(1, -128, 0, 204), UDim2.fromOffset(108, 32), "Masuk")
	local function submitJoin()
		if not join.Active then
			return
		end
		Remotes.Events.JoinRoom:FireServer(box.Text)
	end
	join.Activated:Connect(submitJoin)
	-- Enter ikut mengirim. Pemain yang baru mengetik kode hampir selalu menekan
	-- Enter lebih dulu daripada mencari tombolnya.
	box.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitJoin()
		end
	end)

	-- Papan skor --------------------------------------------------------
	local board = UiKit.button(
		frame,
		"Board",
		UDim2.fromOffset(20, 256),
		UDim2.fromOffset(PANEL_WIDTH - 40, 28),
		"Papan wave tertinggi"
	)
	board.Activated:Connect(function()
		LeaderboardController.setVisible(not LeaderboardController.isVisible())
		RoomController.render()
	end)

	local status = UiKit.label(
		frame,
		"Status",
		UDim2.fromOffset(20, 296),
		UDim2.fromOffset(PANEL_WIDTH - 40, 44),
		""
	)
	status.TextSize = 13
	status.TextWrapped = true
	status.TextColor3 = UiKit.COLOR_MUTED

	homeFrame = frame
	createButton = create
	joinButton = join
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
		"Kode room"
	)
	caption.TextSize = 12
	caption.TextColor3 = UiKit.COLOR_MUTED

	-- Kodenya besar dan berjarak. Dia ada untuk DIBACAKAN ke teman lewat
	-- suara atau diketik ulang, bukan untuk dibaca sekilas, jadi ukurannya
	-- dibuat jauh lebih besar dari teks lain di panel ini.
	local code = UiKit.label(
		frame,
		"Code",
		UDim2.fromOffset(20, 34),
		UDim2.fromOffset(PANEL_WIDTH - 40, 36),
		"-----"
	)
	code.Font = Enum.Font.GothamBold
	code.TextSize = 32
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
	local join = joinButton
	local board = boardButton
	if frame == nil or status == nil or create == nil or join == nil or board == nil then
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
	UiKit.setButtonEnabled(join, loaded)
	board.Text = if LeaderboardController.isVisible() then "Tutup papan" else "Papan wave tertinggi"

	local notice = noticeText
	if notice ~= nil then
		status.Text = notice
		status.TextColor3 = if noticeOk then UiKit.COLOR_GOOD else UiKit.COLOR_BAD
	elseif not loaded then
		status.Text = "Memuat data kamu..."
		status.TextColor3 = UiKit.COLOR_MUTED
	else
		status.Text = string.format(
			"Match mulai %d detik setelah room berangkat. Maksimal %d pemain.",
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

	-- Kode ditampilkan berjarak ("A B 2 C D"). Satu-satunya gunanya dibacakan
	-- atau diketik ulang orang lain, dan huruf yang menempel jauh lebih mudah
	-- salah baca.
	local spaced = {}
	for index = 1, #room.code do
		table.insert(spaced, string.sub(room.code, index, index))
	end
	code.Text = table.concat(spaced, " ")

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
		status.Text = string.format("%s · menunggu host memberangkatkan.", difficultyName)
	else
		local _, reason = RoomRules.canStart(room :: RoomRules.Room)
		status.Text = if canStart
			then string.format("%s · semua siap, tekan Berangkat.", difficultyName)
			else string.format("%s · %s", difficultyName, tostring(reason))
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
			-- Kode di kotak isian sengaja TIDAK dibersihkan: pemain yang
			-- room-nya kadaluarsa hampir selalu ingin mencoba kode yang sama
			-- lagi, dan mengetiknya ulang dari awal adalah hukuman untuk
			-- sesuatu yang bukan salahnya.
			RoomController.render()
			return
		end
		if type(payload) ~= "table" then
			return
		end
		room = payload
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
end

return RoomController
