--!strict
-- Device.luau: satu-satunya tempat yang menjawab "pemain ini pakai apa".
--
-- Sebelum file ini ada, jawabannya ditulis ulang di tiap tempat yang
-- membutuhkannya, dan cuma satu tempat yang benar-benar menanyakannya
-- (`StanceController`). Akibatnya seluruh arena diam-diam mengandaikan ada
-- mouse dan keyboard: empat kemampuan terikat ke tombol mouse, pilihan
-- peningkatan terikat ke angka 1, 2, 3, dan tidak ada satu pun yang bisa
-- disentuh. Di ponsel, game-nya bisa dibuka, pemainnya bisa berjalan, dan
-- tidak satu pun serangan bisa dikeluarkan.
--
-- YANG PENTING DI SINI: `TouchEnabled` TIDAK BERARTI "BUKAN PC".
--
-- Laptop Windows berlayar sentuh menyalakan `TouchEnabled` juga, dan pemainnya
-- tetap punya mouse dan keyboard lengkap. Kalau tombol sentuh dipasang hanya
-- karena layarnya bisa disentuh, pemain PC itu akan kehilangan sebagian
-- arenanya di balik tombol yang tidak pernah dia butuhkan.
--
-- Jadi yang dipakai sebagai gerbang adalah `isTouchOnly()`: menyentuh DAN
-- tidak punya keyboard. Perangkat yang punya dua-duanya tetap mendapat jalur
-- PC apa adanya, persis seperti sebelum file ini ada.

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Device = {}

-- Layar yang jadi dasar semua angka tata letak HUD arena. Angka-angka itu
-- ditulis sebagai piksel tetap (kartu 166 piksel, panel atas 340 piksel), dan
-- piksel tetap punya satu kelemahan yang cuma muncul di ponsel: layar PC yang
-- "kecil" masih 1366 x 768, sedangkan ponsel melaporkan sekitar 950 x 440.
-- Angka yang mengambil seperempat layar PC mengambil setengah layar ponsel.
local REFERENCE_X = 1000
local REFERENCE_Y = 540

-- Di bawah ini HUD tidak lagi dikecilkan. Layar yang lebih kecil lagi akan
-- membuat HUD-nya relatif besar, dan itu memang pilihannya: tombol yang muat
-- di layar tapi terlalu kecil untuk jempol sama tidak bisa dipakainya dengan
-- tombol yang terpotong tepi layar.
local MIN_SCALE = 0.55

-- Perangkat ini punya layar sentuh, apa pun yang lain yang dia punya.
function Device.isTouch(): boolean
	return UserInputService.TouchEnabled
end

-- Perangkat ini HANYA punya layar sentuh. Inilah gerbang untuk semua tombol
-- sentuh dan label bergaya sentuh: ponsel dan tablet tanpa keyboard.
function Device.isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Ada penunjuk yang bisa dikunci ke tengah layar. Dipakai `InputController`
-- sebelum menyetel `MouseBehavior`: menyetelnya di perangkat tanpa mouse tidak
-- menjelaskan apa pun kepada pembaca berikutnya tentang kenapa baris itu ada.
function Device.hasMouse(): boolean
	return UserInputService.MouseEnabled
end

-- Berapa kali lipat HUD arena digambar di perangkat ini.
--
-- SELALU 1 DI PC, apa pun ukuran jendelanya. Bukan karena jendela PC tidak
-- pernah sempit, tapi karena tata letak PC sudah dipakai, sudah dibiasakan,
-- dan mengecilkannya atas nama ponsel berarti memperbaiki layar yang tidak
-- pernah dikeluhkan sambil merusak yang sudah benar.
--
-- Yang dipakai sisi terkecil: layar yang cukup tinggi tapi sempit tetap
-- dikecilkan, karena yang menentukan muat atau tidak adalah sisi yang paling
-- mepet, bukan rata-ratanya.
function Device.hudScale(): number
	if not Device.isTouchOnly() then
		return 1
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return 1
	end
	local size = camera.ViewportSize
	if size.X <= 0 or size.Y <= 0 then
		return 1
	end
	local fit = math.min(size.X / REFERENCE_X, size.Y / REFERENCE_Y)
	return math.clamp(fit, MIN_SCALE, 1)
end

-- Panggil `apply` dengan skala sekarang, lalu tiap kali skalanya bisa berubah.
--
-- Ponsel diputar, dan layar yang tadi 950 x 440 jadi 440 x 950. Tanpa ini HUD
-- akan tetap memakai ukuran yang dihitung sekali saat masuk arena, dan pemain
-- yang memutar ponselnya akan menemukan tombol yang keluar dari layar tanpa
-- cara apa pun untuk mengembalikannya selain keluar dari game.
function Device.bindHudScale(apply: (scale: number) -> ())
	apply(Device.hudScale())

	if not Device.isTouchOnly() then
		return
	end

	local connection: RBXScriptConnection? = nil

	local function listen()
		if connection ~= nil then
			connection:Disconnect()
			connection = nil
		end
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			apply(Device.hudScale())
		end)
	end

	listen()

	-- Kamera bisa diganti seluruhnya, bukan cuma diubah ukurannya. Kalau yang
	-- didengar cuma kamera yang ada saat ini, HUD berhenti menyesuaikan diri
	-- tanpa satu pun error yang muncul di mana pun.
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		listen()
		apply(Device.hudScale())
	end)
end

return Device
