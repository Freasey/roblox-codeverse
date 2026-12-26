--!strict
-- FxController.luau: umpan balik visual pertempuran.
--
-- Tiga pekerjaan, semuanya SEPENUHNYA DI CLIENT dan tidak satu pun
-- memengaruhi gameplay:
--   1. memutar potongan musuh yang bertanda `spin` di EnemyVisuals
--   2. percikan dan angka damage saat musuh kena
--   3. guncangan kamera saat Core Server kehilangan HP
--
-- KENAPA EFEK TIDAK BOLEH DIBUAT SERVER
--
-- Percikan dan angka damage adalah benda yang umurnya setengah detik. Dibuat
-- server, tiap percikan jadi satu Instance yang direplikasi ke empat client
-- lalu dihapus, dan pada wave akhir, dengan empat pemain menembak 40 musuh,
-- itu ratusan Instance per detik yang lahir dan mati di jaringan hanya untuk
-- sesuatu yang tidak pernah memengaruhi keputusan siapa pun. Di client,
-- harganya nol bandwidth.
--
-- Konsekuensinya jujur: pemain A tidak melihat percikan di layar pemain B.
-- Itu tidak masalah, yang harus sama di semua layar adalah HP musuh, dan HP
-- memang datang dari server.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Poses = require(ReplicatedStorage.Shared.Modules.Poses)
local WeaponVisuals = require(ReplicatedStorage.Shared.Modules.WeaponVisuals)
local Settings = require(ReplicatedStorage.Shared.Modules.Settings)
local Balance = require(ReplicatedStorage.Shared.Modules.Balance)
local HitTest = require(ReplicatedStorage.Shared.Modules.HitTest)
local AudioPlayer = require(script.Parent.Parent.Common.AudioPlayer)
local CameraController = require(script.Parent.CameraController)
local ProfileStore = require(script.Parent.Parent.Common.ProfileStore)

local FxController = {}

local localPlayer = Players.LocalPlayer
local started = false

local SPARK_LIFETIME = 0.35
local NUMBER_LIFETIME = 0.8

-- Jarak maksimum efek masih digambar. Di luar ini percikannya cuma beberapa
-- piksel dan angkanya tidak terbaca, jadi yang tersisa hanyalah biayanya.
local FX_MAX_DISTANCE = 190

-- Batas efek per detik. Pemain yang menembak senjata tercepat ke kerumunan
-- bisa memicu puluhan EnemyHit per detik; tanpa batas, layar jadi penuh angka
-- dan yang hilang justru informasinya.
local MAX_FX_PER_SECOND = 14
local fxBudget = MAX_FX_PER_SECOND
local lastBudgetAt = 0

local spinJoints: { [Motor6D]: CFrame } = {}
local spinTime = 0

local function cameraPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	return camera.CFrame.Position
end

-- --------------------------------------------------------------------------
-- 1. Potongan musuh yang berputar
-- --------------------------------------------------------------------------

local function scanEnemies()
	local folder = Workspace:FindFirstChild("Enemies")
	if folder == nil then
		return
	end

	for _, model in folder:GetChildren() do
		local body = model:FindFirstChild("Body")
		if body ~= nil then
			for _, child in body:GetChildren() do
				if child:IsA("Motor6D") and not spinJoints[child] then
					-- C0 awal disimpan sekali. Alasannya sama persis dengan
					-- `baseC0` di CharacterAnimatorController: membacanya ulang
					-- setelah sendi diputar akan menjadikan putaran kemarin
					-- sebagai titik nol hari ini, dan potongannya terus
					-- terpelintir makin jauh.
					spinJoints[child] = child.C0
				end
			end
		end
	end
end

local function updateSpins(dt: number)
	spinTime += dt

	for motor, base in spinJoints do
		-- Motor6D yang musuhnya sudah mati ikut hilang dari DataModel. Dibuang
		-- dari tabel di sini, bukan lewat event: `Destroying` untuk ratusan
		-- sendi berarti ratusan sambungan yang harus dijaga, sementara
		-- pemeriksaan ini gratis karena tabelnya memang sudah diputari.
		if motor.Parent == nil then
			spinJoints[motor] = nil
		else
			local rate = motor:GetAttribute("Spin")
			if type(rate) == "number" then
				motor.C0 = base * CFrame.Angles(0, spinTime * rate * math.pi * 2, 0)
			end
		end
	end
end

-- --------------------------------------------------------------------------
-- 2. Percikan dan angka damage
-- --------------------------------------------------------------------------

-- Jatah efek per detik DIKALI pengaturan kualitas pemain. Yang dikurangi
-- pertama bukan jenis efeknya melainkan jumlahnya: pemain yang menurunkan
-- kualitas tetap melihat percikan dan angka damage di pukulan-pukulan
-- pentingnya, cuma tidak semuanya saat 40 musuh kena sekaligus.
--
-- Dihitung tiap kali jatahnya diisi ulang, bukan sekali saat start: pemain
-- bisa mengubah setelannya di lobby lalu masuk arena lagi tanpa client ini
-- dibuat ulang, dan jatah yang dihitung sekali akan memakai angka lama.
local function spendBudget(): boolean
	local now = os.clock()
	if now - lastBudgetAt >= 1 then
		lastBudgetAt = now
		local scale = Settings.effectScale(ProfileStore.getSettings())
		fxBudget = math.max(1, math.floor(MAX_FX_PER_SECOND * scale + 0.5))
	end
	if fxBudget <= 0 then
		return false
	end
	fxBudget -= 1
	return true
