--!strict
-- LeaderboardController.luau — papan wave tertinggi, sebagai modal (M6,
-- LB-01..LB-05).
--
-- Papannya hidup di file sendiri karena dia tidak berbagi apa pun dengan layar
-- lain: tidak ada tombol yang mengirim niat, tidak ada data pemain yang
-- dibaca, dan satu-satunya sumbernya satu RemoteFunction.
--
-- Papan ini MEMBACA saja. Tidak ada satu pun keputusan gameplay yang diambil
-- dari isinya, jadi client yang dimodifikasi paling jauh bisa membohongi
-- layarnya sendiri.
--
-- DUA TAB, BUKAN SATU DAFTAR
--
-- Mockup menu menggambar papan ini sebagai satu daftar untuk semua mode.
-- Yang dibangun di sini tetap punya dua tab, dan itu bukan kelalaian: papan
-- disimpan server PER TINGKAT KESULITAN (`GetLeaderboard` menerima
-- difficultyId, `LeaderboardService` menyimpan satu daftar per tingkat), dan
-- wave 20 di Normal bukan pencapaian yang sama dengan wave 20 di Hard --
-- monsternya 1,8 kali lebih tebal. Menggabungkan keduanya jadi satu daftar
-- akan membuat papan Hard tidak pernah terlihat, dan membuang data yang
-- servernya sudah menyimpan dengan benar.
--
-- Soal `InvokeServer`: dia dipanggil di dalam `task.spawn` dan dibungkus
-- pcall. RemoteFunction menunggu balasan server, jadi memanggilnya dari jalur
-- UI biasa berarti satu klik tab bisa membekukan seluruh client kalau server
-- sedang sibuk. Server sendiri sudah dirancang untuk menjawab tanpa yield
-- (lihat LeaderboardService), tapi client tidak boleh bergantung pada janji
-- itu -- dia tetangga yang tidak dia kendalikan.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Difficulties = require(Shared.Modules.Difficulties)
local LeaderboardRules = require(Shared.Modules.LeaderboardRules)
local Remotes = require(Shared.Remotes)
local Types = require(Shared.Modules.Types)

local Common = script.Parent.Parent.Common
local Icons = require(Common.Icons)
local MenuKit = require(Common.MenuKit)

local MenuController = require(script.Parent.MenuController)

local LeaderboardController = {}

type Entry = Types.LeaderboardEntry

type Row = {
	root: Frame,
	rank: TextLabel,
	avatar: MenuKit.Avatar,
	name: TextLabel,
	wave: TextLabel,
}

local MODAL_WIDTH = 480
local ROW_HEIGHT = 48
local LIST_TOP = 134

-- Urutan tab dipatok di sini, bukan dari iterasi `Difficulties`: urutan
-- iterasi tabel Luau tidak dijamin, jadi tanpa daftar ini posisi tab bisa
-- bertukar tiap kali client dibuka.
local DIFFICULTY_ORDER = { "normal", "hard" }

-- Papan diminta ulang berkala supaya rekor pemain lain di server yang sama
-- ikut terlihat tanpa menekan apa pun. 20 detik, jauh di bawah rate limit
-- remote-nya (2 per detik) dan jauh di atas biaya satu pembacaan di server,
-- yang dijawab dari memori.
local REFRESH_SECONDS = 20

local localPlayer = Players.LocalPlayer

local modal: MenuKit.Modal? = nil
local statusLabel: TextLabel? = nil
local rows: { Row } = {}
local tabs: { [string]: MenuKit.Chip } = {}

local selected = "normal"
local boards: { [string]: { Entry } } = {}
local inFlight: { [string]: boolean } = {}
local started = false

local function setRows(entries: { Entry })
	for index, row in rows do
		local entry = entries[index]
		if entry == nil then
			row.root.Visible = false
			continue
		end
		row.root.Visible = true
		row.rank.Text = tostring(index)
		-- Tiga warna untuk tiga peringkat teratas, muted untuk sisanya. Satu
		-- penanda yang terbaca tanpa membaca angkanya.
		row.rank.TextColor3 = if index == 1
			then MenuKit.ORANGE
			elseif index == 2 then Color3.fromRGB(214, 220, 255)
			elseif index == 3 then Color3.fromRGB(227, 163, 122)
			else MenuKit.MUTED

		-- Nama pemain ditulis ke label polos, bukan RichText: RichText
		-- memperlakukan nama sebagai markup, dan nama yang kebetulan
		-- mengandung tanda kurung sudut akan hilang sebagian.
		row.name.Text = entry.name
		MenuKit.setAvatar(row.avatar, entry.name, entry.userId)

		local me = entry.userId == localPlayer.UserId
		row.name.TextColor3 = if me then MenuKit.CYAN else MenuKit.TEXT
		row.wave.Text = string.format("Wave %d", entry.wave)
		row.root.BackgroundColor3 = if me then MenuKit.CARD_2 else MenuKit.CARD
	end
