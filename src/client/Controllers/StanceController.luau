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

local Device = require(script.Parent.Parent.Common.Device)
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
--
-- TEMPATNYA DIHITUNG, BUKAN DIKIRA-KIRA.
--
-- Di layar ponsel ada tiga hal lain yang sudah memakai sudut kanan bawah, dan
-- dua di antaranya bukan milik kita:
--
--   1. tombol lompat bawaan Roblox, menempel di pojok kanan bawah, kira-kira
--      selebar dan setinggi 90 piksel;
--   2. tumpukan HUD bawah (`AbilityBarController`) yang di layar sentuh
--      kartunya SENDIRI jadi tombol serangan, setinggi 176 piksel dari batas
--      bawahnya;
--   3. stik gerak bawaan Roblox di pojok kiri bawah.
--
-- Dua tombol ini duduk DI ATAS semuanya: angka 246 dan 298 di bawah adalah
-- tinggi tumpukan itu (176) ditambah jarak bawahnya (16) ditambah jarak aman,
-- lalu tombolnya ditumpuk ke atas dari sana. Yang diambil cuma tepi kanan,
-- setinggi dua tombol, di ruang yang memang kosong.
local TOUCH_WIDTH = 88
local TOUCH_HEIGHT = 44
local DASH_BOTTOM = 246
local CROUCH_BOTTOM = DASH_BOTTOM + TOUCH_HEIGHT + 8

local function buildTouchButtons()
	if not Device.isTouchOnly() then
		return
	end

	local gui = UiKit.screenGui("StanceTouch", 5)
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	local crouch = UiKit.button(
		gui,
		"Crouch",
		UDim2.new(1, -(TOUCH_WIDTH + 12), 1, -CROUCH_BOTTOM),
		UDim2.fromOffset(TOUCH_WIDTH, TOUCH_HEIGHT),
		"JONGKOK"
	)
	crouch.MouseButton1Click:Connect(function()
		crouchOn = not crouchOn
		send(currentIntent(), true)
	end)

	local dash = UiKit.button(
		gui,
		"Dash",
		UDim2.new(1, -(TOUCH_WIDTH + 12), 1, -DASH_BOTTOM),
		UDim2.fromOffset(TOUCH_WIDTH, TOUCH_HEIGHT),
		"DASH"
	)
	dash.MouseButton1Click:Connect(function()
		Remotes.Events.MoveIntent:FireServer("dash")
	end)

	-- Angka-angka di atas ditulis untuk layar 1000 x 540. Di layar yang lebih
	-- pendek, 246 piksel dari bawah bukan lagi "di atas tumpukan HUD" melainkan
	-- lebih dari separuh tinggi layar: dua tombol ini melayang di tengah, jauh
	-- dari jempol yang memegang tepi bawah.
	--
	-- Keduanya diletakkan ulang, bukan dibungkus `UIScale` seperti tumpukan
	-- HUD. Jarak dari tepi bawah di sini BUKAN bagian dari tombolnya, dia
	-- jarak aman terhadap tombol lompat bawaan Roblox, dan `UIScale` akan
	-- mengecilkan tombolnya sambil menarik keduanya turun ke atas tombol
	-- lompat itu -- persis kesalahan yang mau dihindari.
	Device.bindHudScale(function(scale: number)
		local width = math.round(TOUCH_WIDTH * scale)
		local height = math.round(TOUCH_HEIGHT * scale)
		local dashBottom = math.round(DASH_BOTTOM * scale)
		local crouchBottom = dashBottom + height + 8

		dash.Size = UDim2.fromOffset(width, height)
		dash.Position = UDim2.new(1, -(width + 12), 1, -dashBottom)
		crouch.Size = UDim2.fromOffset(width, height)
		crouch.Position = UDim2.new(1, -(width + 12), 1, -crouchBottom)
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