end

local function spawnSpark(position: Vector3, damage: number)
	local spark = Instance.new("Part")
	spark.Name = "HitSpark"
	spark.Shape = Enum.PartType.Ball
	-- Besarnya ikut damage, tapi akarnya, bukan damage mentah. Senjata boss
	-- bisa 20 kali lebih kuat dari senjata awal, dan percikan 20 kali lebih
	-- besar akan menutupi musuhnya sendiri.
	local scale = math.clamp(math.sqrt(math.max(damage, 1)) * 0.35, 0.6, 3)
	spark.Size = Vector3.new(scale, scale, scale)
	spark.Position = position
	spark.Color = Color3.fromRGB(255, 232, 170)
	spark.Material = Enum.Material.Neon
	spark.Anchored = true
	spark.CanCollide = false
	spark.CanQuery = false
	spark.CanTouch = false
	spark.CastShadow = false
	spark.Transparency = 0.15
	spark.Parent = Workspace

	Debris:AddItem(spark, SPARK_LIFETIME)
end

local function spawnDamageNumber(position: Vector3, damage: number)
	local anchor = Instance.new("Part")
	anchor.Name = "DamageAnchor"
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Position = position + Vector3.new(0, 2.4, 0)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = Workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(70, 22)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = FX_MAX_DISTANCE
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = Color3.fromRGB(255, 236, 170)
	label.TextStrokeTransparency = 0.4
	label.Text = tostring(math.floor(damage + 0.5))
	label.Parent = billboard

	Debris:AddItem(anchor, NUMBER_LIFETIME)

	-- Melayang naik sambil memudar. Dibuat dengan satu sambungan Heartbeat yang
	-- memutus dirinya sendiri, bukan dengan TweenService: anchor-nya sudah
	-- dijadwalkan dihapus Debris, dan Tween yang berjalan di atas Instance yang
	-- dihapus di tengah jalan menimbulkan peringatan di Output.
	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		if anchor.Parent == nil or elapsed >= NUMBER_LIFETIME then
			if connection ~= nil then
				connection:Disconnect()
			end
			return
		end
		local t = elapsed / NUMBER_LIFETIME
		anchor.Position = position + Vector3.new(0, 2.4 + t * 3.2, 0)
		label.TextTransparency = t
		label.TextStrokeTransparency = 0.4 + t * 0.6
	end)
end

local function onEnemyHit(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local position = (payload :: any).position
	local damage = (payload :: any).damage
	if typeof(position) ~= "Vector3" or type(damage) ~= "number" then
		return
	end
	if damage ~= damage or damage <= 0 then
		return
	end

	local eye = cameraPosition()
	if eye == nil or (eye - position).Magnitude > FX_MAX_DISTANCE then
		return
	end
	if not spendBudget() then
		return
	end

	spawnSpark(position, damage)
	spawnDamageNumber(position, damage)
	-- Suara dibunyikan DI SINI, bukan di controller audio tersendiri, karena
	-- di sinilah "musuh kena" sudah diketahui lengkap dengan posisinya, dan
	-- sudah lolos dua penjaga yang sama-sama berlaku untuk suara: terlalu jauh
	-- untuk dilihat berarti terlalu jauh untuk didengar, dan jatah efek per
	-- detik menahan puluhan pukulan di kerumunan jadi satu dua bunyi.
	AudioPlayer.play("enemy_hit", position)
end

-- --------------------------------------------------------------------------
-- 3. Tembakan: kilatan moncong dan jejak peluru
-- --------------------------------------------------------------------------
--
-- Dipicu oleh atribut `AttackSeq` yang sama dengan yang dipakai animator.
-- Tidak ada remote baru: kilatan dan jejak harus muncul tepat bersamaan dengan
-- ayunan lengannya, dan satu-satunya cara menjamin itu adalah memakai sumber
-- sinyal yang sama.
--
-- Arah tembakan dibaca dari ARAH TELAPAK TANGAN, bukan dari arah bidik pemain.
-- Arah bidik cuma ada di mesin pemiliknya, client ini tidak tahu ke mana
-- pemain lain membidik, dan server tidak menyiarkannya karena tidak ada
-- keputusan gameplay yang membutuhkannya. Tangan sudah mengikuti pose
-- menyerang, jadi arahnya cukup mendekati untuk sebuah jejak yang hidup 0,07
-- detik.

local TRACER_LIFETIME = 0.07
local FLASH_LIFETIME = 0.05

local function fadeOut(part: BasePart, lifetime: number, from: number)
	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		if part.Parent == nil or elapsed >= lifetime then
			if connection ~= nil then
				connection:Disconnect()
			end
			return
		end
		part.Transparency = from + (1 - from) * (elapsed / lifetime)
	end)
end

local function makeFx(name: string, size: Vector3, cf: CFrame, color: Color3): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = Workspace
	return part
end

local FLASH_WHITE = Color3.fromRGB(255, 226, 150)

