--!strict
-- InputController.luau — empat tombol kemampuan, dan bidikan yang terkunci ke
-- tengah layar.
--
-- TAP LAWAN TAHAN
--
-- Tombol kiri melayani dua kemampuan sekaligus, dan itu butuh satu keputusan
-- yang menentukan rasa seluruh permainan: kapan serangan ringan keluar.
--
-- Yang dipakai di sini: serangan ringan keluar saat tombol DILEPAS, kalau
-- dilepas sebelum ambang tahan; serangan berat keluar begitu ambang tercapai,
-- tanpa menunggu dilepas.
--
-- Akibatnya serangan ringan telat paling lama satu ambang (0.22 detik) dari
-- saat tombol ditekan. Itu harga yang dibayar, dan alternatifnya lebih buruk:
-- kalau ringan keluar seketika saat ditekan, setiap serangan berat selalu
-- didahului satu serangan ringan yang tidak diminta -- dan untuk palu yang
-- serangan ringannya berjeda 1,2 detik, itu berarti serangan beratnya
-- tertahan cooldown yang dia sendiri picu.
--
-- Serangan berat keluar DI AMBANG, bukan saat dilepas, supaya pemain
-- merasakan tombolnya "berangkat" dan tahu persis kapan ia berangkat.
--
-- Klik kanan selalu isi-lalu-lepas: makin lama ditahan makin jauh lemparannya,
-- jadi di sini yang ditunggu memang pelepasannya.
--
-- BIDIKAN
--
-- Sejak arena memakai kunci bahu, kursor selalu di tengah layar -- jadi arah
-- bidik adalah arah kamera, titik. Tidak ada lagi raycast dari posisi kursor,
-- dan hilang bersamanya satu kelas kebingungan: pemain membidik satu musuh
-- sementara karakternya menghadap ke arah lain.
--
-- Itu juga yang membuat layar sentuh ikut bisa membidik tanpa satu baris pun
-- kode bidikan tambahan: di ponsel kamera diputar dengan menggeser layar, dan
-- arah kamera adalah arah bidik.
--
-- LAYAR SENTUH
--
-- Semua di atas berbicara soal tombol mouse, dan sampai 29 Desember 2026 itu
-- SATU-SATUNYA cara menyerang di game ini. Di ponsel keempat kemampuan tidak
-- bisa dikeluarkan sama sekali: tidak ada MouseButton1, tidak ada klik kanan,
-- tidak ada F. Pemain bisa masuk, berjalan, melihat musuh datang, dan tidak
-- bisa berbuat apa-apa.
--
-- Jalur sentuhnya ada di bagian "Jalur sentuh" di bawah. Yang perlu diketahui
-- lebih dulu: dia memanggil `send` yang sama, jadi tidak ada aturan kedua yang
-- bisa menyimpang dari yang ini.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local Remotes = require(Shared.Remotes)

local AudioPlayer = require(script.Parent.Parent.Common.AudioPlayer)
local Device = require(script.Parent.Parent.Common.Device)
local AbilityBarController = require(script.Parent.AbilityBarController)

local InputController = {}

local localPlayer = Players.LocalPlayer
local started = false

-- Batas kanan isian lemparan. Dijepit juga di server; yang di sini cuma
-- supaya angka yang dikirim tidak tumbuh tanpa batas saat pemain menahan
-- tombol sambil pergi membuat kopi.
local MAX_CHARGE = 3

-- Jarak kamera dari bahu saat kunci bahu aktif.
local SHOULDER_OFFSET = Vector3.new(1.75, 0, 0)

local leftPressedAt: number? = nil
local leftHeavySent = false
local rightPressedAt: number? = nil

local function characterParts(): (Humanoid?, BasePart?)
	local character = localPlayer.Character
	if character == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return humanoid, nil
	end
	return humanoid, root
end

local function aimDirection(): Vector3?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local look = camera.CFrame.LookVector
	if look.Magnitude < 1e-3 then
		return nil
	end
	return look.Unit
end

