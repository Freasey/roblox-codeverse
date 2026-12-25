--!strict
-- CoreTurretService.luau — empat turet yang menempel di Core.
--
-- BEDANYA DENGAN TURET TOKO MATCH, yang dulu dibeli dengan cash. Yang itu
-- dibeli 250 koin, berdiri di lantai arena 26 stud dari Core, hilang saat
-- efek match dibersihkan, dan angkanya tetap sepanjang match. Yang di sini
-- gratis, menempel di Core sejak server naik, tidak pernah dibongkar, dan
-- damage serta kecepatan tembaknya naik tiap wave (`Modules/CoreTurrets`).
--
-- Keduanya sengaja TIDAK disatukan jadi satu sistem. Mereka kebetulan
-- berbentuk sama, tapi yang satu barang dagangan dan yang satu bagian dari
-- Core; menyatukannya berarti tiap penyetelan harga turet toko ikut menggeser
-- pertahanan dasar yang sudah dihitung terhadap HP musuh.
--
-- KENAPA EMPAT DAN KENAPA DI SUDUT. Musuh datang dari tiga lane menuju satu
-- Core, lalu berhenti di cincin radius 10-14 di sekelilingnya
-- (`Balance.BASE_RING_*`). Satu turet di satu sisi akan punya sisi buta
-- permanen; empat di empat sudut berarti tidak ada arah datang yang tidak
-- dijawab, tanpa perlu satu pun dari mereka bisa berputar penuh melewati Core.

local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Balance = require(Shared.Modules.Balance)
local CoreTurrets = require(Shared.Modules.CoreTurrets)

local EnemyService = require(script.Parent.EnemyService)
local MatchService = require(script.Parent.MatchService)

local CoreTurretService = {}

type Turret = {
	-- Kepala dipisah dari model karena DIA yang berputar mengikuti sasaran.
	-- Laras dan lensa dilas padanya, jadi ikut berputar tanpa diurus di sini.
	head: BasePart,
	-- Ujung laras, dipakai sebagai titik asal garis tembak. Disimpan sebagai
	-- Part, bukan Vector3: dia ikut berputar bersama kepala, jadi posisinya
	-- berubah tiap tembakan.
	muzzle: BasePart,
	-- Posisi pangkal turet. Dicatat sekali: turet tidak pernah pindah, dan
	-- membaca `.Position` tiap frame untuk mengukur jarak ke 40 musuh
	-- menyentuh properti Instance ribuan kali per detik tanpa alasan.
	position: Vector3,
	nextShotAt: number,
}

local turrets: { Turret } = {}
local loopThread: thread? = nil
local effects: Folder? = nil

local STEEL = Color3.fromRGB(44, 52, 64)
local SHELL = Color3.fromRGB(58, 68, 82)
local GLOW = Color3.fromRGB(120, 230, 210)