-- Warna aksen senjatanya, dibaca dari potongan Neon pertama di
-- `WeaponVisuals`. Itu bukan kerapian: sejak 20 Desember 2026 warna aksen
-- adalah PENANDA PERAN -- oranye damage, biru speed, hijau bertahan -- jadi
-- kilatan yang memakai warna yang sama membuat peran rekan setim terbaca dari
-- tembakannya, bukan cuma dari senjatanya saat dia diam.
--
-- Bentuk dasar tidak punya potongan Neon sama sekali, dan untuk mereka
-- fungsi ini mengembalikan nil: kilatannya tetap putih hangat seperti dulu.
local function accentOf(weaponId: string?): Color3?
	if type(weaponId) ~= "string" then
		return nil
	end
	local visual = WeaponVisuals.get(weaponId)
	if visual == nil then
		return nil
	end
	for _, piece in visual.pieces do
		if piece.material == "Neon" then
			return piece.color
		end
	end
	return nil
end

local function spawnMuzzleFlash(origin: CFrame, scale: number, tint: Color3?)
	local size = 1.1 * scale
	local flash = makeFx("MuzzleFlash", Vector3.new(size, size, size), origin, tint or FLASH_WHITE)
	flash.Transparency = 0.1
	Debris:AddItem(flash, FLASH_LIFETIME + 0.02)
	fadeOut(flash, FLASH_LIFETIME, 0.1)

	local light = Instance.new("PointLight")
	light.Brightness = 4 * scale
	light.Range = 14 * scale
	light.Color = tint or Color3.fromRGB(255, 220, 150)
	light.Parent = flash
end

local function spawnTracer(origin: CFrame, length: number, thickness: number?, tint: Color3?)
	-- Satu Part panjang dan tipis, bukan proyektil yang benar-benar terbang.
	-- Peluru yang terbang perlu simulasi tiap frame dan akan tertinggal di
	-- belakang damage yang sudah diterapkan server seketika, pemain akan
	-- melihat musuh mati sebelum pelurunya sampai.
	local gauge = thickness or 0.14
	local tracer = makeFx(
		"Tracer",
		Vector3.new(gauge, gauge, length),
		origin * CFrame.new(0, 0, -length / 2),
		-- Ikut aksen senjatanya, dengan alasan yang sama seperti kilatan
		-- moncong: garis tembakan adalah bagian tembakan yang paling lama
		-- terlihat di layar, jadi kalau ada satu benda yang harus membawa warna
		-- peran, dia yang paling berhak. Putih kebiruan tinggal jadi cadangan
		-- untuk senjata yang tidak punya aksen, yaitu ketiga bentuk dasar.
		tint or Color3.fromRGB(180, 235, 255)
	)
	tracer.Transparency = 0.25
	Debris:AddItem(tracer, TRACER_LIFETIME + 0.02)
	fadeOut(tracer, TRACER_LIFETIME, 0.25)
end

-- Pelontar tidak menembakkan peluru, jadi dia tidak boleh menggambar garis
-- lurus sepanjang 70 stud. Yang digambar di sini gumpalan pendek di moncong
-- plus cincin tekanan yang melebar -- dua hal yang bilang "sesuatu yang berat
-- baru saja keluar pelan" dan bukan "sesuatu yang cepat baru saja lewat".
--
-- Tanpa ini keempat pelontar memakai tracer senapan, dan granat yang
-- melengkung pelan ke udara didahului garis lurus yang sampai ke seberang
-- arena seketika. Dua-duanya terlihat, dan yang satu membantah yang lain.
local function spawnLaunchBloom(origin: CFrame, power: number, tint: Color3?)
	local bloom = makeFx(
		"LaunchBloom",
		Vector3.new(1.5 * power, 1.5 * power, 1.9 * power),
		origin * CFrame.new(0, 0, -0.6 * power),
		tint or FLASH_WHITE
	)
	bloom.Transparency = 0.25
	Debris:AddItem(bloom, 0.2)
	fadeOut(bloom, 0.18, 0.25)

	local light = Instance.new("PointLight")
	light.Brightness = 3 * power
	light.Range = 16 * power
	light.Color = tint or FLASH_WHITE
	light.Parent = bloom

	-- Cincin tekanan: pipih, tegak lurus moncong, hidup lebih lama daripada
	-- kilatannya. Dia yang memberi kesan dorongan, bukan letupan.
	local ring = makeFx(
		"LaunchRing",
		Vector3.new(2.6 * power, 2.6 * power, 0.18),
		origin * CFrame.new(0, 0, -0.3),
		tint or FLASH_WHITE
	)
	ring.Transparency = 0.55
	Debris:AddItem(ring, 0.3)
	fadeOut(ring, 0.26, 0.55)
end

-- Memasang perangkat: tidak ada kilatan sama sekali, dan itu disengaja.
-- Kilatan berarti sesuatu keluar dengan cepat; yang terjadi di sini justru
-- sebaliknya. Yang digambar tanda di TANAH, karena di situlah benda itu akan
-- tinggal, dan karena tanda di tanah adalah satu-satunya efek di game ini yang
-- bisa dilihat rekan setim sesudah animasinya selesai.
local function spawnDeployMark(origin: CFrame, tint: Color3?)
	local ground = origin * CFrame.new(0, 0, -2.2)
	local mark = makeFx(
		"DeployMark",
		Vector3.new(3.4, 0.12, 3.4),
		CFrame.new(ground.Position.X, ground.Position.Y - 2.2, ground.Position.Z),
		tint or Color3.fromRGB(120, 235, 180)
	)
	mark.Transparency = 0.5
	Debris:AddItem(mark, 0.75)
	fadeOut(mark, 0.7, 0.5)
