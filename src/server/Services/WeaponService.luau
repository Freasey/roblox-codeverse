--!strict
-- WeaponService.luau: senjata yang terlihat di tangan pemain.
--
-- Dibangun di SERVER, dengan alasan yang sama seperti CharacterService:
-- senjata yang dibuat client hanya ada di layar client itu sendiri, dan
-- seluruh gunanya, melihat senjata apa yang dipegang rekan setim, justru
-- hilang.
--
-- Senjata yang dipasang diambil dari `ProgressionRules.equippedWeapon`, pintu
-- yang sama persis yang dipakai CombatService untuk menentukan damage. Itu
-- syarat, bukan kerapian: kalau keduanya membaca data dengan caranya sendiri,
-- suatu hari pemain akan memegang Patch Wrench di layar sambil menembak
-- sejauh 60 stud, dan tidak ada yang bisa menebak mana dari keduanya yang
-- benar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Families = require(Shared.Modules.Families)
local WeaponVisuals = require(Shared.Modules.WeaponVisuals)
local Weapons = require(Shared.Modules.Weapons)

local WeaponService = {}

local started = false

-- Bentuk senjata pemain, milik FormService. Disuntik dan bukan di-require
-- dengan alasan yang sama seperti di CombatService -- dan karena keduanya
-- WAJIB membaca jawaban yang sama: kalau model di tangan dan damage dihitung
-- dari dua sumber yang berbeda, suatu hari pemain akan memegang palu sambil
-- memukul sekencang wrench, dan tidak ada cara menebak mana yang benar.
local weaponSource: (number) -> string = function(_userId: number)
	return "weapon_starter"
end

function WeaponService.setWeaponSource(fn: (number) -> string)
	weaponSource = fn
end

local CONTAINER_NAME = "Weapon"
local HAND_NAME = "RightHand"

-- Senjata yang terpasang sekarang, per pemain. Dipakai untuk tahu kapan model
-- perlu dibangun ulang: membangun ulang tiap pemeriksaan berarti senjata
-- berkedip hilang-muncul dua kali per detik.
local equipped: { [number]: string } = {}

local SHAPES: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
}

