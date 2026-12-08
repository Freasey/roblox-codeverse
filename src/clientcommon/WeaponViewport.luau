--!strict
-- WeaponViewport.luau — senjata di menu ditampilkan sebagai model 3D.
--
-- KENAPA 3D, BUKAN IKON PNG
--
-- Seluruh progres permanen game ini adalah tiga senjata dan sembilan alur
-- upgrade. Senjata adalah satu-satunya barang yang dimiliki pemain, jadi layar
-- yang menampilkannya sebagai gambar 2D kecil menyembunyikan satu-satunya hal
-- yang dia kumpulkan. Model yang berputar pelan membuat bentuknya bisa
-- diperiksa dari segala sisi -- dan membuat upgrade terasa seperti mendapat
-- barang, bukan menaikkan angka.
--
-- KENAPA TIDAK PERLU MENGUNGGAH MODEL APA PUN
--
-- Bentuk senjata sudah ada sebagai DATA di `WeaponVisuals.luau`: daftar Part
-- dengan bentuk, ukuran, offset, warna, dan material. `WeaponService` memakai
-- data yang sama untuk merakit senjata di tangan pemain di arena.
--
-- Jadi yang dilakukan file ini persis sama dengan yang dilakukan server, cuma
-- tujuannya ViewportFrame alih-alih telapak tangan. Akibatnya yang penting:
-- senjata di menu DIJAMIN sama bentuknya dengan senjata yang dipegang di
-- arena, karena keduanya membaca satu sumber. Model terpisah yang diunggah
-- tangan akan berbeda pada upgrade pertama yang mengubah bentuk, dan tidak ada
-- satu pun tes yang bisa menangkap perbedaan itu.
--
-- SATU RENDERSTEPPED UNTUK SEMUA
--
-- Layar Loadout menampilkan empat viewport sekaligus (tiga kartu + satu panel
-- detail). Empat koneksi RenderStepped yang masing-masing memutar satu model
-- berarti empat kali biaya pemanggilan per frame untuk pekerjaan yang bisa
-- dilakukan satu loop. Yang lebih penting: koneksi yang dibuat per viewport
-- gampang lupa di-disconnect, dan satu yang tertinggal memutar model yang
-- sudah dihapus setiap frame selama sisa sesi.
--
-- Jadi ada SATU koneksi untuk seluruh place, dibuat saat viewport pertama
-- lahir dan dilepas saat yang terakhir mati.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local WeaponVisuals = require(Shared.Modules.WeaponVisuals)

local WeaponViewport = {}

local SHAPES: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
}

-- Derajat per detik. 20 seperti catatan desain: cukup untuk melihat seluruh
-- sisi dalam 18 detik, cukup lambat supaya tidak menarik mata menjauh dari
-- tombol di sebelahnya.
local SPIN_SPEED = 20

-- Sudut pandang kamera terhadap senjata. Sedikit dari atas dan dari samping,
-- bukan tepat dari depan: senjata di game ini panjang pada satu sumbu, dan
-- dilihat tepat dari depan laras senapan hanya terlihat sebagai titik.
local VIEW_DIRECTION = Vector3.new(0.45, 0.35, 1).Unit
local VIEW_PADDING = 1.45

export type Handle = {
	root: ViewportFrame,
	worldModel: WorldModel,
	camera: Camera,
	model: Model?,
	weaponId: string?,
	angle: number,
	silhouette: boolean,
}

local live: { Handle } = {}
local spinConnection: RBXScriptConnection? = nil

local function step(delta: number)
	for _, handle in live do
		local model = handle.model
		if model == nil then
			continue
		end
		-- Viewport yang tidak terlihat tetap dirender oleh Roblox, jadi
		-- memutarnya cuma membayar biaya untuk sesuatu yang tidak dilihat
		-- siapa pun. Layar Loadout yang tertutup punya tiga di antaranya.
		if not handle.root.Visible then
			continue
		end
		handle.angle = (handle.angle + SPIN_SPEED * delta) % 360
		local pivot = model:GetPivot()
		model:PivotTo(CFrame.new(pivot.Position) * CFrame.Angles(0, math.rad(handle.angle), 0))
	end
end

local function ensureSpin()
	if spinConnection ~= nil then
		return
	end
	spinConnection = RunService.RenderStepped:Connect(step)
end

local function releaseSpin()
	if #live > 0 or spinConnection == nil then
		return
	end
	spinConnection:Disconnect()
	spinConnection = nil
end

