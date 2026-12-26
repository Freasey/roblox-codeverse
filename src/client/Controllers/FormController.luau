--!strict
-- FormController.luau — panel lima pilihan stat, dan pengumuman bentuk
-- senjata yang lahir darinya.
--
-- Menggantikan panel upgrade senjata yang lama. Yang hilang bersamanya: harga
-- cash, level 1 sampai 10, dan tiga kartu alur. Yang menggantikannya tiga
-- tombol tanpa harga yang muncul lima kali sepanjang match.
--
-- Panel inilah yang akhirnya membuat cash tidak punya tujuan, dan pada
-- 25 Desember 2026 cash serta Toko Match dicabut seluruhnya.
--
-- SEMUA ATURANNYA DI SERVER
--
-- Panel ini tidak menghitung apa pun. Stat mana yang masih boleh dipilih
-- datang sebagai daftar dari server (`available`), bukan disimpulkan dari
-- jumlah pilihan yang terlihat di sini. Client yang menyimpulkan sendiri
-- adalah client yang suatu hari akan menggambar tombol hidup untuk pilihan
-- yang pasti ditolak -- dan pemain menekannya berkali-kali tanpa tahu kenapa
-- tidak terjadi apa-apa.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local FormRules = require(Shared.Modules.FormRules)
local Remotes = require(Shared.Remotes)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local MatchStore = require(script.Parent.MatchStore)

local FormController = {}

local started = false

local PANEL_WIDTH = 520
local PANEL_HEIGHT = 300
local CARD_WIDTH = 150
local CARD_HEIGHT = 120

type Card = {
	button: TextButton,
	pips: TextLabel,
}

local gui: ScreenGui? = nil
local panel: Frame? = nil
local titleLabel: TextLabel? = nil
local timerLabel: TextLabel? = nil
local footerLabel: TextLabel? = nil
local banner: TextLabel? = nil
local cards: { [string]: Card } = {}

-- Kapan hitungan mundur terakhir diterima, dan dari angka berapa. Sisa
-- detiknya dihitung client dari dua angka ini, bukan ditunggu dari server
-- tiap detik: satu pesan per detik per pemain untuk angka yang cuma turun
-- satu adalah lalu lintas yang tidak membeli apa pun.
local deadlineAt = 0
local bannerUntil = 0

local LABELS: { [string]: string } = {
	hp = "HP",
	speed = "Kecepatan",
	damage = "Damage",
}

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
-- Lebih cepat dibaca daripada "2/3" saat pemain cuma punya beberapa detik.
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

-- Tombol angka untuk tiap pilihan, dalam urutan `FormRules.STATS`.
--
-- Panel ini muncul lima kali per match, tiap kali dengan hitungan mundur
-- belasan detik, dan selama dia terbuka kursor dilepas dari tengah layar
-- (`InputController.uiWantsMouse`). Jadi harganya bukan cuma satu klik:
-- pemain melepas bidikan, mencari kursor, mengarahkannya, mengklik, lalu
-- mengunci bidikan lagi -- lima kali, di tengah wave. Angka 1/2/3 membuat
-- pilihan itu selesai tanpa tangan kanan meninggalkan posisinya.
--
-- Mouse TIDAK dicabut. Tombolnya tetap tombol, dan angkanya ditulis di
-- depan namanya supaya pintasannya ditemukan sendiri tanpa perlu diajarkan.
local NUMBER_KEYS: { Enum.KeyCode } = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three }

-- Satu pintu untuk dua jalan masuk, klik dan tombol angka.
--
-- Penjagaannya ada di sini dan bukan di pemanggilnya karena keduanya butuh
-- penjagaan yang SAMA: panel sedang terbuka, dan stat itu memang masih boleh
-- dipilih menurut server. Tanpa ini tombol angka bisa mengirim pilihan saat
-- panel tertutup -- server menolaknya, tapi penolakan yang tidak pernah
-- terlihat pemain adalah lalu lintas yang tidak membeli apa pun.
local function choose(stat: string)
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