local function handOf(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local hand = character:FindFirstChild(HAND_NAME)
	if hand ~= nil and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

local function buildPiece(hand: BasePart, piece: WeaponVisuals.Piece, parent: Model)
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

	-- Sama seperti aksesori karakter: tidak bermassa, tidak menabrak, tidak
	-- tertangkap raycast. Yang terakhir paling penting di sini, laras
	-- senapan menjulur 4 stud di depan pemain, dan kalau dia bisa kena
	-- raycast, bidikan rekan setim yang menembak melewati bahu pemain lain
	-- akan berhenti di senjatanya.
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Anchored = false

	local offset = CFrame.new(piece.offset)
	local rotation = piece.rotation
	if rotation ~= nil then
		offset = offset
			* CFrame.Angles(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
	end

	-- Posisikan dulu, baru dilas. WeldConstraint mengunci jarak yang berlaku
	-- saat dia dibuat.
	part.CFrame = hand.CFrame * offset
	part.Parent = parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = part
	weld.Parent = part
end

local function clearWeapon(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	local existing = character:FindFirstChild(CONTAINER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
end

local function buildWeapon(player: Player, weaponId: string): boolean
	local hand = handOf(player)
	if hand == nil then
		return false
	end
	local character = player.Character
	if character == nil then
		return false
	end

	local visual = WeaponVisuals.get(weaponId)
	if visual == nil then
		-- Senjata yang sudah ada di Weapons.luau tapi belum punya bentuk di
		-- WeaponVisuals.luau dipegang sebagai bentuk dasar, bukan dibiarkan
		-- kosong: tangan kosong terbaca sebagai senjata yang hilang, bukan
		-- sebagai model yang belum dibuat.
		--
		-- Keempat bentuk arena -- Wrench, palu, rod, perisai -- sudah punya
		-- bentuknya sendiri sejak 1 Desember 2026. Enam bentuk keluarga Pistol
		-- dan Granat BELUM: modelnya sedang dikerjakan terpisah
		-- (`docs/DESAIN_MODEL_PISTOL_GRANAT.md`), jadi cabang ini memang
		-- diambil untuk mereka hari ini.
		--
		-- Dan cadangannya bentuk dasar KELUARGANYA SENDIRI, bukan Patch Wrench.
		-- Bedanya terasa: pemain Pistol yang bentuknya belum punya model akan
		-- memegang Packet Rifle, bukan tiba-tiba memegang kunci pas yang tidak
		-- pernah dia pilih. Yang pertama terbaca sebagai "model barunya belum
		-- jadi", yang kedua terbaca sebagai "senjataku hilang".
		visual = WeaponVisuals.get(Families.starterOf(Families.ofOrDefault(weaponId)))
	end
	if visual == nil then
		-- Senjata tanpa bentuk tidak menggagalkan apa pun; pemain cuma
		-- bertangan kosong. Warn-nya menyebut id-nya supaya ketahuan saat
		-- senjata baru ditambahkan ke Weapons.luau tapi lupa ke WeaponVisuals.
		warn(string.format("[%s] senjata '%s' belum punya bentuk", Config.GAME_NAME, weaponId))
		return false
	end

	clearWeapon(player)

	local model = Instance.new("Model")
	model.Name = CONTAINER_NAME

	for _, piece in visual.pieces do
		buildPiece(hand, piece, model)
	end

	model.Parent = character

	-- Dua atribut ini yang dibaca client: `Weapon` untuk tahu senjata apa,
	-- `WeaponKind` untuk tahu animasi serangan mana yang harus diputar.
	-- Client bisa saja menyimpulkan kind dari id lewat WeaponVisuals sendiri,
	-- tapi menuliskannya di sini berarti satu tempat yang memutuskan, dan
	-- id senjata yang suatu hari tidak ada di WeaponVisuals tidak membuat
	-- animasinya diam-diam salah.
	character:SetAttribute("Weapon", weaponId)
	character:SetAttribute("WeaponKind", visual.kind)
	return true
end

-- Senjata yang SEHARUSNYA dipegang pemain sekarang.
local function intendedWeapon(player: Player): string?
	return weaponSource(player.UserId)
end

-- Model senjatanya masih benar-benar ada di karakter?
--
-- Dulu pemeriksaan berkala cuma membandingkan id: kalau `equipped` bilang
-- "weapon_starter" dan yang diinginkan juga "weapon_starter", dia pulang tanpa
-- melihat apa pun. Artinya model yang HILANG setelah terpasang tidak pernah
-- dibangun ulang -- pembukuannya masih mengaku senjata itu terpasang, dan
-- pembukuan itu yang dipercaya, bukan karakternya.
--
-- Itu bukan kemungkinan teoretis: apa pun yang menghapus Model `Weapon` atau
-- mengganti `RightHand` setelah senjata dilas (respawn yang lolos, rig yang
-- dirakit ulang, aksesori yang menyusul) akan meninggalkan pemain bertangan
-- kosong selamanya sampai dia mati. Sekarang karakter yang jadi sumber
-- kebenaran, dan `equipped` cuma jadi cara menghindari membangun ulang dua
-- kali per detik tanpa alasan.
local function weaponPresent(player: Player): boolean
	local character = player.Character
	if character == nil then
		return false
	end
	return character:FindFirstChild(CONTAINER_NAME) ~= nil
end

local function refresh(player: Player, force: boolean)
	local weaponId = intendedWeapon(player)
	if weaponId == nil then
		return
	end
	if not force and equipped[player.UserId] == weaponId then
		if weaponPresent(player) then
			return
		end
		-- Pembukuan bilang terpasang, karakternya bilang tidak. Dibangun ulang
		-- DAN dicatat: penyembuhan diam-diam adalah cara paling rapi untuk
		-- mengubur penyebabnya selamanya. Selama pesan ini tidak pernah
		-- muncul, tidak ada yang menghapus model setelah terpasang.
		warn(
			string.format(
				"[%s] model senjata %s hilang dari karakter; dibangun ulang",
				Config.GAME_NAME,
				player.Name
			)
		)
	end
	if buildWeapon(player, weaponId) then
		equipped[player.UserId] = weaponId
	else
		-- Gagal membangun berarti pembukuannya harus ikut lupa, kalau tidak
		-- percobaan berikutnya akan dilewati oleh penjaga di atas.
		equipped[player.UserId] = nil
	end
end

function WeaponService.start()
	if started then
		return
	end
	started = true

	local known: { string } = {}
	for id in Weapons do
		table.insert(known, id)
	end
	local ok, err = WeaponVisuals.validate(known)
	if not ok then
		warn(
			string.format("[%s] bentuk senjata tidak lengkap: %s", Config.GAME_NAME, tostring(err))
		)
	end

	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			-- Tangan kanan ditunggu, tidak dibaca sekali. Alasannya persis sama
			-- dengan yang ditulis panjang di CharacterAnimatorController: rig
			-- R15 dirakit bertahap, dan membaca sekali pada CharacterAdded
			-- hampir selalu terlalu cepat.
			if character:FindFirstChild(HAND_NAME) == nil then
				if character:WaitForChild(HAND_NAME, 10) == nil then
					-- Dulu ini pulang diam-diam, dan itu kenapa "senjatanya kok
					-- tidak ada" tidak meninggalkan satu baris pun di Output.
					-- Rig R6 tidak punya `RightHand` sama sekali, jadi pesan
					-- ini juga yang akan menjawabnya kalau suatu hari ada
					-- pemain yang masuk dengan rig itu.
					warn(
						string.format(
							"[%s] %s tidak punya %s setelah 10 detik; senjata tidak dipasang",
							Config.GAME_NAME,
							player.Name,
							HAND_NAME
						)
					)
					return
				end
			end
			equipped[player.UserId] = nil
			refresh(player, true)
		end)

		local current = player.Character
		if current ~= nil then
			task.spawn(refresh, player, true)
		end
	end

	Players.PlayerAdded:Connect(hook)
	for _, player in Players:GetPlayers() do
		hook(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		equipped[player.UserId] = nil
	end)

	-- Pemeriksaan berkala dua kali per detik.
	--
	-- Diperiksa berkala, BUKAN disambung ke sinyal, karena sinyal itu tidak
	-- ada: `PlayerDataService` cuma menyiarkan `onLoaded`, dan penggantian
	-- senjata ditulis `MatchService` langsung ke data lewat `update`. Menambah
	-- sinyal baru berarti menyentuh dua service yang sudah bekerja hanya untuk
	-- mengganti model di tangan, sementara memeriksa satu field untuk empat
	-- pemain, dua kali per detik, harganya praktis nol.
	--
	-- Konsekuensinya jujur: senjata di tangan bisa tertinggal sampai setengah
	-- detik setelah pemain menggantinya di lobby. Tidak ada yang mengambil
	-- keputusan dari model itu, jadi keterlambatan segitu tidak berakibat apa
	-- pun selain terlihat.
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator < 0.5 then
			return
		end
		accumulator = 0
		for _, player in Players:GetPlayers() do
			refresh(player, false)
		end
	end)
end

return WeaponService