local function send(slot: string, charge: number)
	if not AbilityBarController.isReady(slot) then
		return
	end
	local direction = aimDirection()
	if direction == nil then
		return
	end
	Remotes.Events.UseAbility:FireServer(slot, direction, charge)

	-- Bunyi ayunan dibunyikan di client yang MENEKAN tombolnya, bukan menunggu
	-- balasan server. Server bisa saja menolak serangannya (gerbang state,
	-- cooldown), tapi ayunan tangannya tetap terjadi di layar pemain sendiri,
	-- dan suara yang datang 80 milidetik setelah tangannya bergerak terasa
	-- seperti game yang berat -- keluhan yang jauh lebih mahal daripada satu
	-- bunyi yang sesekali ikut terdengar pada serangan yang ditolak.
	AudioPlayer.play(if slot == "light" then "attack_light" else "attack_heavy")
end

local function releaseLeft(now: number)
	local pressedAt = leftPressedAt
	leftPressedAt = nil
	if pressedAt == nil then
		return
	end
	if leftHeavySent then
		-- Beratnya sudah berangkat di ambang tadi; pelepasan tidak menambah
		-- apa-apa.
		leftHeavySent = false
		return
	end
	if now - pressedAt < Abilities.HOLD_SECONDS then
		send("light", 0)
	end
end

local function releaseRight(now: number)
	local pressedAt = rightPressedAt
	rightPressedAt = nil
	if pressedAt == nil then
		return
	end
	send("ranged", math.clamp(now - pressedAt, 0, MAX_CHARGE))
end

-- Kunci bahu: kursor terkunci di tengah, dan badan selalu menghadap ke arah
-- kamera.
--
-- `AutoRotate` dimatikan dan arah badan ditulis sendiri tiap frame. Kalau
-- `AutoRotate` dibiarkan hidup, badan berputar mengikuti arah JALAN, dan
-- pemain yang berjalan mundur sambil memukul akan memukul ke belakang
-- punggungnya sendiri.
local function stepShoulderLock()
	local humanoid, root = characterParts()
	if humanoid == nil then
		return
	end

	-- TIDAK ADA LAGI CABANG "PANEL SEDANG TERBUKA".
	--
	-- Dulu panel pilihan peningkatan melepas kursor ke tengah layar supaya
	-- tombolnya bisa diklik, dan selama itu bidikan terlepas, badan berhenti
	-- mengikuti kamera, lalu semuanya dikunci lagi saat panel tertutup. Lima
	-- kali per match, di tengah wave. Sekarang pilihan dilakukan dengan tombol
	-- 1, 2, 3, panelnya tidak menerima klik sama sekali, dan mouse tetap
	-- bergerak persis seperti sebelum panel muncul.
	-- Kunci kursor cuma kalau ada kursor untuk dikunci. Di ponsel baris ini
	-- tidak melakukan apa-apa, dan membiarkannya berjalan di sana berarti
	-- pembaca berikutnya harus menebak sendiri apakah ini salah satu sebab
	-- layar sentuh berperilaku aneh.
	if Device.hasMouse() then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end

	-- DUA BARIS DI BAWAH BERLAKU DI SEMUA PERANGKAT, DAN ITU DISENGAJA.
	--
	-- Badan menghadap ke arah kamera, bukan ke arah jalan. Di ponsel kamera
	-- diputar dengan menggeser layar, jadi menggeser layar ITULAH membidik --
	-- tanpa dua baris ini pemain sentuh tidak punya cara apa pun untuk
	-- mengarahkan serangannya.
	humanoid.AutoRotate = false
	humanoid.CameraOffset = SHOULDER_OFFSET

	local camera = Workspace.CurrentCamera
	if camera == nil or root == nil then
		return
	end
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	-- MENULIS CFrame KE SEBUAH ASSEMBLY MENGHAPUS KECEPATANNYA.
	--
	-- Baris di bawah berjalan tiap frame, jadi tanpa penjagaan ini dia
	-- membuang kecepatan yang baru saja diberikan Humanoid untuk berjalan,
	-- dorongan vertikal dari lompat, dan `AssemblyLinearVelocity` yang ditulis
	-- server untuk dash -- semuanya, setiap frame, sebelum sempat memindahkan
	-- siapa pun. Gejalanya bukan gerak yang lambat melainkan pemain yang
	-- BERDIRI KAKU sementara kamera tetap berputar normal, dan tidak ada satu
	-- error pun yang muncul di mana pun.
	--
	-- Kecepatan disimpan sebelum penulisan dan dikembalikan sesudahnya.
	-- Hanya yang linear: kecepatan PUTAR memang sengaja dibiarkan terhapus,
	-- karena arah badan di sini ditentukan kamera, bukan fisika, dan
	-- mengembalikannya berarti badan terus berputar melawan baris ini.
	local velocity = root.AssemblyLinearVelocity
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	root.AssemblyLinearVelocity = velocity
end