end

-- Tembakan besar: bola yang membesar di moncong selama 0.3 detik, baru
-- kilatannya. Ini satu-satunya efek di berkas ini yang MENGIKUTI tangan tiap
-- frame, dan itu terpaksa: setengah detik cukup lama untuk pemain berbalik,
-- dan bola yang menggantung diam di udara sementara senjatanya sudah pindah
-- terbaca sebagai benda yang ditinggalkan.
--
-- Lama isiannya datang dari server lewat atribut `AttackWindup`, bukan dari
-- angka tetap di sini, karena DUA kemampuan memakai gerakan ini dengan windup
-- yang berbeda: Traceroute 0.3 detik dan Payload 0.5 detik. Angka tetap berarti
-- salah satunya selalu meleset, dan melesetnya ke arah yang paling buruk --
-- kilatan yang mendahului damage terbaca sebagai tembakan yang tidak kena.
--
-- Nilai di bawah cuma cadangan untuk karakter yang atributnya belum sempat
-- ter-replikasi, dan sengaja disamakan dengan windup terkecil di antara
-- keduanya: kalau harus meleset, lebih baik kilatannya terlambat daripada
-- mendahului, karena mata memaafkan akibat yang telat tapi tidak memaafkan
-- akibat yang datang sebelum sebabnya.
local CHARGE_SECONDS = 0.3

local function spawnChargedShot(
	hand: BasePart,
	muzzle: Vector3,
	tint: Color3?,
	mine: boolean,
	seconds: number?
)
	local charge = if seconds ~= nil and seconds > 0 then seconds else CHARGE_SECONDS
	local orb = makeFx(
		"ChargeOrb",
		Vector3.new(0.3, 0.3, 0.3),
		hand.CFrame * CFrame.new(muzzle),
		tint or FLASH_WHITE
	)
	orb.Transparency = 0.35

	local light = Instance.new("PointLight")
	light.Brightness = 1
	light.Range = 8
	light.Color = tint or FLASH_WHITE
	light.Parent = orb

	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		-- Tangan bisa hilang di tengah isian: pemain mati, atau karakternya
		-- diganti. Dua-duanya harus memutus sambungan, bukan melempar error
		-- tiap frame sampai akhir match.
		if hand.Parent == nil or orb.Parent == nil then
			if connection ~= nil then
				connection:Disconnect()
			end
			orb:Destroy()
			return
		end

		local ratio = math.clamp(elapsed / charge, 0, 1)
		local origin = hand.CFrame * CFrame.new(muzzle)
		orb.CFrame = origin
		local size = 0.3 + 0.75 * ratio * ratio
		orb.Size = Vector3.new(size, size, size)
		orb.Transparency = 0.35 - 0.3 * ratio
		light.Brightness = 1 + 4 * ratio

		if ratio >= 1 then
			if connection ~= nil then
				connection:Disconnect()
			end
			orb:Destroy()
			spawnMuzzleFlash(origin, 2, tint)
			if mine then
				CameraController.shake(0.16)
			end
		end
	end)
end

-- Tembakan yang mengenai banyak musuh sekaligus menggambar satu garis per
-- arah, bukan satu garis lurus. Dipakai dua kemampuan dengan bentuk sasaran
-- yang berbeda, dan `spread` yang membedakannya: setengah kerucut untuk
-- Broadcast, lingkaran penuh untuk Rainbow Table.
--
-- Jumlahnya sengaja lebih sedikit daripada jumlah sasaran maksimal (enam dan
-- sepuluh). Satu garis per musuh terdengar benar tapi terlihat seperti kipas
-- padat tanpa celah, dan yang hilang justru kesan arah.
local function spawnFanTracers(
	origin: CFrame,
	count: number,
	spread: number,
	length: number,
	tint: Color3?
)
	for index = 0, count - 1 do
		-- count-1 di penyebut, jadi garis pertama dan terakhir jatuh tepat di
		-- kedua tepi kerucut; untuk lingkaran penuh keduanya berimpit.
		local ratio = if count > 1 then index / (count - 1) else 0.5
		local yaw = (ratio - 0.5) * spread
		local line = makeFx(
			"FanTracer",
			Vector3.new(0.12, 0.12, length),
			origin * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, -length / 2),
			tint or Color3.fromRGB(180, 235, 255)
		)
		line.Transparency = 0.3
		Debris:AddItem(line, TRACER_LIFETIME + 0.06)
		fadeOut(line, TRACER_LIFETIME + 0.04, 0.3)
	end
end

