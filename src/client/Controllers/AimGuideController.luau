--!strict
-- AimGuideController.luau — garis bidik lemparan.
--
-- Selama memegang senjata yang serangan ringannya melambung (keluarga Granat),
-- pemain melihat lintasan bomnya sebagai titik-titik dan lingkaran seluas
-- ledakan di tempat jatuhnya. Lingkarannya memakai radius serangan ringan,
-- dan radius serangan jarak jauh selama klik kanan ditahan.
--
-- Hanya di client pemiliknya, dan murni gambar: server menghitung lintasannya
-- sendiri dengan rumus yang sama (`Lob.plan`). Musuh yang menghadang bisa
-- membuat bomnya meledak sebelum titik yang ditunjuk; garisnya tidak meramal
-- itu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage.Shared.Modules
local Abilities = require(Modules.Abilities)
local Lob = require(Modules.Lob)
local WeaponVisuals = require(Modules.WeaponVisuals)
local MatchStore = require(script.Parent.MatchStore)

local AimGuideController = {}

local DOTS = 18
local DOT_SIZE = 0.35
local FALLBACK_TINT = Color3.fromRGB(120, 220, 255)

local localPlayer = Players.LocalPlayer
local started = false
local folder: Folder? = nil
local dots: { BasePart } = {}
local ring: BasePart? = nil

local function makePart(name: string, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	-- Tanpa `CanQuery = false`, kamera akan menganggap titik-titik ini tembok.
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Parent = parent
	return part
end

local function build(): Folder
	local container = Instance.new("Folder")
	container.Name = "AimGuide"

	dots = {}
	for index = 1, DOTS do
		local dot = makePart("Dot", Vector3.one * DOT_SIZE, container)
		dot.Shape = Enum.PartType.Ball
		dot.Transparency = 0.25
		dots[index] = dot
	end

	local disc = makePart("Blast", Vector3.new(0.2, 1, 1), container)
	disc.Shape = Enum.PartType.Cylinder
	disc.Transparency = 0.75
	ring = disc

	return container
end

local function tintOf(weaponId: string): Color3
	local visual = WeaponVisuals.get(weaponId)
	if visual ~= nil then
		for _, piece in visual.pieces do
			if piece.material == "Neon" then
				return piece.color
			end
		end
	end
	return FALLBACK_TINT
end

local function hide()
	if folder ~= nil then
		folder.Parent = nil
	end
end

local function step()
	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	if camera == nil or character == nil then
		hide()
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local weaponId = character:GetAttribute("Weapon")
	local form = MatchStore.getFormState()
	if
		humanoid == nil
		or humanoid.Health <= 0
		or root == nil
		or not root:IsA("BasePart")
		or type(weaponId) ~= "string"
		or (form ~= nil and form.pending)
	then
		hide()
		return
	end

	local light = Abilities.get(weaponId, "light")
	if light == nil or light.kind ~= "lob" then
		hide()
		return
	end
	local shown = light
	if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		local ranged = Abilities.get(weaponId, "ranged")
		if ranged ~= nil and ranged.kind == "lob" then
			shown = ranged
		end
	end

	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		hide()
		return
	end
	local unit = flat.Unit
	-- Sama dengan titik berangkat di server.
	local origin = root.Position + Vector3.new(0, 1, 0)
	local plan = Lob.plan(origin.X, origin.Z, look.X, look.Y, look.Z)

	local container = folder or build()
	folder = container
	container.Parent = camera

	local tint = tintOf(weaponId)
	for index, dot in dots do
		local along = plan.reach * index / DOTS
		dot.Position = origin + unit * along + Vector3.new(0, Lob.rise(plan, along), 0)
		dot.Color = tint
	end

	local disc = ring
	if disc ~= nil then
		local diameter = (shown.blastRadius or 6) * 2
		local ground = origin + unit * plan.reach
		-- Lingkarannya selalu di tanah, juga saat bomnya terpotong dinding.
		local floorY = origin.Y + Lob.rise(plan, plan.total)
		disc.Size = Vector3.new(0.2, diameter, diameter)
		disc.CFrame = CFrame.new(ground.X, floorY + 0.15, ground.Z)
			* CFrame.Angles(0, 0, math.rad(90))
		disc.Color = tint
	end
end

function AimGuideController.start()
	if started then
		return
	end
	started = true
	-- Sesudah kamera bergerak, supaya garisnya tidak tertinggal satu frame.
	RunService:BindToRenderStep("AimGuide", Enum.RenderPriority.Camera.Value + 1, step)
end

return AimGuideController
