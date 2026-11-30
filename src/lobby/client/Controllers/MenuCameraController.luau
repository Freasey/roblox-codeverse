--!strict
-- MenuCameraController.luau — latar menu: arena sungguhan, kamera yang
-- berpindah-pindah, blur.
--
-- KENAPA ARENA SUNGGUHAN DAN BUKAN GAMBAR
--
-- Mockup menu memakai "tampilan arena yang di-blur" sebagai latar. Yang
-- dipakai di sini bukan screenshot-nya melainkan arena itu sendiri: place
-- lobby membangun `Arena` dan `Scenery` dengan `ArenaBuilder` dan
-- `SceneryService` yang SAMA dengan place arena (keduanya pindah ke
-- `src/servercommon` supaya bisa dipakai dua place).
--
-- Bedanya dengan satu gambar yang diunggah: tidak ada aset yang perlu
-- dimoderasi, tidak ada gambar yang jadi basi begitu arena diubah, dan kamera
-- bisa bergerak. Harganya nyata dan harus disebut: place lobby sekarang
-- membangun 335 tile dan ratusan objek latar saat boot, jadi dia tidak lagi
-- "kosong dan langsung muat". Itu pertukaran yang diminta (Daffa,
-- 2026-11-30).
--
-- EMPAT SUDUT, BUKAN SATU ORBIT
--
-- Kamera tidak mengelilingi arena terus-menerus. Dia berhenti di empat sudut,
-- dan di tiap sudut bergerak PELAN mendekat (push-in) selama belasan detik,
-- lalu berpindah ke sudut berikutnya.
--
-- Orbit yang terus berputar punya dua masalah yang gerakan lambat ini tidak
-- punya: dia melewati sisi-sisi arena yang tidak menarik (dinding kosong,
-- belakang rak), dan gerakan menyamping yang tak berhenti di belakang panel
-- UI membuat mata terus-menerus tertarik menjauh dari tombol. Push-in lambat
-- hampir tidak terasa bergerak, tapi layar tidak pernah terasa diam.
--
-- KENAPA SEMUANYA DIHITUNG DARI KOTAK PEMBATAS ARENA
--
-- Tidak ada satu pun koordinat yang dipatok di file ini. Semua posisi kamera
-- diturunkan dari `Arena:GetBoundingBox()`, jadi mengubah ukuran arena di
-- `ArenaLayout` tidak meninggalkan kamera menatap ruang kosong -- dan tidak
-- ada daftar angka yang harus diingat orang yang mengubahnya.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Common = script.Parent.Parent.Common
local MenuKit = require(Common.MenuKit)

local MenuCameraController = {}

-- Berapa lama satu sudut ditahan, dan seberapa jauh kamera mendekat selama
-- itu. 14 detik: cukup lama supaya perpindahan terasa seperti pergantian
-- adegan, bukan kedipan.
local DWELL_SECONDS = 14
local PUSH_IN = 0.12

-- Blur latar. 18 cukup besar untuk membuat seluruh arena jadi warna dan
-- bentuk, bukan detail yang bisa dibaca -- yang harus dibaca pemain adalah
-- panel di atasnya.
local BLUR_SIZE = 18

local started = false
local connection: RBXScriptConnection? = nil

type Shot = {
	-- Dua CFrame: awal dan akhir satu adegan. Kamera bergerak dari yang
	-- pertama ke yang kedua selama `DWELL_SECONDS`.
	from: CFrame,
	to: CFrame,
}

local shots: { Shot } = {}
local shotIndex = 1
local shotClock = 0

local function buildTint()
	-- Lapisan warna di atas arena yang sudah di-blur. Gradien biru-ungu,
	-- seperti `arena-overlay` di mockup.
	--
	-- Dia ScreenGui sendiri dengan DisplayOrder di BAWAH menu (5 lawan 10),
	-- bukan anak dari gui menu: urusan menu adalah layar-layarnya, dan latar
	-- yang menumpang di dalamnya akan ikut tersembunyi tiap kali ada yang
	-- menyembunyikan panggung.
	local gui = MenuKit.screenGui("MenuBackdrop", 5)

	local tint = Instance.new("Frame")
	tint.Name = "Tint"
	tint.Size = UDim2.fromScale(1, 1)
	tint.BackgroundColor3 = Color3.fromRGB(32, 38, 96)
	tint.BackgroundTransparency = 0.25
	tint.BorderSizePixel = 0
	tint.Parent = gui

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 135
	gradient.Color = ColorSequence.new(Color3.fromRGB(123, 134, 245), Color3.fromRGB(20, 24, 70))
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	gradient.Parent = tint

	return gui