local function spawnSwingArc(origin: CFrame)
	-- Jarak dekat tidak punya peluru. Yang digambar busur tipis di depan
	-- pemain: tiga potong pendek dengan sudut berbeda, memudar bersamaan.
	for index = -1, 1 do
		local arc = makeFx(
			"SwingArc",
			Vector3.new(0.18, 2.6, 0.18),
			origin
				* CFrame.Angles(0, math.rad(index * 26), math.rad(index * 14))
				* CFrame.new(0, 0, -2),
			Color3.fromRGB(190, 230, 255)
		)
		arc.Transparency = 0.35
		Debris:AddItem(arc, 0.12)
		fadeOut(arc, 0.1, 0.35)
	end
end

local function onAttackSeq(character: Model)
	local hand = character:FindFirstChild("RightHand")
	if hand == nil or not hand:IsA("BasePart") then
		return
	end

	local eye = cameraPosition()
	if eye == nil or (eye - hand.Position).Magnitude > FX_MAX_DISTANCE then
		return
	end

	local weaponId = character:GetAttribute("Weapon")
	local kind = character:GetAttribute("WeaponKind")
	-- Gerakan yang sedang diputar, dipilih server lewat `Poses.moveFor`.
	-- Efeknya dibaca dari sini dan BUKAN disimpulkan ulang dari kemampuan:
	-- dua tempat yang menyimpulkan hal yang sama dari bahan yang sama adalah
	-- dua tempat yang suatu hari akan menyimpulkan berbeda.
	local move = character:GetAttribute("AttackMove")

	local muzzle = Vector3.new(0, 0, -2)
	if type(weaponId) == "string" then
		local visual = WeaponVisuals.get(weaponId)
		if visual ~= nil then
			muzzle = visual.muzzle
		end
	end

	local origin = hand.CFrame * CFrame.new(muzzle)

	local mine = character == localPlayer.Character
	local tint = accentOf(if type(weaponId) == "string" then weaponId else nil)

	local hold = character:GetAttribute("AttackHold")
	if type(hold) == "number" and hold > 0 and type(move) == "string" then
		-- Gerakan tahan: satu efek per putaran, mengikuti tangan.
		local cycle = Poses.attackDuration(move)
		task.spawn(function()
			for _ = 1, math.floor(hold / cycle) do
				if hand.Parent == nil then
					return
				end
				local at = hand.CFrame * CFrame.new(muzzle)
				if move == "hold_launch" then
					spawnLaunchBloom(at, 0.7, tint)
				elseif move == "hold_spin" then
					spawnSwingArc(at)
				else
					-- `hold_shoot`, dan satu-satunya yang memakainya sekarang
					-- Dictionary Attack. Garisnya WAJIB ada di sini.
					--
					-- Selama ini pelurunya datang dari siaran `ProjectileFired`
					-- per detak, jadi waktu siaran itu dihapus (lihat `runShot`
					-- di CombatService) tembakan yang ditahan kehilangan garis
					-- tembakannya sama sekali dan tinggal kilatan di moncong.
					-- Ini satu-satunya gerakan tembak yang efeknya BUKAN sekali
					-- jalan, jadi dia satu-satunya yang luput dari pemeriksaan
					-- cabang per nama gerakan.
					--
					-- Ukurannya disamakan dengan `shoot_fast`, karena senjatanya
					-- sama: garis yang lebih tebal dari serangan ringan senapan
					-- yang sama akan membuat kemampuan menahan terlihat lebih
					-- besar daripada yang sebenarnya dia lakukan.
					spawnMuzzleFlash(at, 0.65, tint)
				end
				task.wait(cycle)
			end
		end)
	elseif move == "deploy" then
		spawnDeployMark(origin, tint)
		-- Tanpa guncangan: memasang sesuatu dengan hati-hati adalah satu-satunya
		-- tindakan di game ini yang tidak menghentak.
	elseif move == "launch" or move == "launch_heavy" then
		local power = if move == "launch_heavy" then 1.35 else 1
		spawnLaunchBloom(origin, power, tint)
		if mine then
			CameraController.shake(0.05 * power)
		end
	elseif move == "shoot_sweep" then
		-- 2.6 radian = 149 derajat, sedikit lebih lebar daripada kerucut
		-- sasarannya (arcCos 0.1, sekitar 84 derajat ke tiap sisi dihitung
		-- dari garis bidik). Lebih sempit dari sasarannya akan membuat musuh
		-- di tepi kerucut mati tanpa ada garis yang mengarah ke dia.
		spawnMuzzleFlash(origin, 1.3, tint)
		spawnFanTracers(origin, 5, 2.6, 45, tint)
		if mine then
			CameraController.shake(0.07)
		end
	elseif move == "shoot_around" then
		spawnMuzzleFlash(origin, 1.2, tint)
		spawnFanTracers(origin, 8, math.pi * 2, 40, tint)
		if mine then
			CameraController.shake(0.08)
		end
	elseif move == "shoot_charged" then
		local windup = character:GetAttribute("AttackWindup")
		spawnChargedShot(hand, muzzle, tint, mine, if type(windup) == "number" then windup else nil)
	elseif move == "shoot_heavy" then
		spawnMuzzleFlash(origin, 1.7, tint)
		if mine then
			CameraController.shake(0.11)
		end
	elseif move == "shoot_fast" then
		-- Sengaja jauh lebih kecil daripada hentakan sedang. Pada 0.11 detik
		-- per tembakan, kilatan seukuran Packet Rifle menyatu jadi satu nyala
		-- yang tidak pernah padam, dan layar yang berguncang tiap kali akan
		-- membuat pemainnya tidak bisa membidik sama sekali.
		spawnMuzzleFlash(origin, 0.65, tint)
		if mine then
			CameraController.shake(0.012)
		end
	elseif kind == "ranged" then
		spawnMuzzleFlash(origin, 1, tint)
		-- Guncangan kecil hanya untuk pemain yang menembak sendiri. Layar yang
		-- ikut berguncang tiap kali rekan setim menembak akan bergetar terus
		-- sepanjang wave.
		if mine then
			CameraController.shake(0.045)
		end
	else
		spawnSwingArc(origin)
		if mine then
			CameraController.shake(0.03)
		end
	end