local function piece(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	-- Tidak ikut tabrakan dan tidak bisa di-raycast: turet berdiri tepat di
	-- jalur yang dilewati musuh dan di dalam kerucut uji kena pemain. Satu
	-- saja dari tiga properti ini lupa dimatikan, dan turet akan menyerap
	-- pukulan yang dimaksudkan untuk musuh di belakangnya.
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildOne(parent: Instance, index: number, at: Vector3): Turret
	local model = Instance.new("Model")
	model.Name = string.format("CoreTurret%d", index)
	model.Parent = parent

	piece(
		model,
		"Mount",
		Vector3.new(2.6, 0.5, 2.6),
		CFrame.new(at),
		STEEL,
		Enum.Material.DiamondPlate
	)

	local head = piece(
		model,
		"Head",
		Vector3.new(1.8, 1.3, 2.2),
		CFrame.new(at + Vector3.new(0, 1.1, 0)),
		SHELL,
		Enum.Material.Metal
	)

	-- Laras dan lensa DILAS ke kepala, bukan di-anchor sendiri. Tanpa las,
	-- memutar kepala meninggalkan larasnya diam menghadap arah lama -- bug
	-- yang pernah hidup lama di turet toko karena tidak pernah error.
	local muzzle: BasePart? = nil
	for _, spec in
		{
			{
				name = "Barrel",
				size = Vector3.new(0.34, 0.34, 1.9),
				at = Vector3.new(0, 0, -1.5),
				color = STEEL,
				material = Enum.Material.Metal,
			},
			{
				name = "Lens",
				size = Vector3.new(0.6, 0.6, 0.25),
				at = Vector3.new(0, 0.42, -1.2),
				color = GLOW,
				material = Enum.Material.Neon,
			},
		}
	do
		local p = piece(
			model,
			spec.name,
			spec.size,
			head.CFrame * CFrame.new(spec.at),
			spec.color,
			spec.material
		)
		p.Anchored = false
		p.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = p
		weld.Parent = p
		if spec.name == "Barrel" then
			muzzle = p
		end
	end

	model.PrimaryPart = head

	return {
		head = head :: BasePart,
		-- `or head` cuma penenang type checker: larasnya selalu terbentuk di
		-- loop di atas. Kalau suatu hari tidak, garis tembaknya keluar dari
		-- tengah kepala -- jelek, bukan rusak.
		muzzle = (muzzle or head) :: BasePart,
		position = at,
		nextShotAt = 0,
	}
end

local function getEffectsFolder(parent: Instance): Folder
	local existing = effects
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local made = Instance.new("Folder")
	made.Name = "CoreTurretShots"
	made.Parent = parent
	effects = made
	return made
end

-- Garis tembak yang hidup sekejap. Turet tanpa ini cuma berputar diam, dan
-- pemain yang sedang sibuk di lane lain tidak punya cara tahu Core-nya sedang
-- dibantu -- yang justru seluruh alasan turet ini dipasang.
local function drawShot(turret: Turret, target: Vector3)
	local from = turret.muzzle.Position
	local delta = target - from
	local distance = delta.Magnitude
	if distance < 0.1 then
		return
	end

	local folder = effects
	if folder == nil then
		return
	end

	local beam = Instance.new("Part")
	beam.Name = "Shot"
	beam.Size = Vector3.new(0.18, 0.18, distance)
	beam.CFrame = CFrame.lookAt(from + delta * 0.5, target)
	beam.Color = GLOW
	beam.Material = Enum.Material.Neon
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Transparency = 0.25
	beam.Parent = folder

	-- Dihapus lewat task.delay, bukan Debris: 0.07 detik lebih pendek daripada
	-- resolusi yang nyaman untuk Debris, dan yang dibuat di sini tidak pernah
	-- lebih dari satu per turet per tembakan.
	task.delay(0.07, function()
		beam:Destroy()
	end)
end

local function step()
	if #turrets == 0 then
		return
	end
	-- Di luar WaveActive tidak ada musuh yang sah untuk ditembak: saat
	-- Intermission musuh sudah dibersihkan MatchService, dan saat Warmup
	-- belum ada satu pun.
	if MatchService.getState() ~= "WaveActive" then
		return
	end

	local stats = CoreTurrets.statsFor(MatchService.getWave())
	local now = os.clock()

	for _, turret in turrets do
		if now < turret.nextShotAt then
			continue
		end

		-- Musuh terdekat dalam jangkauan, dihitung ulang tiap tembakan dan
		-- tidak pernah disimpan. Target yang disimpan bisa sudah mati, dan
		-- referensi ke musuh yang sudah dihapus adalah cara paling mudah
		-- membuat turet berhenti menembak selamanya.
		--
		-- Pemindaian ini ada DI BAWAH penjaga cooldown di atas, bukan di
		-- atasnya: dengan begitu 40 musuh cuma diukur jaraknya saat turet
		-- benar-benar siap menembak, bukan 60 kali per detik per pucuk.
		local bestId: number? = nil
		local bestPosition: Vector3? = nil
		local bestDistance = Balance.CORE_TURRET_RANGE
		for id, enemy in EnemyService.getAll() do
			if enemy.dead then
				continue
			end
			local distance = (enemy.position - turret.position).Magnitude
			if distance <= bestDistance then
				bestDistance = distance
				bestId = id
				bestPosition = enemy.position
			end
		end

		if bestId == nil then
			continue
		end

		turret.nextShotAt = now + stats.interval
		-- `by` nil: turet tidak dikaitkan ke pemain mana pun, jadi koin dari
		-- musuh yang dibunuhnya masuk kolam tim seperti koin lainnya.
		EnemyService.damage(bestId, stats.damage, nil)

		local target = bestPosition
		if target ~= nil then
			-- Sasaran diratakan ke ketinggian kepala supaya laras tidak
			-- menunduk ke lantai saat menembak musuh yang pusatnya lebih
			-- rendah.
			local headPosition = turret.head.Position
			turret.head.CFrame =
				CFrame.lookAt(headPosition, Vector3.new(target.X, headPosition.Y, target.Z))
			drawShot(turret, Vector3.new(target.X, headPosition.Y, target.Z))
		end
	end
end

-- Dipanggil dari init.server.luau dengan Core yang sudah terbangun. Arena
-- tidak dibaca sendiri di sini supaya service ini tidak ikut bergantung ke
-- MapService -- pola yang sama dengan `CoreService.bindVisual`.
function CoreTurretService.build(coreModel: Model, corePart: BasePart)
	if #turrets > 0 then
		return
	end

	-- Sudut diukur DARI Core, bukan ditulis sebagai angka tetap. Core sekarang
	-- 7x9x7 dengan cangkang 9.5 dan empat pilar penyangga di offset 6, jadi
	-- 3.5 + 2.5 = 6 mendaratkan turet tepat di atas pilar -- menempel di Core,
	-- di luar cangkangnya, dan tidak menutupi neonnya. Kalau suatu hari Core
	-- dibuat lebih besar, turetnya ikut melebar sendiri alih-alih tenggelam
	-- di dalamnya.
	local reach = math.max(corePart.Size.X, corePart.Size.Z) / 2 + 2.5
	-- Setengah tinggi Core ke bawah, lalu naik sedikit: itu ketinggian ujung
	-- pilar. Turet di puncak Core akan menembak melewati kepala musuh yang
	-- berdiri di cincin base.
	local y = corePart.Position.Y - corePart.Size.Y / 2 + 0.5

	local corners = {
		Vector3.new(reach, 0, reach),
		Vector3.new(-reach, 0, reach),
		Vector3.new(-reach, 0, -reach),
		Vector3.new(reach, 0, -reach),
	}

	getEffectsFolder(coreModel)

	for index = 1, math.min(Balance.CORE_TURRET_COUNT, #corners) do
		local offset = corners[index]
		local at = Vector3.new(corePart.Position.X + offset.X, y, corePart.Position.Z + offset.Z)
		table.insert(turrets, buildOne(coreModel, index, at))
	end
end

function CoreTurretService.start()
	if loopThread ~= nil then
		return
	end
	loopThread = task.spawn(function()
		while true do
			RunService.Heartbeat:Wait()
			step()
		end
	end)
end

function CoreTurretService.stop()
	local thread = loopThread
	if thread ~= nil then
		task.cancel(thread)
		loopThread = nil
	end
end

-- Dipakai tes manual di Studio (docs/TEST_CASES.md) untuk memastikan empat
-- pucuknya benar-benar terbentuk.
function CoreTurretService.count(): number
	return #turrets
end

return CoreTurretService
