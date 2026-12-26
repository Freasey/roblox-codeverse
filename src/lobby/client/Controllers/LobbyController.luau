--!strict
-- LobbyController.luau — layar LOADOUT: tiga senjata sebagai kartu 3D, satu
-- panel detail, dan dua aksi (pakai, dapatkan).
--
-- Tiga hal yang dulu ada di panel ini SUDAH PINDAH ke `RoomController`, dan
-- bukan karena kerapian tata letak: ketiganya milik room, bukan milik pemain.
--   * Tombol Ready -- sekarang siap berarti siap untuk ROOM, dan room bisa
--     berisi orang dari server lobby lain.
--   * Pilihan tingkat kesulitan -- sekarang ditentukan HOST saat membuat room,
--     sekali, untuk semua anggotanya. Tidak ada lagi voting.
--   * Baris "Match baru jalan kalau semua pemain siap" -- syaratnya bukan lagi
--     semua pemain di server, melainkan semua anggota room.
--
-- Yang tersisa di sini murni milik satu pemain dan tidak dipengaruhi siapa pun:
-- senjata mana yang dia pakai, dan senjata mana yang sudah dia miliki.
--
-- KENAPA TIDAK ADA TOMBOL UPGRADE DI SINI
--
-- Mockup menu menggambar tombol "Upgrade 50 koin" di panel detail, dan
-- catatannya sendiri menandai itu sebagai hal yang belum diputuskan. Yang
-- berlaku di game ini: yang tumbuh di dalam match bentuk senjatanya, lewat
-- lima pilihan stat tanpa mata uang apa pun (`FormRules`), dan dimulai ulang
-- tiap match. Tidak ada level senjata permanen yang bisa dinaikkan dari lobby.
-- Koin lobby dipakai untuk MEMBELI dan CRAFT senjata, bukan menaikkan level.
--
-- Versi panel ini sebelumnya menggambar tombol "Upgrade <harga>" yang
-- menghitung harganya dengan benar, lengkap dengan "Pilih alur" dan "Level
-- maks" -- tapi penangan kliknya dimulai dengan `if ProfileStore.owns(weaponId)
-- then return`. Jadi tombolnya terlihat hidup, harganya masuk akal, dan
-- menekannya tidak melakukan apa pun. Yang dibangun di sini tidak punya tombol
-- itu sama sekali, dan kalimat "upgrade-nya di dalam match" berdiri di tempat
-- yang dulu ditempatinya -- karena pertanyaan "di mana saya menaikkan senjata"
-- harus punya jawaban, dan jawabannya bukan tombol yang diam.
--
-- Semua tombol di sini cuma mengirim NIAT (`SetRoomLoadout`, `BuyWeapon`,
-- `CraftWeapon`) dengan id saja. Harga, syarat, dan hasilnya diputuskan server
-- (bagian 1.2). Yang ditampilkan di sini dibaca dari modul shared yang sama
-- dengan server (`Weapons`, `Balance`, `ProgressionRules`) plus cache data
-- pemain di `ProfileStore`.
--
-- Kalau cache itu ketinggalan, yang terjadi paling buruk adalah tombol
-- terlihat aktif lalu aksinya ditolak server dengan alasan yang jelas lewat
-- `ActionResult` -- bukan progres yang salah.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Balance = require(Shared.Modules.Balance)
local Config = require(Shared.Config)
local ProgressionRules = require(Shared.Modules.ProgressionRules)
local Types = require(Shared.Modules.Types)
local Remotes = require(Shared.Remotes)
local Weapons = require(Shared.Modules.Weapons)
local Abilities = require(Shared.Modules.Abilities)
local Families = require(Shared.Modules.Families)
local FormRules = require(Shared.Modules.FormRules)
local WeaponLore = require(Shared.Modules.WeaponLore)

local Common = script.Parent.Parent.Common
local Icons = require(Common.Icons)
local MenuKit = require(Common.MenuKit)
local ProfileStore = require(Common.ProfileStore)
local WeaponViewport = require(Common.WeaponViewport)
local WeaponVisuals = require(Shared.Modules.WeaponVisuals)

local MenuController = require(script.Parent.MenuController)

local LobbyController = {}

local CONTENT_WIDTH = 1180
local CONTENT_TOP = 70
local CONTENT_HEIGHT = 600
local DETAIL_WIDTH = 380
local PANEL_GAP = 18
local MAIN_WIDTH = CONTENT_WIDTH - DETAIL_WIDTH - PANEL_GAP

-- Urutan tampil dipatok di sini, bukan dari iterasi tabel: urutan iterasi
-- tabel Luau tidak dijamin, jadi tanpa daftar ini susunan kartu bisa berbeda
-- tiap kali client dibuka.
-- Senjata yang ditawarkan di Loadout.
--
-- Ketiganya kembali, dan sekarang pilihannya BERARTI.
--
-- Sebelum ini cuma ada satu kartu. Alasannya bukan selera: arena tidak lagi
-- membaca senjata dari data pemain, senjata di sana lahir dari lima pilihan
-- stat, dan waktu itu cuma keluarga Wrench yang punya kemampuan untuk sistem
-- itu. Menampilkan Packet Rifle sebagai kartu yang bisa dipakai berarti
-- menjanjikan sesuatu yang tidak akan terjadi: pemain memilihnya, berangkat,
-- lalu memegang wrench tanpa satu pun pesan.
--
-- Sekarang ketiganya adalah PANGKAL KELUARGA (`Families.luau`), masing-masing
-- dengan empat kemampuannya sendiri dan tiga bentuk wave 5-nya sendiri. Jadi
-- janji yang dulu tidak bisa ditepati sekarang ditepati seluruhnya.
local WEAPON_ORDER = { "weapon_starter", "weapon_ranged", "weapon_boss_a" }

local CARD_WIDTH = (MAIN_WIDTH - 48 - 28) // 3
local CARD_HEIGHT = 232

-- Batas atas batang statistik. Dipakai HANYA untuk panjang batang, tidak
-- pernah untuk angka yang ditampilkan -- angkanya datang dari `Balance`.
-- Dipisah supaya menyeimbangkan damage tidak diam-diam membuat batangnya
-- meluber keluar panel.
local DAMAGE_SCALE = 50
local RANGE_SCALE = 120

-- Warna khas tiap senjata, dipakai untuk garis bawah kartu dan cahaya di
-- belakangnya. Murni presentasi: tidak ada satu pun angka balancing di sini.
local WEAPON_TINT: { [string]: Color3 } = {
	weapon_starter = MenuKit.CYAN,
	weapon_ranged = MenuKit.BLUE_HOVER,
	weapon_boss_a = MenuKit.PINK,
}

-- Kalimat yang menjelaskan peran tiap senjata. Teks presentasi, jadi dia
-- tinggal di controller dan bukan di `Weapons.luau` -- modul itu dibaca server
-- juga, dan server tidak punya urusan dengan kalimat pemasaran.
local WEAPON_BLURB: { [string]: string } = {
	weapon_starter = "Senjata jarak dekat. Pukulan kuat untuk monster yang sudah masuk alur kamu.",
	weapon_ranged = "Tembakan cepat jarak jauh. Damage kecil tapi aman dari kejauhan.",
	weapon_boss_a = "Lemparan jarak jauh dengan damage terbesar. Cocok untuk gerombolan monster.",
}

-- Aksi yang balasannya milik layar ini. `ActionResult` dipakai bersama layar
-- room, jadi tanpa daftar ini penolakan "Room sudah penuh" ikut muncul di
-- sini.
local OWN_ACTIONS: { [string]: true } = {
	SetRoomLoadout = true,
	BuyWeapon = true,
	CraftWeapon = true,
}

type WeaponCard = {
	root: TextButton,
	stroke: UIStroke,
	view: WeaponViewport.Handle,
	name: TextLabel,
	detail: TextLabel,
	equipped: TextLabel,
}

type StatRow = {
	value: TextLabel,
	bar: MenuKit.Bar,
}

local started = false

local cards: { [string]: WeaponCard } = {}
local detailView: WeaponViewport.Handle? = nil
local loreModal: MenuKit.Modal? = nil
local loreTitle: TextLabel? = nil
local loreTerm: TextLabel? = nil
local loreReal: TextLabel? = nil
local loreSolution: TextLabel? = nil
local loreFact: TextLabel? = nil
local loreButton: TextButton? = nil

type EvoCard = {
	view: WeaponViewport.Handle,
	name: TextLabel,
	clue: TextLabel,
}

local evoModal: MenuKit.Modal? = nil
local evoCards: { [string]: EvoCard } = {}
-- Baris di bawah judul modal Evolusi. Disimpan karena isinya menyebut nama
-- senjata pangkal keluarga yang sedang dipilih, jadi dia ikut berubah tiap
-- pemain berpindah kartu di Loadout.
local evoSubtitle: TextLabel? = nil
local detailName: TextLabel? = nil
local detailBlurb: TextLabel? = nil
local statDamage: StatRow? = nil
local statRange: StatRow? = nil
local statPaths: StatRow? = nil
local equipButton: MenuKit.Button? = nil
local actionButton: MenuKit.Button? = nil
local detailNote: TextLabel? = nil

-- Senjata yang sedang DILIHAT, belum tentu yang dipakai. Dua hal yang berbeda,
-- dan memisahkannya yang membuat pemain bisa membaca stat senjata yang belum
-- dia miliki sebelum memutuskan membelinya.
local viewing = "weapon_starter"

local function weaponLevelOne(def: Types.WeaponDef): number
	local stats = Balance.weaponStats(def, { level = 1, path = "none" })
	return math.floor(stats.damage + 0.5)
end

-- --------------------------------------------------------------------------
-- Menggambar
-- --------------------------------------------------------------------------

local function acquireText(weaponId: string): string
	local def = Weapons[weaponId]
	if def == nil then
		return ""
	end
	if def.acquire.method == "buy" then
		return string.format("Belum dimiliki · %d koin", def.acquire.coinCost or 0)
	end
	if def.acquire.method == "craft" then
		local parts: { string } = {}
		local needed: { [string]: number } = def.acquire.materials or {}
		for materialId, amount in needed do
			table.insert(
				parts,
				string.format("%s %d/%d", materialId, ProfileStore.getMaterial(materialId), amount)
			)
		end
		-- Diurutkan supaya daftar materialnya tidak bertukar tempat tiap kali
		-- layar digambar ulang: urutan iterasi tabel Luau tidak dijamin.
		table.sort(parts)
		return "Craft: " .. table.concat(parts, ", ")
	end
	return "Belum dimiliki"
end

local function render()
	local name = detailName
	local blurb = detailBlurb
	local damage = statDamage
	local range = statRange
	local paths = statPaths
	local equip = equipButton
	local action = actionButton
	local note = detailNote
	if
		name == nil
		or blurb == nil
		or damage == nil
		or range == nil
		or paths == nil
		or equip == nil
		or action == nil
		or note == nil
	then
		return
	end

	local data = ProfileStore.get()

	-- Dua daftar kepemilikan, dan bedanya penting. `equippable` lewat
	-- `ProgressionRules.ownedWeapons`, pintu yang sama yang dipakai server
	-- untuk menerima `SetRoomLoadout` -- jadi tombol Pakai hidup tepat kalau
	-- server akan menerimanya, termasuk saat `Config.DEV_ALL_WEAPONS` hidup.
	-- Baris beli/craft di bawah tetap memakai `ProfileStore.owns`, yang
	-- membaca `data.weapons` sungguhan: kalau dia ikut flag dev, senjata yang
	-- belum dibeli akan menampilkan "sudah dimiliki" alih-alih tombol Beli
	-- yang benar.
	local equippable: { [string]: Types.WeaponSave } = {}
	if data ~= nil then
		equippable = ProgressionRules.ownedWeapons(data, Weapons, Config.DEV_ALL_WEAPONS)
	end

	for weaponId, card in cards do
		local def = Weapons[weaponId]
		if def == nil then
			continue
		end
		local isEquipped = data ~= nil and data.equippedWeapon == weaponId
		local selected = viewing == weaponId

		card.stroke.Color = if selected then MenuKit.BLUE else Color3.fromRGB(255, 255, 255)
		card.stroke.Transparency = if selected then 0 else 0.94
		card.equipped.Visible = isEquipped
		card.name.Text = def.name
		card.detail.Text = if ProfileStore.owns(weaponId)
			then string.format(
				"damage %d · %s",
				weaponLevelOne(def),
				if def.kind == "melee" then "jarak dekat" else "jarak jauh"
			)
			else acquireText(weaponId)
	end

	local def = Weapons[viewing]
	if def == nil then
		return
	end

	local view = detailView
	if view ~= nil then
		WeaponViewport.setWeapon(view, viewing)
	end

	name.Text = def.name
	blurb.Text = WEAPON_BLURB[viewing] or ""

	local damageValue = weaponLevelOne(def)
	damage.value.Text = tostring(damageValue)
	MenuKit.setBar(damage.bar, damageValue / DAMAGE_SCALE)

	range.value.Text = string.format("%d stud", def.range)
	MenuKit.setBar(range.bar, def.range / RANGE_SCALE)

	paths.value.Text = string.format("%d alur", #def.paths)
	MenuKit.setBar(paths.bar, #def.paths / 3)

	local owned = ProfileStore.owns(viewing)
	local isEquipped = data ~= nil and data.equippedWeapon == viewing

	MenuKit.setText(equip, if isEquipped then "Sedang dipakai" else "Pakai")
	MenuKit.setEnabled(equip, equippable[viewing] ~= nil and not isEquipped)

	local context: ProgressionRules.Context = {
		state = ProgressionRules.ALLOWED_STATE,
		data = data :: any,
	}

	if owned then
		-- Senjata yang sudah dimiliki tidak punya aksi apa pun di lobby.
		-- Tombolnya dimatikan DAN diberi teks yang menjelaskan kenapa, bukan
		-- disembunyikan: tombol yang hilang membuat tata letak panel berubah
		-- tiap kali pemain memilih senjata lain.
		MenuKit.setText(action, "Sudah dimiliki")
		MenuKit.setEnabled(action, false)
	elseif data == nil then
		MenuKit.setText(action, "Memuat data...")
		MenuKit.setEnabled(action, false)
	elseif def.acquire.method == "buy" then
		MenuKit.setText(action, string.format("Beli %d koin", def.acquire.coinCost or 0))
		MenuKit.setEnabled(action, (ProgressionRules.canBuy(def, context)))
	elseif def.acquire.method == "craft" then
		MenuKit.setText(action, "Craft")
		MenuKit.setEnabled(action, (ProgressionRules.canCraft(def, context)))
	else
		MenuKit.setText(action, "Tidak tersedia")
		MenuKit.setEnabled(action, false)
	end

	note.Text = if owned
		then "Upgrade senjata ini dilakukan di dalam match, tiap jeda wave."
		else acquireText(viewing)

	local lore = loreButton
	if lore ~= nil then
		-- Dimatikan, bukan disembunyikan, untuk senjata yang belum punya teks:
		-- tombol yang hilang membuat tata letak panel berubah tiap kali pemain
		-- memilih senjata lain. Alasan yang sama dipakai tombol aksi di atas.
		--
		-- Diurus tangan dan bukan lewat `MenuKit.setEnabled`, karena fungsi itu
		-- mengembalikan warna ke warna gayanya -- dan lencana ini justru dibuat
		-- karena tidak ada satu pun gaya MenuKit yang cocok untuknya.
		local has = WeaponLore.has(viewing)
		lore.Active = has
		lore.Selectable = has
		lore.BackgroundTransparency = if has then 0 else 0.6
		lore.TextTransparency = if has then 0 else 0.6

		local glow = lore.Parent and lore.Parent:FindFirstChild("LoreGlow")
		if glow ~= nil and glow:IsA("GuiObject") then
			glow.Visible = has
		end
	end
end

-- --------------------------------------------------------------------------
-- Membangun
-- --------------------------------------------------------------------------

local function buildCard(parent: Instance, weaponId: string, index: number)
	local def = Weapons[weaponId]
	if def == nil then
		return
	end
	local tint = WEAPON_TINT[weaponId] or MenuKit.BLUE

	local button = Instance.new("TextButton")
	button.Name = "Card_" .. weaponId
	button.LayoutOrder = index
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundColor3 = MenuKit.CARD
	button.BorderSizePixel = 0
	button.ClipsDescendants = true
	button.Parent = parent
	MenuKit.corner(button, MenuKit.R_LG)
	local stroke = MenuKit.stroke(button, 0.94)
	stroke.Thickness = 2

	local glow = MenuKit.glow(button, "Glow", tint)
	glow.AnchorPoint = Vector2.new(0.5, 0)
	glow.Position = UDim2.new(0.5, 0, 0, -20)
	glow.Size = UDim2.fromOffset(160, 170)

	-- Garis tipis berwarna di dasar kartu. Satu-satunya penanda yang
	-- membedakan ketiga senjata saat dilihat dari jauh, dan dia memakai warna
	-- yang sama dengan cahaya di belakangnya supaya kartunya terbaca sebagai
	-- satu benda.
	local underline = Instance.new("Frame")
	underline.Name = "Underline"
	underline.AnchorPoint = Vector2.new(0, 1)
	underline.Position = UDim2.fromScale(0, 1)
	underline.Size = UDim2.new(1, 0, 0, 3)
	underline.BackgroundColor3 = tint
	underline.BorderSizePixel = 0
	underline.ZIndex = 3
	underline.Parent = button

	local viewHolder = Instance.new("Frame")
	viewHolder.Name = "View"
	viewHolder.BackgroundTransparency = 1
	viewHolder.AnchorPoint = Vector2.new(0.5, 0)
	viewHolder.Position = UDim2.new(0.5, 0, 0, 18)
	viewHolder.Size = UDim2.fromOffset(96, 96)
	viewHolder.ZIndex = 2
	viewHolder.Parent = button
	local view = WeaponViewport.new(viewHolder, 96)
	-- Senjatanya dipasang SEKARANG, sekali, bukan di render(). Kartu tidak
	-- pernah berganti senjata seumur hidupnya -- yang berganti cuma kartu mana
	-- yang sedang dipilih. Versi pertama file ini melewatkan baris ini sama
	-- sekali dan ketiga kartu tampil sebagai lingkaran cahaya kosong.
	WeaponViewport.setWeapon(view, weaponId)

	local equipped = MenuKit.badge(button, "Equipped", "DIPAKAI", "neutral")
	equipped.BackgroundColor3 = MenuKit.GREEN
	equipped.TextColor3 = Color3.fromRGB(6, 48, 27)
	equipped.BackgroundTransparency = 0
	equipped.AnchorPoint = Vector2.new(1, 0)
	equipped.Position = UDim2.new(1, -10, 0, 10)
	equipped.Visible = false
	equipped.ZIndex = 3

	local name = MenuKit.body(button, "Name", def.name)
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Position = UDim2.new(0.5, 0, 1, -48)
	name.Size = UDim2.new(1, -16, 0, 20)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 15
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.ZIndex = 2

	local detail = MenuKit.sub(button, "Detail", "")
	detail.AnchorPoint = Vector2.new(0.5, 1)
	detail.Position = UDim2.new(0.5, 0, 1, -12)
	detail.Size = UDim2.new(1, -20, 0, 34)
	detail.TextSize = 12
	detail.TextXAlignment = Enum.TextXAlignment.Center
	detail.ZIndex = 2

	button.Activated:Connect(function()
		viewing = weaponId
		render()
	end)

	cards[weaponId] = {
		root = button,
		stroke = stroke,
		view = view,
		name = name,
		detail = detail,
		equipped = equipped,
	}
end

local function buildStat(parent: Instance, title: string, top: number): StatRow
	local row = Instance.new("Frame")
	row.Name = "Stat_" .. title
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, top)
	row.Size = UDim2.new(1, 0, 0, 34)
	row.Parent = parent

	local label = MenuKit.label(row, "Name", title)
	label.Size = UDim2.new(0.5, 0, 0, 18)
	label.TextSize = 13

	local value = MenuKit.body(row, "Value", "")
	value.AnchorPoint = Vector2.new(1, 0)
	value.Position = UDim2.fromScale(1, 0)
	value.Size = UDim2.new(0.5, 0, 0, 18)
	value.Font = Enum.Font.GothamBold
	value.TextSize = 13
	value.TextXAlignment = Enum.TextXAlignment.Right

	local bar = MenuKit.bar(row, "Bar")
	bar.root.Position = UDim2.fromOffset(0, 24)

	return { value = value, bar = bar }
end

-- --------------------------------------------------------------------------
-- Modal "Apa ini di dunia nyata?"
-- --------------------------------------------------------------------------
--
-- Nama senjata di game ini bukan hiasan: Patch, Hotfix, Debug, dan Firewall
-- semuanya istilah yang dipakai tim IT setiap hari. Teksnya tinggal di
-- `WeaponLore.luau` di Shared, dan yang di sini cuma wadahnya.
--
-- Isinya diisi SAAT DIBUKA, bukan saat dibangun: pemain bisa berganti senjata
-- yang dilihat berkali-kali sebelum menekan tombolnya sekali.

local LORE_WIDTH = 560
-- TINGGINYA DIHITUNG DARI ISINYA, BUKAN DIKIRA-KIRA.
--
-- Versi pertama memakai 460 dan itu salah dengan cara yang tidak kelihatan
-- dari kode: padding 28 di dua sisi memakan 56 piksel, jadi ruang isi
-- sebenarnya cuma 404 -- sementara paragraf terakhir berakhir di 404 dan
-- tombol Tutup, yang berlabuh ke dasar, menempati 360..404. Keduanya menumpuk,
-- dan yang terlihat adalah fakta yang terpotong separuh di belakang tombol.
--
-- Angka di bawah ini jumlah dari tata letaknya: paragraf terakhir berakhir di
-- 404, tombol butuh 44 plus jarak 16, lalu padding dua sisi.
local LORE_CONTENT_BOTTOM = 404
local LORE_CLOSE_HEIGHT = 44
local LORE_PAD = 28
local LORE_HEIGHT = LORE_CONTENT_BOTTOM + 16 + LORE_CLOSE_HEIGHT + LORE_PAD * 2

local function loreSection(parent: Instance, name: string, top: number, text: string)
	local label = MenuKit.label(parent, name, text)
	label.Position = UDim2.fromOffset(0, top)
	label.Size = UDim2.new(1, 0, 0, 16)
	label.TextSize = 12
	label.TextColor3 = MenuKit.CYAN
end

local function loreBody(parent: Instance, name: string, top: number, height: number): TextLabel
	local label = MenuKit.body(parent, name, "")
	label.Position = UDim2.fromOffset(0, top)
	label.Size = UDim2.new(1, 0, 0, height)
	label.TextSize = 14
	label.TextWrapped = true
	label.TextYAlignment = Enum.TextYAlignment.Top
	return label
end

-- Lencana tanda seru.
--
-- Dibangun tangan dan bukan lewat `MenuKit.button`, karena ketiga gaya yang
-- disediakan MenuKit justru salah untuk tombol ini. `ghost` memakai warna
-- kartu dengan teks redup -- itu yang dipakai versi pertama, dan hasilnya
-- menyatu dengan latar sampai nyaris tidak terlihat. `primary` biru, warna
-- yang sudah dipakai tombol Pakai dan seluruh menu, jadi dia hilang di antara
-- benda lain yang biru. `outline` lebih samar lagi.
--
-- Jadi: bundar, oranye, satu tanda seru. Bundar karena setiap benda lain di
-- panel ini persegi dengan sudut tumpul, dan bentuk yang berbeda tertangkap
-- mata lebih dulu daripada warna yang berbeda. Oranye karena dia satu-satunya
-- warna hangat di layar yang seluruhnya biru.
-- --------------------------------------------------------------------------
-- Evolusi: tiga bentuk wave 5
-- --------------------------------------------------------------------------
--
-- Pemain memulai tiap match dengan Patch Wrench dan, di wave 5, stat yang
-- lebih dulu dipilih tiga kali menentukan bentuk akhirnya. Tiga bentuk itu
-- tidak pernah muncul di lobby sama sekali sampai sekarang -- jadi pemain
-- tidak punya cara tahu mereka ada, apalagi cara memilih yang mana.
--
-- Yang belum pernah dipegang digambar sebagai bayangan hitam, bukan
-- disembunyikan. Tempat kosong tidak mengundang siapa pun; siluet mengundang.
--
-- PETUNJUKNYA KUTIPAN, BUKAN INSTRUKSI.
--
-- Versi pertama menulis "pilih Damage 3 kali dari 5 pilihan sebelum wave 5",
-- dihitung dari `FormRules` supaya angkanya tidak pernah basi. Betul secara
-- teknis dan salah secara rasa: yang terbaca jadi daftar langkah, dan bentuk
-- yang tadinya menunggu dibuka berubah jadi tugas yang tinggal dikerjakan.
--
-- Sekarang yang muncul kutipan dari `WeaponLore`. Dia menyebut WATAK stat
-- yang membukanya -- memukul lebih keras, bergerak lebih cepat, masih berdiri
-- -- tanpa satu angka pun. Tidak ada yang bisa basi karena tidak ada yang
-- disalin dari mana pun.

local EVO_WIDTH = 640
local EVO_PAD = 28
local EVO_CARD_WIDTH = 180
local EVO_CARD_HEIGHT = 230
local EVO_CARD_GAP = 22
local EVO_CARDS_TOP = 96
local EVO_CLOSE_HEIGHT = 44
local EVO_HEIGHT = EVO_CARDS_TOP + EVO_CARD_HEIGHT + 16 + EVO_CLOSE_HEIGHT + EVO_PAD * 2

-- Kartu dibangun KOSONG, dan isinya dipasang `refreshEvoCards`.
--
-- Dulu `formId` dibaca di sini, sekali, saat modal dibuat. Itu benar selama
-- cuma ada satu keluarga senjata. Begitu ada tiga, bentuk yang harus
-- ditampilkan bergantung pada keluarga yang sedang dipilih pemain di Loadout,
-- dan pemain mengganti pilihan itu SESUDAH modal ini dibangun. Kartu yang
-- membaca sekali di awal akan terus memamerkan tiga bentuk Wrench kepada orang
-- yang sudah memilih Granat, tanpa satu pun error.
local function buildEvoCard(parent: Instance, stat: string, index: number): EvoCard
	local card = MenuKit.card(parent, "Evo" .. stat)
	card.Position = UDim2.fromOffset((index - 1) * (EVO_CARD_WIDTH + EVO_CARD_GAP), EVO_CARDS_TOP)
	card.Size = UDim2.fromOffset(EVO_CARD_WIDTH, EVO_CARD_HEIGHT)

	local holder = Instance.new("Frame")
	holder.Name = "View"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 14)
	holder.Size = UDim2.fromOffset(100, 100)
	holder.Parent = card
	local view = WeaponViewport.new(holder, 100)

	local name = MenuKit.heading(card, "Name", "")
	name.Position = UDim2.fromOffset(0, 120)
	name.Size = UDim2.new(1, 0, 0, 22)
	name.TextSize = 16
	name.TextXAlignment = Enum.TextXAlignment.Center

	local clue = MenuKit.sub(card, "Clue", "")
	clue.Position = UDim2.fromOffset(12, 148)
	clue.Size = UDim2.new(1, -24, 0, 70)
	clue.TextSize = 12
	clue.TextWrapped = true
	clue.TextYAlignment = Enum.TextYAlignment.Top
	clue.TextXAlignment = Enum.TextXAlignment.Center

	return { view = view, name = name, clue = clue }
end

local function buildEvoModal(stage: Frame)
	if evoModal ~= nil then
		return
	end

	local modal = MenuKit.modal(stage, "EvoModal", EVO_WIDTH, EVO_HEIGHT)
	MenuKit.padding(modal.panel, EVO_PAD)
	evoModal = modal

	local title = MenuKit.heading(modal.panel, "Title", "Evolusi senjata")
	title.Size = UDim2.new(1, 0, 0, 32)
	title.TextSize = 24

	-- Satu baris saja soal aturannya, dan sengaja tanpa angka. Yang perlu
	-- diketahui pemain di sini cuma bahwa pilihannya sendiri yang menentukan;
	-- berapa kali dan di wave berapa akan dia temukan di arena, tempat
	-- panelnya memang menghitungkannya.
	local sub = MenuKit.sub(
		modal.panel,
		"Sub",
		"Senjata pertamamu tidak bertahan sampai akhir. Peningkatan yang kamu pilih berulang kali di arena yang memutuskan dia jadi apa."
	)
	evoSubtitle = sub
	sub.Position = UDim2.fromOffset(0, 36)
	sub.Size = UDim2.new(1, 0, 0, 40)
	sub.TextWrapped = true
	sub.TextYAlignment = Enum.TextYAlignment.Top

	for index, stat in FormRules.STATS do
		evoCards[stat] = buildEvoCard(modal.panel, stat, index)
	end

	local close = MenuKit.button(modal.panel, "Close", "Tutup", "primary")
	close.root.AnchorPoint = Vector2.new(0, 1)
	close.root.Position = UDim2.fromScale(0, 1)
	close.root.Size = UDim2.new(1, 0, 0, EVO_CLOSE_HEIGHT)
	close.root.Activated:Connect(function()
		modal.overlay.Visible = false
	end)
end

local function refreshEvoCards()
	local data = ProfileStore.get()
	local used = if data ~= nil then (data :: any).formsUsed else nil

	-- Keluarga dibaca dari senjata yang sedang DILIHAT, bukan yang sedang
	-- dipakai. Tiga kartu di bawah ini adalah tiga bentuk KELUARGA ITU, bukan
	-- tiga bentuk yang sama untuk semua orang.
	--
	-- Dulu yang dibaca `data.equippedWeapon`, dan itu salah begitu keduanya
	-- berbeda: lencana EVOLUSI tinggal di panel kanan, panel itu menggambarkan
	-- senjata yang sedang dilihat, dan pemain yang menyorot Packet Rifle sambil
	-- memakai Fork Bomb membuka modal yang menjanjikan tiga bentuk GRANAT.
	-- Tidak ada error, cuma modal yang bercerita tentang senjata lain.
	local family = Families.ofOrDefault(viewing)

	local label = evoSubtitle
	if label ~= nil then
		local def = Families.get(family)
		label.Text = string.format(
			"%s tidak bertahan sampai akhir. Peningkatan yang kamu pilih berulang kali di arena yang memutuskan dia jadi apa.",
			Abilities.nameOf(if def ~= nil then def.starter else "weapon_starter")
		)
	end

	for stat, card in evoCards do
		local formId = Families.formFor(family, stat)
		if formId == nil then
			continue
		end
		local unlocked = type(used) == "table" and used[formId] == true

		-- Bentuk yang belum punya model menampilkan model pangkal keluarganya,
		-- bukan kartu kosong. Alasan yang sama dengan cadangan di WeaponService:
		-- kartu kosong terbaca sebagai layar yang rusak, bukan sebagai model yang
		-- belum dibuat. Enam bentuk Pistol dan Granat memang belum punya model
		-- hari ini (`docs/DESAIN_MODEL_PISTOL_GRANAT.md`).
		local shownId = formId
		if WeaponVisuals.get(shownId) == nil then
			shownId = Families.starterOf(family)
		end
		WeaponViewport.setWeapon(card.view, shownId)
		WeaponViewport.setSilhouette(card.view, not unlocked)

		local entry = WeaponLore.get(formId)

		if unlocked then
			card.name.Text = Abilities.nameOf(formId)
			card.name.TextColor3 = MenuKit.TEXT
			-- Yang sudah terbuka tidak perlu digoda lagi: yang berguna
			-- sekarang istilah IT-nya, bukan kutipannya.
			card.clue.Text = if entry ~= nil then entry.term else ""
			card.clue.TextColor3 = MenuKit.MUTED
		else
			-- Namanya ikut disembunyikan. Nama "Hotfix Hammer" di bawah sebuah
			-- bayangan sudah membocorkan separuh kejutannya, dan yang tersisa
			-- cuma bentuk yang sudah bisa ditebak dari namanya.
			card.name.Text = "? ? ?"
			card.name.TextColor3 = MenuKit.DIM
			card.clue.Text = if entry ~= nil then entry.quote else ""
			card.clue.TextColor3 = MenuKit.CYAN
		end
	end
end

local function showEvo()
	local modal = evoModal
	if modal == nil then
		return
	end
	refreshEvoCards()
	modal.overlay.Visible = true
	MenuKit.pop(modal.panel)
end

-- Lencana EVOLUSI. Sepasang dengan lencana tanda seru di pojok seberangnya,
-- dan sengaja berwarna lain: yang oranye membuka bacaan, yang ini membuka
-- sesuatu yang bisa dikejar.
local function buildEvoBadge(parent: Instance): TextButton
	local glow = MenuKit.glow(parent, "EvoGlow", MenuKit.CYAN)
	glow.AnchorPoint = Vector2.new(0, 0)
	glow.Position = UDim2.fromOffset(-10, -10)
	glow.Size = UDim2.fromOffset(110, 56)

	local badge = Instance.new("TextButton")
	badge.Name = "Evo"
	badge.AnchorPoint = Vector2.new(0, 0)
	badge.Position = UDim2.fromScale(0, 0)
	badge.Size = UDim2.fromOffset(92, 30)
	badge.BackgroundColor3 = MenuKit.CYAN
	badge.BorderSizePixel = 0
	badge.AutoButtonColor = false
	badge.Font = Enum.Font.GothamBold
	badge.Text = "EVOLUSI"
	badge.TextSize = 13
	badge.TextColor3 = MenuKit.DARK_TEXT
	badge.ZIndex = 3
	badge.Parent = parent

	MenuKit.corner(badge, 15)

	badge.MouseEnter:Connect(function()
		if badge.Active then
			badge.BackgroundColor3 = Color3.fromRGB(140, 232, 255)
		end
	end)
	badge.MouseLeave:Connect(function()
		if badge.Active then
			badge.BackgroundColor3 = MenuKit.CYAN
		end
	end)

	return badge
end

local function buildLoreBadge(parent: Instance): TextButton
	-- Cahaya di belakangnya, bukan di tombolnya. Lencana sekecil ini tanpa
	-- cahaya terbaca sebagai titik, bukan sebagai sesuatu yang bisa ditekan.
	local glow = MenuKit.glow(parent, "LoreGlow", MenuKit.ORANGE)
	glow.AnchorPoint = Vector2.new(1, 0)
	glow.Position = UDim2.new(1, 10, 0, -10)
	glow.Size = UDim2.fromOffset(56, 56)

	local badge = Instance.new("TextButton")
	badge.Name = "Lore"
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.fromScale(1, 0)
	badge.Size = UDim2.fromOffset(36, 36)
	badge.BackgroundColor3 = MenuKit.ORANGE
	badge.BorderSizePixel = 0
	badge.AutoButtonColor = false
	badge.Font = Enum.Font.GothamBold
	badge.Text = "!"
	badge.TextSize = 22
	badge.TextColor3 = MenuKit.DARK_TEXT
	badge.ZIndex = 3
	badge.Parent = parent

	-- Radius setengah sisi: itu yang membuat persegi jadi lingkaran, dan
	-- angkanya diturunkan dari ukurannya supaya keduanya tidak bisa berbeda.
	MenuKit.corner(badge, 18)

	badge.MouseEnter:Connect(function()
		if badge.Active then
			badge.BackgroundColor3 = Color3.fromRGB(255, 190, 110)
		end
	end)
	badge.MouseLeave:Connect(function()
		if badge.Active then
			badge.BackgroundColor3 = MenuKit.ORANGE
		end
	end)

	return badge
end

local function buildLoreModal(stage: Frame)
	if loreModal ~= nil then
		return
	end

	local modal = MenuKit.modal(stage, "LoreModal", LORE_WIDTH, LORE_HEIGHT)
	MenuKit.padding(modal.panel, LORE_PAD)
	loreModal = modal

	local title = MenuKit.heading(modal.panel, "Title", "")
	title.Position = UDim2.fromOffset(0, 0)
	title.Size = UDim2.new(1, 0, 0, 30)
	title.TextSize = 24
	loreTitle = title

	local term = MenuKit.sub(modal.panel, "Term", "")
	term.Position = UDim2.fromOffset(0, 32)
	term.Size = UDim2.new(1, 0, 0, 22)
	loreTerm = term

	loreSection(modal.panel, "RealHead", 76, "DI DUNIA NYATA")
	loreReal = loreBody(modal.panel, "Real", 96, 92)

	loreSection(modal.panel, "SolutionHead", 200, "KENAPA INI SOLUSI")
	loreSolution = loreBody(modal.panel, "Solution", 220, 92)

	loreSection(modal.panel, "FactHead", 324, "SATU FAKTA")
	-- 60, bukan 56: faktanya memakan tiga baris pada lebar panel ini, dan tiga
	-- baris 14pt butuh lebih dari 56 piksel.
	local fact = loreBody(modal.panel, "Fact", 344, 60)
	fact.TextColor3 = MenuKit.ORANGE
	loreFact = fact

	local close = MenuKit.button(modal.panel, "Close", "Tutup", "primary")
	close.root.AnchorPoint = Vector2.new(0, 1)
	close.root.Position = UDim2.fromScale(0, 1)
	close.root.Size = UDim2.new(1, 0, 0, LORE_CLOSE_HEIGHT)
	close.root.Activated:Connect(function()
		modal.overlay.Visible = false
	end)
end

local function showLore()
	local modal = loreModal
	local entry = WeaponLore.get(viewing)
	local title = loreTitle
	local term = loreTerm
	local real = loreReal
	local solution = loreSolution
	local fact = loreFact
	if
		modal == nil
		or entry == nil
		or title == nil
		or term == nil
		or real == nil
		or solution == nil
		or fact == nil
	then
		return
	end

	local def = Weapons[viewing]
	title.Text = if def ~= nil then def.name else viewing
	term.Text = entry.term
	real.Text = entry.real
	solution.Text = entry.solution
	fact.Text = entry.fact

	modal.overlay.Visible = true
	MenuKit.pop(modal.panel)
end

local function buildLoadout(stage: Frame)
	local screen = Instance.new("Frame")
	screen.Name = "Loadout"
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromScale(1, 1)
	screen.Parent = stage

	local main = MenuKit.panel(screen, "Main")
	main.AnchorPoint = Vector2.new(0.5, 0)
	main.Position = UDim2.new(0.5, -(DETAIL_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	main.Size = UDim2.fromOffset(MAIN_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(main, 24)

	-- Jejak kembali. Dibangun langsung di sini, bukan lewat helper bersama di
	-- RoomController: dua controller yang saling meminta satu helper kecil
	-- akan jadi require berputar, dan satu baris tombol tidak sebanding dengan
	-- modul ketiga.
	local back = Instance.new("TextButton")
	back.Name = "Back"
	back.Text = ""
	back.AutoButtonColor = false
	back.BackgroundColor3 = MenuKit.CARD
	back.BorderSizePixel = 0
	back.Size = UDim2.fromOffset(36, 36)
	back.Parent = main
	MenuKit.corner(back, 10)
	local backIcon = Icons.slot(back, "back", 18)
	backIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	backIcon.Position = UDim2.fromScale(0.5, 0.5)
	back.Activated:Connect(function()
		MenuController.go("home")
	end)

	local crumb = MenuKit.body(main, "Crumb", "Menu  >  Loadout")
	crumb.Position = UDim2.fromOffset(48, 0)
	crumb.Size = UDim2.new(1, -48, 0, 36)
	crumb.TextColor3 = MenuKit.MUTED
	crumb.TextSize = 14

	local heading = MenuKit.heading(main, "Heading", "Senjata")
	heading.Position = UDim2.fromOffset(0, 52)
	heading.Size = UDim2.new(1, 0, 0, 30)

	local sub = MenuKit.sub(main, "Sub", "Senjatamu berkembang di dalam arena, bukan di sini.")
	sub.Position = UDim2.fromOffset(0, 84)
	sub.Size = UDim2.new(1, 0, 0, 20)

	local grid = Instance.new("Frame")
	grid.Name = "Weapons"
	grid.BackgroundTransparency = 1
	grid.Position = UDim2.fromOffset(0, 118)
	grid.Size = UDim2.new(1, 0, 0, CARD_HEIGHT)
	grid.Parent = main
	MenuKit.grid(grid, Vector2.new(CARD_WIDTH, CARD_HEIGHT), Vector2.new(14, 0))

	for index, weaponId in WEAPON_ORDER do
		buildCard(grid, weaponId, index)
	end

	local info = Instance.new("Frame")
	info.Name = "Info"
	info.AnchorPoint = Vector2.new(0, 1)
	info.Position = UDim2.fromScale(0, 1)
	info.Size = UDim2.new(1, 0, 0, 72)
	info.BackgroundColor3 = MenuKit.PANEL_2
	info.BorderSizePixel = 0
	info.Parent = main
	MenuKit.corner(info, MenuKit.R_MD)
	MenuKit.padding(info, 14)

	local infoText = MenuKit.sub(
		info,
		"Text",
		"Semua orang masuk arena memegang Patch Wrench. Tiap jeda wave kamu "
			.. "memilih satu peningkatan -- HP, kecepatan, atau damage -- dan yang "
			.. "lebih dulu dipilih tiga kali menentukan senjatamu di wave 5."
	)
	infoText.Size = UDim2.fromScale(1, 1)
	infoText.TextSize = 13

	-- Panel detail -----------------------------------------------------------
	local detail = MenuKit.panel(screen, "Detail")
	detail.AnchorPoint = Vector2.new(0.5, 0)
	detail.Position = UDim2.new(0.5, (MAIN_WIDTH + PANEL_GAP) // 2, 0, CONTENT_TOP)
	detail.Size = UDim2.fromOffset(DETAIL_WIDTH, CONTENT_HEIGHT)
	MenuKit.padding(detail, 24)

	local hero = Instance.new("Frame")
	hero.Name = "Hero"
	hero.BackgroundTransparency = 1
	hero.Size = UDim2.new(1, 0, 0, 160)
	hero.Parent = detail

	local heroGlow = MenuKit.glow(hero, "Glow", MenuKit.BLUE)
	heroGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	heroGlow.Position = UDim2.fromScale(0.5, 0.5)
	heroGlow.Size = UDim2.fromOffset(180, 200)

	local heroHolder = Instance.new("Frame")
	heroHolder.Name = "View"
	heroHolder.BackgroundTransparency = 1
	heroHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	heroHolder.Position = UDim2.fromScale(0.5, 0.5)
	heroHolder.Size = UDim2.fromOffset(150, 150)
	heroHolder.ZIndex = 2
	heroHolder.Parent = hero
	detailView = WeaponViewport.new(heroHolder, 150)

	local name = MenuKit.heading(detail, "Name", "")
	name.Position = UDim2.fromOffset(0, 168)
	name.Size = UDim2.new(1, 0, 0, 28)
	name.TextSize = 22
	name.TextXAlignment = Enum.TextXAlignment.Center
	detailName = name

	local blurb = MenuKit.sub(detail, "Blurb", "")
	blurb.Position = UDim2.fromOffset(0, 198)
	blurb.Size = UDim2.new(1, 0, 0, 52)
	blurb.TextXAlignment = Enum.TextXAlignment.Center
	detailBlurb = blurb

	statDamage = buildStat(detail, "Damage", 262)
	statRange = buildStat(detail, "Jarak", 306)
	statPaths = buildStat(detail, "Alur upgrade", 350)

	local note = MenuKit.sub(detail, "Note", "")
	note.Position = UDim2.fromOffset(0, 396)
	note.Size = UDim2.new(1, 0, 0, 52)
	note.TextSize = 13
	detailNote = note

	local equip = MenuKit.button(detail, "Equip", "Pakai", "primary")
	equip.root.AnchorPoint = Vector2.new(0, 1)
	equip.root.Position = UDim2.new(0, 0, 1, -58)
	equip.root.Size = UDim2.new(1, 0, 0, 48)
	equip.root.Activated:Connect(function()
		if not equip.enabled then
			return
		end
		-- Satu argumen, bukan dua. Kesulitan tidak lagi ikut dikirim di sini
		-- karena bukan pemain ini yang menentukannya -- host room yang
		-- menentukannya, sekali, untuk semua anggotanya.
		Remotes.Events.SetRoomLoadout:FireServer(viewing)
	end)
	equipButton = equip

	local action = MenuKit.button(detail, "Action", "", "outline")
	action.root.AnchorPoint = Vector2.new(0, 1)
	action.root.Position = UDim2.fromScale(0, 1)
	action.root.Size = UDim2.new(1, 0, 0, 48)
	action.root.Activated:Connect(function()
		if not action.enabled then
			return
		end
		local def = Weapons[viewing]
		if def == nil or ProfileStore.owns(viewing) then
			return
		end
		-- Satu tombol, dua aksi: remote mana yang dikirim ditentukan
		-- `acquire.method`, bukan oleh teks tombol. Teks bisa berubah karena
		-- alasan tampilan; metode perolehan datang dari definisi senjata yang
		-- dibaca server juga.
		if def.acquire.method == "buy" then
			Remotes.Events.BuyWeapon:FireServer(viewing)
		elseif def.acquire.method == "craft" then
			Remotes.Events.CraftWeapon:FireServer(viewing)
		end
	end)
	actionButton = action

	-- Tombol "Apa ini di dunia nyata?" -----------------------------------
	--
	-- Tempatnya di lobby, bukan di arena. Di arena kunci bahu memaku kursor di
	-- tengah layar, jadi tombol yang diklik tidak bisa dipakai sama sekali --
	-- dan membaca tiga paragraf sambil musuh berjalan ke Core bukan hal yang
	-- pantas diminta dari siapa pun. Di sini pemain sedang memilih, kursornya
	-- bebas, dan tidak ada yang mengejar.
	--
	-- Diletakkan di pojok panel detail dan bukan sebagai tombol ketiga di
	-- bawah: dua tombol di bawah adalah AKSI yang mengubah sesuatu (pakai,
	-- beli), sementara yang ini cuma membuka bacaan. Menaruhnya sederet dengan
	-- keduanya membuat ketiganya terbaca sama beratnya.
	--
	-- Di pojok kanan atas, bukan sederet dengan dua tombol di bawah. Dua
	-- alasan. Pertama, dua tombol itu AKSI yang mengubah sesuatu (pakai,
	-- beli), sementara yang ini cuma membuka bacaan -- sederet dengan
	-- keduanya, ketiganya terbaca sama beratnya. Kedua, tidak ada ruang
	-- kosong lagi di kolom itu: antara keterangan singkat (berakhir di 250)
	-- dan baris statistik pertama (mulai 262) cuma tersisa 12 piksel.
	--
	-- Pojok kanan atas aman karena cahaya di belakang senjata lebarnya 180
	-- piksel dan duduk di tengah, jadi dia berhenti jauh sebelum tepi kanan.
	local lore = buildLoreBadge(detail)
	lore.Activated:Connect(function()
		if lore.Active then
			showLore()
		end
	end)
	loreButton = lore

	-- Tidak disimpan ke variabel modul seperti lencana tanda seru: tombol itu
	-- perlu dimatikan untuk senjata tanpa teks, sementara yang ini selalu
	-- bisa ditekan. Tiga bentuk itu selalu ada, yang berubah cuma sudah
	-- pernah dipegang atau belum, dan itu diputuskan di dalam modalnya.
	local evo = buildEvoBadge(detail)
	evo.Activated:Connect(showEvo)

	buildEvoModal(stage)

	buildLoreModal(stage)

	MenuController.registerScreen("loadout", screen, function()
		-- Layar dibuka pada senjata yang SEDANG DIPAKAI, bukan pada senjata
		-- yang terakhir dilihat. Pemain yang membukanya lewat "Ganti" di layar
		-- Create Room datang untuk mengganti senjatanya, dan titik mulai yang
		-- benar untuk itu adalah senjata yang akan dia ganti.
		local data = ProfileStore.get()
		if data ~= nil then
			viewing = data.equippedWeapon
		end
		render()
	end)
end

-- --------------------------------------------------------------------------
-- Siklus hidup
-- --------------------------------------------------------------------------

function LobbyController.start()
	if started then
		return
	end
	started = true

	buildLoadout(MenuController.stage())
	render()

	-- Satu-satunya hal yang bisa mengubah isi layar ini adalah data pemain
	-- itu sendiri -- koin bertambah, senjata baru dibeli, senjata lain dipakai
	-- -- dan itu semua datang lewat `ProfileStore`.
	ProfileStore.onChanged:Connect(function(_data)
		render()
	end)

	-- Penolakan dari server ditampilkan sebagai toast. Tanpa ini, aksi yang
	-- ditolak terlihat sama seperti tombol yang rusak.
	Remotes.Events.ActionResult.OnClientEvent:Connect(function(raw: unknown)
		if type(raw) ~= "table" then
			return
		end
		local payload = raw :: { [string]: unknown }
		if type(payload.action) ~= "string" or type(payload.ok) ~= "boolean" then
			return
		end
		if not OWN_ACTIONS[payload.action :: string] then
			return
		end
		local ok = payload.ok :: boolean
		local reason = if type(payload.reason) == "string" then payload.reason :: string else nil
		MenuController.toast(reason or (if ok then "Beres." else "Ditolak server."), not ok)
		render()
	end)
end

return LobbyController