end

local function watchCharacter(character: Model)
	character:GetAttributeChangedSignal("AttackSeq"):Connect(function()
		onAttackSeq(character)
	end)
end

-- --------------------------------------------------------------------------
-- 4. Musuh muncul dan musuh mati
-- --------------------------------------------------------------------------
--
-- Keduanya dibaca dari DataModel langsung, `ChildAdded` dan `ChildRemoved`
-- pada folder `Workspace.Enemies`, bukan dari remote baru.
--
-- Itu pilihan sadar: server sudah mereplikasi Model musuh ke tiap client,
-- jadi kemunculan dan kehilangannya SUDAH sampai ke sini. Menambah remote
-- khusus berarti mengirim informasi yang sama dua kali, dan memberi server
-- pekerjaan tambahan di saat paling sibuk, wave akhir, 40 musuh, empat
-- pemain.

local matchState = "Lobby"

local function spawnBurst(position: Vector3, color: Color3, count: number, spread: number)
	-- Pecahan adalah efek yang paling banyak jumlahnya di layar dan paling
	-- sedikit membawa informasi: yang memberi tahu pemain musuh sudah mati
	-- adalah musuhnya yang hilang, bukan pecahannya. Jadi dia yang pertama
	-- dimatikan saat pemain mematikan partikel, dan jumlahnya yang pertama
	-- dipotong saat kualitasnya diturunkan.
	local settings = ProfileStore.getSettings()
	if not settings.particles then
		return
	end
	local scaled = math.max(3, math.floor(count * Settings.effectScale(settings) + 0.5))
	for index = 1, scaled do
		local angle = (index / scaled) * math.pi * 2
		local direction = Vector3.new(math.cos(angle), 0.45, math.sin(angle))
		local shard = makeFx(
			"Shard",
			Vector3.new(0.5, 0.5, 0.5),
			CFrame.new(position + direction * 0.5),
			color
		)
		shard.Transparency = 0.1

		-- Pecahan diterbangkan dengan menggeser CFrame tiap frame, bukan dengan
		-- fisika: Part tak ber-anchor di tengah 40 musuh akan ikut tabrakan dan
		-- terpental ke mana-mana, dan 40 kematian beruntun menghasilkan ratusan
		-- benda bersimulasi untuk efek yang hidup sepersepuluh detik.
		local elapsed = 0
		local connection: RBXScriptConnection? = nil
		connection = RunService.RenderStepped:Connect(function(dt: number)
			elapsed += dt
			if shard.Parent == nil or elapsed >= 0.4 then
				if connection ~= nil then
					connection:Disconnect()
				end
				return
			end
			local t = elapsed / 0.4
			shard.CFrame = CFrame.new(position + direction * (spread * t))
				* CFrame.Angles(t * 6, t * 4, 0)
			shard.Transparency = 0.1 + 0.9 * t
		end)

		Debris:AddItem(shard, 0.45)
	end
end

local function onEnemyAdded(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local eye = cameraPosition()
	if eye == nil then
		return
	end

	-- Posisi dibaca dari Body, bukan dari GetPivot(): pada saat ChildAdded
	-- menyala, Model-nya sudah masuk tapi Part di dalamnya bisa belum, dan
	-- GetPivot() pada Model kosong mengembalikan titik asal dunia, jadi
	-- efeknya muncul di tengah peta, bukan di gerbang.
	local body = model:FindFirstChild("Body")
	if body == nil or not body:IsA("BasePart") then
		return
	end
	if (eye - body.Position).Magnitude > FX_MAX_DISTANCE then
		return
	end
	if not spendBudget() then
		return
	end

	-- Gerbang masuk: cincin mendatar yang mengembang lalu hilang.
	local ring = makeFx(
		"SpawnRing",
		Vector3.new(0.4, 1, 1),
		CFrame.new(body.Position) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(255, 150, 90)
	)
	-- `makeFx` mengembalikan BasePart, dan Shape cuma ada di Part. Sasaran
	-- penugasan tidak boleh berupa ekspresi ber-anotasi, jadi lewat nama.
	local ringPart = ring :: Part
	ringPart.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.2

	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		if ring.Parent == nil or elapsed >= 0.35 then
			if connection ~= nil then
				connection:Disconnect()
			end
			return
		end
		local t = elapsed / 0.35
		local width = 2 + t * 14
		ring.Size = Vector3.new(0.4, width, width)
		ring.Transparency = 0.2 + 0.8 * t
	end)

	Debris:AddItem(ring, 0.4)
end