local function buildPiece(piece: WeaponVisuals.Piece, parent: Model)
	local part = Instance.new("Part")
	part.Name = piece.name
	part.Shape = SHAPES[piece.shape] or Enum.PartType.Block
	part.Size = piece.size
	part.Color = piece.color
	part.Transparency = piece.transparency or 0

	local material = (Enum.Material :: any)[piece.material]
	part.Material = if typeof(material) == "EnumItem"
		then material :: Enum.Material
		else Enum.Material.Metal

	-- ANCHORED, berbeda dengan versi di tangan pemain.
	--
	-- Di arena, Part senjata dilas ke telapak tangan dan ikut bergerak. Di
	-- sini tidak ada tangan dan tidak ada yang menahannya: Part yang tidak
	-- anchored di dalam WorldModel akan jatuh, dan senjata akan meluncur
	-- keluar dari pandangan kamera dalam satu detik pertama.
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false

	local offset = CFrame.new(piece.offset)
	local rotation = piece.rotation
	if rotation ~= nil then
		offset = offset
			* CFrame.Angles(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
	end
	part.CFrame = offset
	part.Parent = parent
end

-- Kamera diarahkan ke kotak pembatas model, bukan ke titik tetap.
--
-- Tiga senjata ini ukurannya berbeda jauh -- kunci pas sepanjang 5 stud,
-- bom bulat selebar 1 stud. Jarak kamera yang dipatok akan membuat salah
-- satunya meluber keluar layar dan yang lain jadi titik kecil di tengah.
local function frameCamera(camera: Camera, model: Model)
	local pivot, size = model:GetBoundingBox()
	local radius = math.max(size.Magnitude * 0.5, 0.5)
	local halfFov = math.rad(camera.FieldOfView * 0.5)
	local distance = (radius * VIEW_PADDING) / math.tan(halfFov)
	local center = pivot.Position
	camera.CFrame = CFrame.lookAt(center + VIEW_DIRECTION * distance, center)
end

function WeaponViewport.new(parent: Instance, size: number): Handle
	local frame = Instance.new("ViewportFrame")
	frame.Name = "WeaponViewport"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size, size)
	-- Cahaya viewport dibuat terang dan sedikit kebiruan supaya senjata yang
	-- warnanya gelap (grip hitam, badan baja) tidak lenyap di atas panel navy.
	frame.Ambient = Color3.fromRGB(120, 134, 180)
	frame.LightColor = Color3.fromRGB(255, 255, 255)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.6)
	frame.Parent = parent

	local worldModel = Instance.new("WorldModel")
	worldModel.Parent = frame

	local camera = Instance.new("Camera")
	camera.FieldOfView = 45
	camera.Parent = frame
	frame.CurrentCamera = camera

	local handle: Handle = {
		root = frame,
		worldModel = worldModel,
		camera = camera,
		model = nil,
		weaponId = nil,
		angle = 0,
		silhouette = false,
	}

	table.insert(live, handle)
	ensureSpin()

	return handle
end

-- BAYANGAN HITAM UNTUK BENTUK YANG BELUM PERNAH DIPAKAI.
--
-- Yang digambar model senjatanya yang SUNGGUHAN, cuma dihitamkan. Bukan
-- gambar "?" atau kotak kosong, dan itu pilihan sengaja: siluetnya sudah
-- memberi tahu pemain bahwa yang satu palu besar, yang satu tongkat panjang,
-- yang satu perisai bundar. Itu yang membuat kuncinya terasa seperti sesuatu
-- yang menunggu dibuka, bukan seperti tempat kosong.
--
-- Cahaya viewport ikut diredupkan. Tanpa itu, bahan Neon pada beberapa
-- potongan tetap menyala walau warnanya hitam, dan bayangannya bocor.
local function applySilhouette(handle: Handle)
	local model = handle.model
	if model == nil then
		return
	end
	local on = handle.silhouette
	handle.root.Ambient = if on then Color3.fromRGB(30, 32, 44) else Color3.fromRGB(120, 134, 180)
	handle.root.LightColor = if on
		then Color3.fromRGB(70, 76, 100)
		else Color3.fromRGB(255, 255, 255)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if on then
				part.Color = Color3.fromRGB(8, 9, 14)
				part.Material = Enum.Material.SmoothPlastic
			end
		end
	end
end

-- Dipanggil SEBELUM `setWeapon` kalau bisa: `setWeapon` membangun ulang model
-- dan memakai nilai ini, jadi menyetelnya belakangan berarti satu frame
-- senjata terlihat utuh sebelum dihitamkan.
function WeaponViewport.setSilhouette(handle: Handle, on: boolean)
	if handle.silhouette == on then
		return
	end
	handle.silhouette = on
	-- Warna asli tidak disimpan: model dibangun ulang dari `WeaponVisuals`,
	-- yang memang sumber kebenarannya. Menyimpan salinan warna di sini berarti
	-- dua tempat yang bisa berbeda.
	local weaponId = handle.weaponId
	handle.weaponId = nil
	if weaponId ~= nil then
		WeaponViewport.setWeapon(handle, weaponId)
	end
end

function WeaponViewport.setWeapon(handle: Handle, weaponId: string)
	if handle.weaponId == weaponId then
		return
	end
	handle.weaponId = weaponId

	local existing = handle.model
	if existing ~= nil then
		existing:Destroy()
		handle.model = nil
	end

	local def = WeaponVisuals.get(weaponId)
	if def == nil then
		-- Senjata tak dikenal menyisakan viewport kosong, bukan error. Satu id
		-- yang salah ketik tidak boleh menghentikan seluruh layar Loadout.
		return
	end

	local model = Instance.new("Model")
	model.Name = def.name
	for _, piece in def.pieces do
		buildPiece(piece, model)
	end
	model.Parent = handle.worldModel

	-- Dipusatkan ke titik asal supaya sumbu putarnya lewat tengah senjata.
	-- Tanpa ini, model berputar mengelilingi telapak tangan yang tidak ada di
	-- sini, dan senjata akan terlihat seperti dilempar melingkar.
	local box, _size = model:GetBoundingBox()
	model:TranslateBy(-box.Position)

	handle.model = model
	handle.angle = 0
	applySilhouette(handle)
	frameCamera(handle.camera, model)
end

function WeaponViewport.destroy(handle: Handle)
	local index = table.find(live, handle)
	if index ~= nil then
		table.remove(live, index)
	end
	handle.root:Destroy()
	handle.model = nil
	releaseSpin()
end

return WeaponViewport
