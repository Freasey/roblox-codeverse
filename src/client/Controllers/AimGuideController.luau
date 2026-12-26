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
--
-- TEMPAT JATUH DICARI DENGAN RAYCAST, BUKAN DIHITUNG
--
-- Rumus lintasannya tidak tahu apa-apa soal lantai: dia cuma tahu berangkat
-- setinggi tangan dan mendarat setinggi kaki pelempar. Itu benar selama
-- pelempar berdiri di tanah datar, dan salah setiap kali dia melompat atau
-- berdiri di atas panggung -- lingkarannya lalu melayang di udara setinggi
-- kakinya sendiri, padahal bomnya jatuh sampai lantai di bawah.
--
-- Jadi garis ini menyusuri lintasannya ruas demi ruas dan berhenti di benda
-- pertama yang kena, persis seperti yang dilakukan server.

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

-- Sejauh apa lintasannya masih ditelusuri setelah melewati titik mendarat
-- di tanah datar. Yang dilempar dari atas panggung tinggi perlu jatuh lebih
-- jauh daripada jarak lemparnya sendiri sebelum menemukan lantai.
local EXTRA_FALL = 180

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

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

	-- Lintasannya ditelusuri sampai benda pertama yang kena. Karakter pemain
	-- dikecualikan, kalau tidak ruas pertama selalu berhenti di badan sendiri.
	local ignore: { Instance } = { container }
	for _, player in Players:GetPlayers() do
		local other = player.Character
		if other ~= nil then
			table.insert(ignore, other)
		end
	end
	rayParams.FilterDescendantsInstances = ignore

	local function at(along: number): Vector3
		return origin + unit * along + Vector3.new(0, Lob.rise(plan, along), 0)
	end

	local spacing = plan.reach / DOTS
	if spacing < 0.1 then
		spacing = 0.1
	end
	local limit = plan.reach + EXTRA_FALL

	local landing = at(limit)
	local stopAt = limit
	local previous = origin
	local along = spacing
	while along <= limit do
		local point = at(along)
		local segment = point - previous
		if segment.Magnitude > 1e-3 then
			local result = Workspace:Raycast(previous, segment, rayParams)
			if result ~= nil then
				landing = result.Position
				stopAt = along - spacing + (result.Position - previous).Magnitude
				break
			end
		end
		previous = point
		along += spacing
	end

	-- Titik-titiknya dibagi rata sampai tempat jatuh, bukan sampai ujung
	-- lintasan: garis yang menembus lantai lalu muncul lagi di baliknya
	-- menunjuk tempat yang tidak akan pernah kena.
	for index, dot in dots do
		dot.Position = at(stopAt * index / DOTS)
		dot.Color = tint
	end

	local disc = ring
	if disc ~= nil then
		local diameter = (shown.blastRadius or 6) * 2
		disc.Size = Vector3.new(0.2, diameter, diameter)
		disc.CFrame = CFrame.new(landing.X, landing.Y + 0.15, landing.Z)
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