local function onEnemyRemoved(model: Instance)
	if not model:IsA("Model") then
		return
	end
	-- Musuh yang hilang di luar wave berarti pembersihan akhir match
	-- (`EnemyService.clearAll`), bukan kematian. Tanpa penjagaan ini, selesai
	-- wave akan meledakkan empat puluh musuh sekaligus di layar.
	if matchState ~= "WaveActive" then
		return
	end

	local body = model:FindFirstChild("Body")
	if body == nil or not body:IsA("BasePart") then
		return
	end
	local position = body.Position

	local eye = cameraPosition()
	if eye == nil or (eye - position).Magnitude > FX_MAX_DISTANCE then
		return
	end
	if not spendBudget() then
		return
	end

	-- Warna pecahan mengikuti warna musuhnya, jadi mati-nya Rootkit ungu
	-- terbaca berbeda dari mati-nya Adware jingga.
	spawnBurst(position, body.Color, 6, 4.5)
	CameraController.shake(0.02)
	AudioPlayer.play("enemy_down", position)
end

local function watchEnemies()
	local folder = Workspace:FindFirstChild("Enemies")
	if folder == nil then
		return false
	end
	folder.ChildAdded:Connect(onEnemyAdded)
	folder.ChildRemoved:Connect(onEnemyRemoved)
	return true
end

-- --------------------------------------------------------------------------
-- 5. Guncangan saat Core kena
-- --------------------------------------------------------------------------

local lastCoreHp: number? = nil

-- Proyektil yang terbang: wrench, rod, dan perisai yang dilempar.
--
-- SERVER yang memutuskan siapa kena; yang di sini cuma bendanya yang terlihat
-- melayang. Keduanya sengaja tidak saling menunggu -- kalau benda ini yang
-- menentukan damage, lemparan jadi jalur termudah untuk mengarang serangan.
--
-- Akibat yang perlu disadari: benda ini bisa terlihat lewat sedikit di
-- belakang atau di depan titik damage-nya, sebesar latensi. Itu dibiarkan,
-- karena alternatifnya menahan damage sampai animasinya sampai -- dan
-- serangan yang tertahan terasa jauh lebih buruk daripada percikan yang
-- meleset setengah meter.
-- Bola lemparan yang masih terbang, supaya bisa dihentikan server saat
-- menyentuh sesuatu.
local flying: { [number]: BasePart } = {}

-- Garis peluru dari moncong penembak sampai titik berhenti yang dihitung
-- server.
local function onTracer(data: { [string]: unknown })
	local origin = data.origin
	local direction = data.direction
	local distance = data.distance
	if
		typeof(origin) ~= "Vector3"
		or typeof(direction) ~= "Vector3"
		or type(distance) ~= "number"
	then
		return
	end

	local from = origin :: Vector3
	local finish = from + (direction :: Vector3).Unit * distance
	local tint: Color3? = nil

	local shooter = data.shooter
	if typeof(shooter) == "Instance" then
		local weaponId = shooter:GetAttribute("Weapon")
		local hand = shooter:FindFirstChild("RightHand")
		if type(weaponId) == "string" then
			tint = accentOf(weaponId)
			local visual = WeaponVisuals.get(weaponId)
			if visual ~= nil and hand ~= nil and hand:IsA("BasePart") then
				from = (hand.CFrame * CFrame.new(visual.muzzle)).Position
			end
		end
	end

	local length = (finish - from).Magnitude
	if length < 0.5 then
		return
	end
	local width = data.width
	spawnTracer(
		CFrame.lookAt(from, finish),
		length,
		if type(width) == "number" then width else nil,
		tint
	)
end

