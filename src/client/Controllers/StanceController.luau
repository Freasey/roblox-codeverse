--!strict
-- StanceController.luau: tombol gerak (Soal 4).
--
-- Yang dikirim ke server cuma NIAT, dan cuma SAAT BERUBAH. Bukan tiap frame:
-- niat pemain berubah beberapa kali per detik di keadaan paling ramai
-- sekalipun, sementara mengirimnya tiap frame berarti 60 panggilan remote per
-- detik untuk mengatakan hal yang sama berulang-ulang, dan itu akan menabrak
-- rate limit server sendiri.
--
-- Satu pengiriman ulang berkala tetap ada (`REFRESH_INTERVAL`), sebagai jaring
-- pengaman kalau satu paket niat hilang. Tanpa itu, satu paket "sprint" yang
-- hilang akan meninggalkan pemain jongkok sampai dia menekan tombol lain.
--
-- FILE INI TIDAK MENGGAMBAR APA PUN LAGI DI LAYAR BAWAH.
--
-- Dulu dia memiliki panel stamina dan baris petunjuk tombol, dan keduanya
-- memilih sendiri jaraknya dari tepi bawah -- sama seperti kartu kemampuan di
-- `AbilityBarController`, yang juga memilih sendiri. Dua yang memilih sendiri
-- tanpa saling kenal akhirnya bertindihan, dan memang bertindihan. Seluruh
-- tumpukan bawah sekarang milik satu file, `AbilityBarController`, termasuk
-- bar stamina dan strip tombol gerakan.
--
-- Yang tersisa di sini: membaca tombol dan mengirim niat. Tombol sentuh tetap
-- di sini karena dia alat MASUKAN, bukan tampilan keadaan.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MoveRules = require(ReplicatedStorage.Shared.Modules.MoveRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local StanceController = {}

local localPlayer = Players.LocalPlayer
local started = false

local REFRESH_INTERVAL = 0.5

local crouchOn = false
local lastSent = ""
local lastSentAt = 0

local function send(intent: string, force: boolean)
	local now = os.clock()
	if not force and intent == lastSent and now - lastSentAt < REFRESH_INTERVAL then
		return
	end
	lastSent = intent
	lastSentAt = now
	Remotes.Events.MoveIntent:FireServer(intent)
end

-- Niat yang berlaku sekarang. Tinggal dua, sejak berlari jadi sikap bawaan
-- yang gratis dan Shift dicabut: jongkok kalau saklarnya menyala, kalau tidak
-- berlari.
local function currentIntent(): string
	if crouchOn then
		return "crouch"
	end
	return MoveRules.DEFAULT_STANCE
end

-- Tombol layar sentuh. Dibuat hanya kalau perangkatnya memang menyentuh dan
-- tidak punya keyboard: menampilkan tombol di PC akan menutupi arena tanpa
-- guna, dan pemain PC sudah punya C dan Q.
local function buildTouchButtons()
	if not UserInputService.TouchEnabled or UserInputService.KeyboardEnabled then
		return
	end

	local gui = UiKit.screenGui("StanceTouch", 5)
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	local crouch = UiKit.button(
		gui,
		"Crouch",
		UDim2.new(1, -190, 1, -138),
		UDim2.fromOffset(84, 44),
		"JONGKOK"
	)
	crouch.MouseButton1Click:Connect(function()
		crouchOn = not crouchOn
		send(currentIntent(), true)
	end)

	local dash =
		UiKit.button(gui, "Dash", UDim2.new(1, -190, 1, -86), UDim2.fromOffset(84, 44), "DASH")
	dash.MouseButton1Click:Connect(function()
		Remotes.Events.MoveIntent:FireServer("dash")
	end)
end

function StanceController.start()
	if started then
		return
	end
	started = true

	buildTouchButtons()

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl then
			crouchOn = not crouchOn
			send(currentIntent(), true)
		elseif input.KeyCode == Enum.KeyCode.Q then
			Remotes.Events.MoveIntent:FireServer("dash")
		end
	end)

	-- Jongkok dimatikan saat karakter baru lahir, menyesuaikan reset yang sudah
	-- dilakukan MovementService di sisi server. Kalau cuma server yang mereset,
	-- saklar di client tetap menyala dan pemain yang respawn akan mengira
	-- jongkoknya macet.
	localPlayer.CharacterAdded:Connect(function()
		crouchOn = false
		send(MoveRules.DEFAULT_STANCE, true)
	end)

	-- Niat dikirim tiap frame, tapi `send` sendiri yang menyaring: dia cuma
	-- benar-benar memanggil remote saat niatnya berubah, atau sekali tiap
	-- `REFRESH_INTERVAL` sebagai jaring pengaman.
	RunService.RenderStepped:Connect(function()
		send(currentIntent(), false)
	end)
end

return StanceController