end

local function buildShots(arena: Model)
	local box, size = arena:GetBoundingBox()
	local center = box.Position
	local half = size * 0.5
	local reach = math.max(size.X, size.Z)

	-- Satu adegan dari satu arah pandang. `height` dan `distance` relatif
	-- terhadap ukuran arena, bukan dalam stud: arena yang dua kali lebih besar
	-- menghasilkan kamera yang dua kali lebih jauh, dengan komposisi yang sama.
	local function shot(dirX: number, dirZ: number, height: number, distance: number): Shot
		local direction = Vector3.new(dirX, 0, dirZ)
		if direction.Magnitude < 0.001 then
			direction = Vector3.new(0, 0, 1)
		end
		direction = direction.Unit

		local target = center + Vector3.new(0, half.Y * 0.35, 0)
		local far = center + direction * (reach * distance) + Vector3.new(0, reach * height, 0)
		local near = center
			+ direction * (reach * distance * (1 - PUSH_IN))
			+ Vector3.new(0, reach * height * (1 - PUSH_IN * 0.5), 0)

		return {
			from = CFrame.lookAt(far, target),
			to = CFrame.lookAt(near, target),
		}
	end

	shots = {
		-- Dari arah pemain, rendah: alur-alur memanjang menjauh dari kamera,
		-- yang paling menjelaskan bentuk arena dalam satu pandangan.
		shot(0, 1, 0.16, 0.62),
		-- Sudut tinggi dari pojok: rak server dan platform terlihat sekaligus.
		shot(0.8, 0.6, 0.42, 0.72),
		-- Dekat ke Core dari samping.
		shot(1, 0.1, 0.2, 0.42),
		-- Dari belakang Core menghadap pintu masuk musuh.
		shot(-0.5, -0.9, 0.3, 0.66),
	}
end

local function applyShot(camera: Camera)
	local shot = shots[shotIndex]
	if shot == nil then
		return
	end
	local alpha = math.clamp(shotClock / DWELL_SECONDS, 0, 1)
	camera.CFrame = shot.from:Lerp(shot.to, alpha)
end

function MenuCameraController.start()
	if started then
		return
	end
	started = true

	buildTint()

	local blur = Instance.new("BlurEffect")
	blur.Name = "MenuBlur"
	blur.Size = BLUR_SIZE
	blur.Parent = Lighting

	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	-- Scriptable SEBELUM apa pun yang lain. Place ini tidak punya karakter
	-- (`CharacterAutoLoads` false di `lobby.project.json`), jadi kamera bawaan
	-- akan menggantung di posisi awalnya sambil terus mencari Humanoid yang
	-- tidak akan pernah ada.
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 55

	task.spawn(function()
		-- Arena dibangun server saat boot, jadi dia belum tentu ada saat
		-- client ini jalan. Ditunggu dengan batas waktu, bukan selamanya:
		-- kalau build-nya gagal, menu tetap harus tampil -- latarnya saja yang
		-- jadi langit kosong.
		local arena = Workspace:WaitForChild("Arena", 30)
		if arena == nil or not arena:IsA("Model") then
			warn("[MenuCameraController] Arena tidak ada, latar menu jadi kosong")
			return
		end

		buildShots(arena)
		applyShot(camera)

		connection = RunService.RenderStepped:Connect(function(delta: number)
			shotClock += delta
			if shotClock >= DWELL_SECONDS then
				shotClock = 0
				shotIndex = (shotIndex % #shots) + 1
			end
			applyShot(camera)
		end)
	end)
end

function MenuCameraController.stop()
	local existing = connection
	if existing ~= nil then
		existing:Disconnect()
		connection = nil
	end
end

return MenuCameraController