local function onProjectileFired(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	if data.tracer == true then
		onTracer(data)
		return
	end
	local stop = data.stop
	if type(stop) == "number" then
		local ball: BasePart? = flying[stop]
		if ball ~= nil then
			flying[stop] = nil
			ball:Destroy()
		end
		return
	end
	local origin = data.origin
	local direction = data.direction
	local distance = data.distance
	local speed = data.speed
	if
		typeof(origin) ~= "Vector3"
		or typeof(direction) ~= "Vector3"
		or type(distance) ~= "number"
		or type(speed) ~= "number"
		or speed <= 0
	then
		return
	end

	local from = origin :: Vector3
	local unit = direction :: Vector3
	if unit.Magnitude < 1e-3 then
		return
	end
	unit = unit.Unit

	local part = makeFx(
		"Projectile",
		Vector3.new(1.2, 1.2, 1.2),
		CFrame.new(from),
		Color3.fromRGB(120, 220, 255)
	)
	part.Transparency = 0.1

	local id = data.id
	if type(id) == "number" then
		flying[id] = part
		part.Destroying:Connect(function()
			flying[id] = nil
		end)
	end

	-- Lemparan membawa lintasannya; tanpa `arc` bendanya terbang lurus.
	local arc = data.arc
	local arcTotal: number? = nil
	local apex = 0
	if type(arc) == "table" then
		local total, peak = (arc :: any).total, (arc :: any).apex
		if type(total) == "number" and type(peak) == "number" then
			arcTotal, apex = total, peak
		end
	end

	local travelled = 0
	local lifetime = distance / speed
	-- Lemparan hidup lebih lama daripada jarak datarnya: dia terus jatuh
	-- setelah melewati titik mendarat sampai server memberi tahu bahwa dia
	-- membentur sesuatu. Yang dilempar dari atas panggung bisa jatuh jauh.
	Debris:AddItem(part, if arcTotal ~= nil then lifetime + 3 else lifetime + 0.2)

	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function(dt: number)
		if part.Parent == nil then
			if connection ~= nil then
				connection:Disconnect()
			end
			return
		end
		travelled += speed * dt
		-- Benda yang terbang lurus berhenti di ujung jaraknya. Yang
		-- melambung tidak: yang menghentikannya adalah kabar `stop` dari
		-- server, yang datang saat bolanya benar-benar membentur sesuatu.
		if arcTotal == nil and travelled >= distance then
			if connection ~= nil then
				connection:Disconnect()
			end
			part:Destroy()
			return
		end
		-- Berputar sambil terbang. Tiga benda yang dilempar di game ini
		-- (kunci pas, tongkat, perisai) semuanya benda yang memang berputar
		-- di udara, dan tanpa putaran lemparan terbaca sebagai peluru.
		local at = from + unit * travelled
		if arcTotal ~= nil then
			-- Server berangkat 1 stud di atas pinggang; tingginya digeser dari
			-- situ sebanyak selisih lintasan terhadap tinggi tangan.
			local height = HitTest.lobHeight(travelled, arcTotal, Balance.LOB_START_HEIGHT, apex)
			at += Vector3.new(0, height - Balance.LOB_START_HEIGHT, 0)
		end
		part.CFrame = CFrame.new(at) * CFrame.Angles(0, travelled * 0.6, travelled * 0.4)
	end)
end

local function onMatchState(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	-- State match dicatat di sini karena `onEnemyRemoved` memakainya untuk
	-- membedakan musuh yang MATI dari musuh yang dibersihkan saat match
	-- berakhir.
	local state = (payload :: any).state
	if type(state) == "string" then
		matchState = state
	end

	local hp = (payload :: any).coreHp
	local maxHp = (payload :: any).coreMaxHp
	if type(hp) ~= "number" or type(maxHp) ~= "number" or maxHp <= 0 then
		return
	end

	local previous = lastCoreHp
	lastCoreHp = hp

	if previous == nil or hp >= previous then
		return
	end

	-- Besar guncangan sebanding PORSI HP yang hilang, bukan jumlah mentahnya.
	-- Kehilangan 60 HP dari Core berkekuatan 1000 harus terasa sama di tingkat
	-- kesulitan mana pun, dan HP maksimum Core berbeda antar tingkat.
	local fraction = (previous - hp) / maxHp
	CameraController.shake(math.clamp(fraction * 7, 0.08, 0.6))
	-- Tanpa posisi: Core kena adalah kabar yang harus sampai ke pemain yang
	-- sedang berada di ujung lane sekalipun, jadi bunyinya langsung di telinga
	-- dan tidak mengecil karena jarak.
	AudioPlayer.play("core_hit")
end

-- --------------------------------------------------------------------------

function FxController.start()
	if started then
		return
	end
	started = true

	Remotes.Events.EnemyHit.OnClientEvent:Connect(onEnemyHit)
	Remotes.Events.MatchState.OnClientEvent:Connect(onMatchState)
	Remotes.Events.ProjectileFired.OnClientEvent:Connect(onProjectileFired)

	-- Kilatan moncong dan jejak peluru untuk SEMUA pemain, bukan cuma diri
	-- sendiri: melihat rekan setim menembak adalah separuh dari rasa bermain
	-- bersama, dan tanpa itu tiga rekan di layar terlihat cuma berlari-lari.
	local function hook(player: Player)
		player.CharacterAdded:Connect(watchCharacter)
		local current = player.Character
		if current ~= nil then
			watchCharacter(current)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in Players:GetPlayers() do
		hook(player)
	end

	-- Folder `Enemies` dibuat server saat EnemyService.start(), yang bisa
	-- terjadi SETELAH client ini jalan. Dicoba sekarang; kalau belum ada,
	-- ditunggu kemunculannya, sekali, bukan dengan loop yang terus mencoba.
	if not watchEnemies() then
		task.spawn(function()
			if Workspace:WaitForChild("Enemies", 30) ~= nil then
				watchEnemies()
			end
		end)
	end

	-- Pemain yang mati kehilangan sisa guncangan: layar yang masih berguncang
	-- di atas layar kematian terbaca sebagai macet.
	localPlayer.CharacterAdded:Connect(function()
		lastCoreHp = nil
	end)

	-- Pemindaian musuh baru dilakukan empat kali per detik, bukan tiap frame.
	-- Musuh spawn paling cepat tiap 0.9 detik (Balance.SPAWN_INTERVAL), jadi
	-- menyapu seluruh folder 60 kali per detik mencari sendi baru adalah kerja
	-- yang 59 dari 60 kalinya tidak menemukan apa pun.
	local scanAccumulator = 0
	RunService.RenderStepped:Connect(function(dt: number)
		scanAccumulator += dt
		if scanAccumulator >= 0.25 then
			scanAccumulator = 0
			scanEnemies()
		end
		updateSpins(dt)
	end)
end

return FxController
