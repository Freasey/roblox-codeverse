--!strict
-- HudController.luau — HP Core, nomor wave, state match, timer.
--
-- Semua yang ditampilkan datang dari MatchStore, yang isinya payload
-- `Remotes.MatchState` (bagian 3.6). Controller ini
-- tidak menghitung apa pun: kalau HUD menghitung sendiri (misal menghitung
-- timer turun dengan jamnya sendiri), angkanya akan melenceng dari server
-- begitu ada satu paket yang hilang, dan pemain melihat hitung mundur yang
-- tidak cocok dengan apa yang sebenarnya terjadi.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bosses = require(ReplicatedStorage.Shared.Modules.Bosses)
local Config = require(ReplicatedStorage.Shared.Config)
local Device = require(script.Parent.Parent.Common.Device)
local MatchStore = require(script.Parent.MatchStore)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local HudController = {}

local localPlayer = Players.LocalPlayer

local STATE_TEXT: { [string]: string } = {
	Lobby = "Di lobby",
	Loadout = "Pilih senjata",
	Countdown = "Match mulai dalam",
	WaveActive = "Bertahan!",
	Intermission = "Jeda, siapkan diri",
	Ended = "Match selesai",
}

local gui: ScreenGui? = nil
local waveLabel: TextLabel? = nil
local stateLabel: TextLabel? = nil
local coreBar: UiKit.Bar? = nil
local bossPanel: Frame? = nil
local bossBar: UiKit.Bar? = nil
local started = false

-- Ikut mengecilkan panel di puncak layar bersama HUD bawah.
--
-- Di PC tidak ada yang berubah: `bindHudScale` menjawab 1 di sana, dan titik
-- jangkar tengah-atas di bawah ini menghasilkan posisi yang sama persis
-- dengan offset -170 yang dipakai sebelumnya -- angka itu memang setengah
-- lebar panelnya.
--
-- Di ponsel mendatar panel setinggi 76 piksel memakan hampir seperlima layar,
-- dan dia duduk tepat di jalur pandang pemain: nomor wave menimpa pesan chat,
-- dan bar HP Core menimpa musuh yang baru datang.
local function scaleToScreen(panel: Frame)
	local topOffset = panel.Position.Y.Offset

	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, topOffset)

	local scale = Instance.new("UIScale")
	scale.Parent = panel

	-- Jarak dari puncak layar ikut dikecilkan. Kalau tidak, panel boss yang
	-- mengecil akan menggantung dengan celah kosong di antara dia dan panel
	-- di atasnya, dan celah itu melebar makin kecil layarnya.
	Device.bindHudScale(function(value: number)
		scale.Scale = value
		panel.Position = UDim2.new(0.5, 0, 0, math.round(topOffset * value))
	end)
end

local function build()
	if gui ~= nil then
		return
	end

	local screen = UiKit.screenGui("CodeVerseHud", 10)

	local panel = UiKit.panel(screen, "Top", UDim2.new(0.5, -170, 0, 12), UDim2.fromOffset(340, 76))
	scaleToScreen(panel)

	local wave = UiKit.label(panel, "Wave", UDim2.fromOffset(14, 6), UDim2.fromOffset(190, 20), "")
	wave.Font = Enum.Font.GothamBold

	local state =
		UiKit.label(panel, "State", UDim2.fromOffset(14, 28), UDim2.fromOffset(312, 18), "")
	state.TextColor3 = UiKit.COLOR_MUTED
	state.TextSize = 14

	local core = UiKit.bar(panel, "CoreHp", UDim2.fromOffset(14, 50), UDim2.fromOffset(312, 16))

	-- Panel boss dipasang sekarang tapi disembunyikan sampai BossState bilang
	-- ada boss hidup (M4).
	local boss = UiKit.panel(screen, "Boss", UDim2.new(0.5, -200, 0, 96), UDim2.fromOffset(400, 44))
	boss.Visible = false
	scaleToScreen(boss)
	local bossName =
		UiKit.label(boss, "Name", UDim2.fromOffset(12, 4), UDim2.fromOffset(376, 16), "")
	bossName.TextSize = 14
	bossName.TextColor3 = UiKit.COLOR_BAD
	bossName.Font = Enum.Font.GothamBold
	local bossHp = UiKit.bar(boss, "Hp", UDim2.fromOffset(12, 22), UDim2.fromOffset(376, 14))

	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	gui = screen
	waveLabel = wave
	stateLabel = state
	coreBar = core
	bossPanel = boss
	bossBar = bossHp
end

local function renderMatch()
	local payload = MatchStore.get()
	local wave = waveLabel
	local state = stateLabel
	local bar = coreBar
	if payload == nil or wave == nil or state == nil or bar == nil then
		return
	end

	wave.Text = string.format("Wave %d / %d", payload.wave, Config.LAST_WAVE)

	local description = STATE_TEXT[payload.state] or payload.state
	if payload.timer > 0 then
		state.Text = string.format("%s · %ds", description, math.ceil(payload.timer))
	else
		state.Text = description
	end

	UiKit.setBar(
		bar,
		payload.coreHp,
		payload.coreMaxHp,
		string.format(
			"Core %d / %d",
			math.floor(payload.coreHp + 0.5),
			math.floor(payload.coreMaxHp + 0.5)
		)
	)
end

local function renderBoss()
	local panel = bossPanel
	local bar = bossBar
	if panel == nil or bar == nil then
		return
	end

	local boss = MatchStore.getBossState()
	if boss == nil or not boss.alive then
		panel.Visible = false
		return
	end

	-- Nama dan analoginya dibaca dari Bosses.luau di client, bukan dikirim
	-- server: teksnya data statis yang identik di dua sisi, jadi mengirimnya
	-- tiap update HP cuma menambah trafik tanpa menambah informasi.
	local nameLabel = panel:FindFirstChild("Name")
	if nameLabel ~= nil and nameLabel:IsA("TextLabel") then
		local def = Bosses[boss.bossId]
		nameLabel.Text = if def ~= nil
			then string.format("%s — %s", def.name, def.analogy)
			else boss.bossId
	end

	panel.Visible = true
	local percent = math.ceil((if boss.maxHp > 0 then boss.hp / boss.maxHp else 0) * 100)
	UiKit.setBar(bar, boss.hp, boss.maxHp, string.format("%d%%", percent))
end

function HudController.start()
	if started then
		return
	end
	started = true

	build()

	MatchStore.onMatchState:Connect(renderMatch)
	MatchStore.onBossState:Connect(renderBoss)
end

return HudController