-- --------------------------------------------------------------------------
-- Jalur sentuh
-- --------------------------------------------------------------------------
--
-- Tombol sentuh TIDAK memanggil remote-nya sendiri. Dia memanggil fungsi di
-- bawah ini, yang memanggil `send` yang sama dengan jalur mouse, jadi gerbang
-- cooldown, arah bidik, dan bunyi ayunan tidak pernah bisa berbeda antara dua
-- perangkat. Satu jalan ke server, dua cara menekannya.
--
-- Pembagian tombolnya memang TIDAK sama dengan PC, dan itu bukan kelalaian.
-- Di PC satu tombol kiri melayani dua kemampuan: lepas cepat berarti ringan,
-- tahan berarti berat. Menyalin itu ke layar sentuh berarti pemain harus
-- menahan jarinya 0,22 detik di kartu yang sama untuk serangan berat, sambil
-- jempol satunya menggeser layar untuk membidik, di atas kartu selebar jempol
-- itu sendiri. Di sentuh tiap kartu punya tombolnya sendiri, dan ambang tahan
-- tidak dipakai sama sekali.
--
-- Yang tetap butuh tahan cuma lemparan, karena lamanya tahan ITULAH jauhnya
-- lemparan. Di sana tidak ada cara lain.

-- Serangan ringan, berat, dan tombol F. Satu ketukan, satu serangan.
function InputController.useSlot(slot: string)
	if slot ~= "light" and slot ~= "heavy" and slot ~= "support" then
		return
	end
	send(slot, 0)
end

function InputController.pressRanged()
	rightPressedAt = os.clock()
end

function InputController.releaseRanged()
	releaseRight(os.clock())
end

function InputController.start()
	if started then
		return
	end
	started = true

	-- Kartu kemampuan di HUD bawah jadi tombol di layar sentuh, dan tombol itu
	-- memanggil fungsi di atas. Dipasang dari sini, bukan di-require dari
	-- sana: file itu tidak boleh tahu apa-apa soal file ini.
	AbilityBarController.bindTouch({
		useSlot = InputController.useSlot,
		pressRanged = InputController.pressRanged,
		releaseRanged = InputController.releaseRanged,
	})

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		-- `processed` true berarti input sudah dipakai UI. Tanpa penjagaan
		-- ini, tiap klik tombol di panel ikut menyerang.
		if processed then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			leftPressedAt = os.clock()
			leftHeavySent = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			rightPressedAt = os.clock()
		elseif input.KeyCode == Enum.KeyCode.F then
			send("support", 0)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		local now = os.clock()
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			releaseLeft(now)
		elseif
			input.UserInputType == Enum.UserInputType.MouseButton2
			-- Jari yang terangkat DI MANA PUN ikut melepaskan isian lemparan,
			-- bukan cuma jari yang terangkat tepat di atas kartunya. Jari yang
			-- tergelincir keluar dari kartu sambil menahan tidak pernah memicu
			-- `MouseButton1Up` milik kartu itu, dan tanpa ini isiannya
			-- menggantung: lemparan berikutnya berangkat dengan isian yang
			-- dikumpulkan setengah menit sebelumnya.
			--
			-- Tidak menyentuh PC sama sekali: di sana tipe input ini tidak
			-- pernah datang.
			or input.UserInputType == Enum.UserInputType.Touch
		then
			releaseRight(now)
		end
	end)

	RunService.RenderStepped:Connect(function()
		stepShoulderLock()

		local pressedAt = leftPressedAt
		if pressedAt ~= nil and not leftHeavySent then
			if os.clock() - pressedAt >= Abilities.HOLD_SECONDS then
				leftHeavySent = true
				send("heavy", 0)
			end
		end
	end)

	-- Karakter baru lahir dengan `AutoRotate` menyala dan tanpa offset bahu;
	-- keduanya dipasang ulang oleh loop di atas pada frame berikutnya, jadi
	-- tidak ada yang perlu dilakukan di sini selain melepas keadaan tombol
	-- yang tertinggal. Tombol yang masih "tertekan" saat pemain mati akan
	-- mengirim serangan ringan di detik pertama dia hidup lagi.
	localPlayer.CharacterAdded:Connect(function()
		leftPressedAt = nil
		leftHeavySent = false
		rightPressedAt = nil
	end)
end

return InputController
