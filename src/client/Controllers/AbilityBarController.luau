--!strict
-- AbilityBarController.luau — empat kotak kemampuan di bawah layar.
--
-- KENAPA INI BUKAN PEKERJAAN "NANTI"
--
-- Empat tombol dengan empat cooldown yang tidak terlihat akan terasa seperti
-- tombol yang kadang tidak berfungsi. Pemain tidak akan menyimpulkan "masih
-- cooldown" -- dia akan menyimpulkan "kontrolnya tidak enak", dan itu
-- kesimpulan yang tidak bisa ditarik kembali dengan menjelaskan.
--
-- Jadi bar ini bagian dari pekerjaan kemampuan, bukan tambahan sesudahnya.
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

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local Remotes = require(Shared.Remotes)
local UiKit = require(script.Parent.Parent.Common.UiKit)

local MatchStore = require(script.Parent.MatchStore)

local AbilityBarController = {}

local started = false

local SLOT_WIDTH = 132
local SLOT_HEIGHT = 56
local SLOT_GAP = 8
local BOTTOM_MARGIN = 92

-- Tombol apa yang ditekan untuk tiap slot. Ditulis di satu tempat supaya
-- label di layar tidak pernah bisa berbeda dengan yang dibaca InputController.
local KEYS: { [string]: string } = {
	light = "Klik",
	heavy = "Tahan",
	ranged = "Klik kanan",
	support = "F",
}

type Slot = {
	frame: Frame,
	title: TextLabel,
	hint: TextLabel,
	cover: Frame,
	timer: TextLabel,
	readyAt: number,
	cooldown: number,
}

local gui: ScreenGui? = nil
local slots: { [string]: Slot } = {}
local shownWeaponId: string? = nil

-- Senjata yang kemampuannya sedang digambar bar ini.
--
-- `weaponId` datang dari server dan sudah berisi jawaban yang benar: bentuk
-- yang terkunci, atau pangkal keluarga yang dibawa pemain dari lobby.
--
-- Dulu yang dibaca cuma `formId`, dan `formId` masih nil sampai wave 5. Jadi
-- selama empat wave pertama SEMUA orang jatuh ke `weapon_starter`: pemain
-- Granat melihat empat kemampuan Wrench di layarnya, sementara server
-- menjalankan kemampuan Granat yang benar. Tombolnya betul, namanya bohong --
-- dan tidak ada error di mana pun karena kedua senjata sama-sama ada.
local function currentWeaponId(): string
	local state = MatchStore.getFormState()
	if state == nil then
		return "weapon_starter"
	end
	return state.weaponId or state.formId or "weapon_starter"
end

local function build()
	if gui ~= nil then
		return
	end

	local screen = UiKit.screenGui("AbilityBar", 6)
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen

	local total = #Abilities.SLOTS * SLOT_WIDTH + (#Abilities.SLOTS - 1) * SLOT_GAP
	for index, slotName in Abilities.SLOTS do
		local x = -total // 2 + (index - 1) * (SLOT_WIDTH + SLOT_GAP)

		local frame = UiKit.panel(
			screen,
			slotName,
			UDim2.new(0.5, x, 1, -BOTTOM_MARGIN),
			UDim2.fromOffset(SLOT_WIDTH, SLOT_HEIGHT)
		)

		local title = UiKit.label(
			frame,
			"Title",
			UDim2.fromOffset(8, 4),
			UDim2.fromOffset(SLOT_WIDTH - 16, 20),
			""
		)
		title.TextSize = 15

		local hint = UiKit.label(
			frame,
			"Key",
			UDim2.fromOffset(8, 26),
			UDim2.fromOffset(SLOT_WIDTH - 16, 18),
			KEYS[slotName] or ""
		)
		hint.TextSize = 13
		hint.TextColor3 = UiKit.COLOR_MUTED

		-- Tirai gelap yang menutupi kotak selama cooldown, menyusut dari atas
		-- ke bawah. Tingginya yang berubah, bukan warnanya: perubahan bentuk
		-- terbaca di sudut mata, perubahan warna tidak.
		local cover = Instance.new("Frame")
		cover.Name = "Cover"
		cover.BackgroundColor3 = Color3.fromRGB(10, 11, 15)
		cover.BackgroundTransparency = 0.35
		cover.BorderSizePixel = 0
		cover.AnchorPoint = Vector2.new(0, 1)
		cover.Position = UDim2.fromScale(0, 1)
		cover.Size = UDim2.fromScale(1, 0)
		cover.ZIndex = 5
		cover.Parent = frame

		local timer = UiKit.label(frame, "Timer", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), "")
		timer.TextSize = 20
		timer.TextXAlignment = Enum.TextXAlignment.Center
		timer.ZIndex = 6

		slots[slotName] = {
			frame = frame,
			title = title,
			hint = hint,
			cover = cover,
			timer = timer,
			readyAt = 0,
			cooldown = 0,
		}
	end
end

-- Nama dan keterangan tiap slot diperbarui saat bentuk senjata berganti.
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

local function tick()
	local now = os.clock()
	for _, slot in slots do
		local remaining = slot.readyAt - now
		if remaining <= 0 then
			if slot.cover.Size.Y.Scale ~= 0 then
				slot.cover.Size = UDim2.fromScale(1, 0)
				slot.timer.Text = ""
			end
			continue
		end
		local ratio = if slot.cooldown > 0 then remaining / slot.cooldown else 0
		slot.cover.Size = UDim2.fromScale(1, math.clamp(ratio, 0, 1))
		slot.timer.Text = string.format("%.1f", remaining)
	end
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