end

local function render()
	local status = statusLabel
	if status == nil then
		return
	end

	for id, chip in tabs do
		MenuKit.setChip(chip, id == selected)
	end

	local entries = boards[selected]
	if entries == nil then
		status.Text = "Memuat papan..."
		setRows({})
		return
	end
	if #entries == 0 then
		status.Text = "Belum ada catatan di tingkat ini."
		setRows({})
		return
	end

	local def = Difficulties[selected]
	status.Text = string.format("Wave tertinggi · %s", if def ~= nil then def.name else selected)
	setRows(entries)
end

-- Satu permintaan per tingkat, bukan satu permintaan untuk seluruh panel.
-- Menghalangi duplikat untuk tingkat yang SAMA memang perlu: menekan tombol
-- tab berulang kali tidak boleh menumpuk panggilan remote. Tapi menghalangi
-- tingkat yang BERBEDA akan membuat pemain yang berpindah tab selagi
-- permintaan pertama di jalan melihat "Memuat papan..." sampai refresh berkala
-- berikutnya, 20 detik kemudian.
--
-- Balasan yang datang tidak berurutan tidak jadi masalah karena tiap balasan
-- ditulis ke kuncinya sendiri di `boards`, dan `render` selalu membaca kunci
-- tab yang sedang menyala.
local function request(difficultyId: string)
	if inFlight[difficultyId] then
		return
	end
	inFlight[difficultyId] = true
	task.spawn(function()
		local ok, result = pcall(function()
			return Remotes.Functions.GetLeaderboard:InvokeServer(difficultyId)
		end)
		inFlight[difficultyId] = nil

		if not ok then
			-- Tidak ada papan baru, tapi juga tidak ada yang rusak. Yang lama
			-- dibiarkan di layar; menghapusnya karena satu panggilan gagal
			-- membuat papan berkedip kosong tiap kali server sibuk.
			warn(string.format("[LeaderboardController] gagal meminta papan: %s", tostring(result)))
			return
		end
		if type(result) ~= "table" then
			-- `nil` berarti server menolak dengan rapi (kena rate limit, atau
			-- tingkat yang tidak dikenal). Bukan error, dan juga BUKAN papan
			-- kosong: menulis `{}` ke sini akan membuat penolakan terbaca
			-- sebagai "belum ada catatan di tingkat ini", padahal yang terjadi
			-- cuma satu permintaan yang ditolak.
			render()
			return
		end

		local entries: { Entry } = {}
		for _, raw in result :: { any } do
			if
				type(raw) == "table"
				and type(raw.userId) == "number"
				and type(raw.name) == "string"
				and type(raw.wave) == "number"
			then
				table.insert(entries, {
					userId = raw.userId,
					name = raw.name,
					wave = math.floor(raw.wave),
				})
			end
		end
		-- Diurutkan ulang di client dengan fungsi yang sama dengan server.
		-- Bukan karena server tidak dipercaya mengurutkan, tapi karena baris
		-- yang tidak lolos validasi di atas bisa meninggalkan lubang, dan
		-- `rank` yang sama menutup lubang itu dengan aturan yang sama.
		boards[difficultyId] = LeaderboardRules.rank(entries)
		render()
	end)
end

local function buildRow(parent: Instance, index: number): Row
	local root = MenuKit.card(parent, "Row" .. index, MenuKit.R_MD)
	root.LayoutOrder = index
	root.Size = UDim2.new(1, 0, 0, ROW_HEIGHT - 8)
	root.Visible = false
	MenuKit.padX(root, 10)

	local rank = MenuKit.body(root, "Rank", "")
	rank.Size = UDim2.fromOffset(26, 28)
	rank.Font = Enum.Font.GothamBlack
	rank.TextSize = 14
	rank.TextXAlignment = Enum.TextXAlignment.Center

	local avatar = MenuKit.avatar(root, "Avatar", 28)
	avatar.root.Position = UDim2.fromOffset(34, 0)

	local name = MenuKit.body(root, "Name", "")
	name.Position = UDim2.fromOffset(72, 0)
	name.Size = UDim2.new(1, -180, 0, 28)
	name.TextSize = 14
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local wave = MenuKit.body(root, "Wave", "")
	wave.AnchorPoint = Vector2.new(1, 0)
	wave.Position = UDim2.fromScale(1, 0)
	wave.Size = UDim2.fromOffset(96, 28)
	wave.Font = Enum.Font.GothamBold
	wave.TextSize = 14
	wave.TextColor3 = MenuKit.CYAN
	wave.TextXAlignment = Enum.TextXAlignment.Right

	return { root = root, rank = rank, avatar = avatar, name = name, wave = wave }