local function build()
	if gui ~= nil then
		return
	end

	local screen = UiKit.screenGui("FormGui", 7)
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen

	local frame = UiKit.panel(
		screen,
		"Panel",
		UDim2.new(0.5, -PANEL_WIDTH // 2, 0.5, -PANEL_HEIGHT // 2),
		UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT)
	)
	frame.Visible = false
	panel = frame

	titleLabel = UiKit.label(
		frame,
		"Title",
		UDim2.fromOffset(20, 16),
		UDim2.fromOffset(PANEL_WIDTH - 40, 28),
		"Pilih peningkatan"
	);
	(titleLabel :: TextLabel).TextSize = 22

	timerLabel = UiKit.label(
		frame,
		"Timer",
		UDim2.fromOffset(20, 46),
		UDim2.fromOffset(PANEL_WIDTH - 40, 20),
		""
	)

	local left = (PANEL_WIDTH - (CARD_WIDTH * 3 + 20 * 2)) // 2
	for index, stat in FormRules.STATS do
		local x = left + (index - 1) * (CARD_WIDTH + 20)

		local button = UiKit.button(
			frame,
			stat,
			UDim2.fromOffset(x, 80),
			UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
			string.format("[%d]  %s\n%s", index, LABELS[stat] or stat, describe(stat))
		)
		button.TextWrapped = true

		local pips = UiKit.label(
			frame,
			stat .. "Pips",
			UDim2.fromOffset(x, 80 + CARD_HEIGHT + 6),
			UDim2.fromOffset(CARD_WIDTH, 20),
			pipsFor(0)
		)
		pips.TextSize = 18
		pips.TextXAlignment = Enum.TextXAlignment.Center

		button.MouseButton1Click:Connect(function()
			choose(stat)
		end)

		cards[stat] = { button = button, pips = pips }
	end

	footerLabel = UiKit.label(
		frame,
		"Footer",
		UDim2.fromOffset(20, PANEL_HEIGHT - 44),
		UDim2.fromOffset(PANEL_WIDTH - 40, 36),
		""
	);
	(footerLabel :: TextLabel).TextWrapped = true

	-- Pengumuman bentuk senjata. Panel terpisah dan bukan baris di dalam panel
	-- pilihan, karena dia muncul justru SESUDAH panel pilihan menghilang.
	local note =
		UiKit.label(screen, "Banner", UDim2.new(0.5, -220, 0.22, 0), UDim2.fromOffset(440, 40), "")
	note.TextSize = 22
	note.TextXAlignment = Enum.TextXAlignment.Center
	note.Visible = false
	banner = note
end

local function render()
	local frame = panel
	local title = titleLabel
	local footer = footerLabel
	if frame == nil or title == nil or footer == nil then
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
		card.pips.Text = pipsFor(countOf(picks, stat))
		UiKit.setButtonEnabled(card.button, state.pending and available[stat] == true)
	end

	local index = state.pickIndex or (FormRules.total(picks :: any) + 1)
	title.Text = string.format("Pilih peningkatan  %d/%d", index, state.picksTotal)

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
	local label = timerLabel
	local frame = panel
	if label ~= nil and frame ~= nil and frame.Visible then
		local remaining = math.max(0, deadlineAt - os.clock())
		label.Text =
			string.format("%.0f detik — kalau tidak memilih, HP yang diambilkan", remaining)
		label.TextColor3 = if remaining <= 5 then UiKit.COLOR_BAD else UiKit.COLOR_MUTED
	end

	local note = banner
	if note ~= nil and note.Visible and os.clock() >= bannerUntil then
		note.Visible = false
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
		end

		-- Bentuk baru diumumkan sekali, bukan tiap kali keadaan dikirim ulang.
		local formId = state.formId
		if formId ~= nil and formId ~= lastFormId then
			lastFormId = formId
			local note = banner
			if note ~= nil then
				note.Text = string.format("Senjatamu sekarang: %s", Abilities.nameOf(formId))
				note.TextColor3 = UiKit.COLOR_GOOD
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