end

local function build(stage: Frame)
	local height = LIST_TOP + LeaderboardRules.MAX_ENTRIES * ROW_HEIGHT + 26
	local created = MenuKit.modal(stage, "LeaderboardModal", MODAL_WIDTH, height)
	modal = created
	MenuController.registerModal(created.overlay)

	local panel = created.panel
	MenuKit.padding(panel, 26)

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Text = ""
	close.AutoButtonColor = false
	close.BackgroundTransparency = 1
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(28, 28)
	close.ZIndex = 3
	close.Parent = panel
	local closeIcon = Icons.slot(close, "close", 22)
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.Position = UDim2.fromScale(0.5, 0.5)
	close.Activated:Connect(function()
		created.overlay.Visible = false
	end)

	local icon = Icons.slot(panel, "leaderboard", 48)
	icon.Position = UDim2.fromOffset(0, 0)

	local heading = MenuKit.heading(panel, "Title", "Leaderboard")
	heading.Position = UDim2.fromOffset(62, 0)
	heading.Size = UDim2.new(1, -100, 0, 26)
	heading.TextSize = 22

	local status = MenuKit.sub(panel, "Status", "Memuat papan...")
	status.Position = UDim2.fromOffset(62, 26)
	status.Size = UDim2.new(1, -100, 0, 22)
	statusLabel = status

	local tabRow = Instance.new("Frame")
	tabRow.Name = "Tabs"
	tabRow.BackgroundTransparency = 1
	tabRow.Position = UDim2.fromOffset(0, 70)
	tabRow.Size = UDim2.new(1, 0, 0, 34)
	tabRow.Parent = panel
	MenuKit.list(tabRow, Enum.FillDirection.Horizontal, 8)

	for index, difficultyId in DIFFICULTY_ORDER do
		local def = Difficulties[difficultyId]
		local chip = MenuKit.chip(
			tabRow,
			"Tab_" .. difficultyId,
			if def ~= nil then def.name else difficultyId
		)
		chip.root.LayoutOrder = index
		chip.root.Size = UDim2.fromOffset(100, 34)
		chip.root.Activated:Connect(function()
			selected = difficultyId
			render()
			request(difficultyId)
		end)
		tabs[difficultyId] = chip
	end

	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(0, LIST_TOP - 26)
	list.Size = UDim2.new(1, 0, 1, -(LIST_TOP - 26))
	list.Parent = panel
	MenuKit.list(list, Enum.FillDirection.Vertical, 8)

	for index = 1, LeaderboardRules.MAX_ENTRIES do
		table.insert(rows, buildRow(list, index))
	end
end

-- Buka atau tutup papan. Dipanggil `MenuController` dari tombol di Home.
function LeaderboardController.setVisible(visible: boolean)
	local created = modal
	if created == nil then
		return
	end
	created.overlay.Visible = visible
	if visible then
		request(selected)
	end
end

function LeaderboardController.isVisible(): boolean
	local created = modal
	return created ~= nil and created.overlay.Visible
end

function LeaderboardController.start()
	if started then
		return
	end
	started = true

	build(MenuController.stage())
	render()
	request(selected)

	-- Tombol Leaderboard ada di layar Home, yang dimiliki MenuController.
	-- Dia tidak boleh require file ini (itu akan jadi require berputar), jadi
	-- yang dipasang ke sana fungsinya, bukan modulnya.
	MenuController.bindLeaderboard(function()
		LeaderboardController.setVisible(not LeaderboardController.isVisible())
	end)

	-- Pemicu "minta ulang karena match baru selesai" yang dulu ada di sini
	-- hilang bersama `MatchStore`: place ini tidak pernah tahu kapan sebuah
	-- match berakhir, karena match terjadi di place lain.
	--
	-- Penggantinya bukan pemicu lain melainkan kenyataan: pemain yang selesai
	-- match di-teleport KEMBALI ke place ini, jadi client-nya lahir baru dan
	-- `request(selected)` di atas sudah jalan sekali sebagai bagian dari
	-- start(). Penyegaran berkala di bawah yang mengurus sisanya.
	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			-- Papan yang tidak terlihat tidak diminta ulang. Selama satu match
			-- penuh itu menghemat belasan panggilan remote yang hasilnya tidak
			-- akan dilihat siapa pun.
			if LeaderboardController.isVisible() then
				request(selected)
			end
		end
	end)
end

return LeaderboardController
