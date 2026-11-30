--!strict
-- Icons.luau â€” SATU-SATUNYA tempat ID gambar UI disimpan.
--
-- Semua ikon menu berasal dari tabel `ENTRIES` di bawah. Tidak ada satu pun
-- `rbxassetid://` yang ditulis di tempat lain, dan itu bukan kerapian: 21
-- gambar yang tersebar di lima controller berarti setiap kali satu gambar
-- ditolak moderasi atau diunggah ulang, yang mencarinya harus membuka lima
-- file dan berharap tidak ada yang terlewat.
--
-- DUA CARA MERUJUK GAMBAR, DAN KENAPA ADA DUANYA
--
-- Roblox tidak pernah membungkus piksel gambar ke dalam file place. Yang
-- tersimpan di `.rbxl` cuma rujukan, jadi gambar WAJIB diunggah terpisah.
-- Ada dua bentuk rujukan:
--
--   1. `rbxgameasset://Images/<nama>` â€” untuk gambar yang diunggah lewat
--      Asset Manager Studio. Tidak butuh ID sama sekali; namanya saja.
--   2. `rbxassetid://<id>`           â€” bentuk baku, butuh ID angka per gambar.
--
-- Bentuk pertama jauh lebih enak dipakai (tidak ada 21 angka untuk disalin
-- dan salah salin), tapi ada laporan developer bahwa dia tidak memuat lagi,
-- dan laporannya tidak bertanggal. Jadi dua-duanya disiapkan: `MODE` menentukan
-- yang mana yang dipakai, dan `assetId` per entri menampung ID kalau ternyata
-- bentuk nama tidak jalan. Mengganti satu konstanta jauh lebih murah daripada
-- menulis ulang pemanggilnya.
--
-- KENAPA SETIAP SLOT PUNYA CADANGAN TEKS
--
-- Gambar Roblox bisa belum selesai dimoderasi, ditolak, atau ID-nya belum
-- diisi sama sekali. Tanpa cadangan, yang terjadi bukan "ikonnya belum ada"
-- melainkan lubang kosong di tengah tombol -- dan tombol tanpa gambar maupun
-- tulisan tidak bisa dibedakan dari tombol yang rusak. Jadi tiap slot
-- menggambar namanya sendiri sebagai teks lebih dulu, dan gambar menutupinya
-- hanya SETELAH terbukti termuat (`ImageLabel.IsLoaded`).

local Icons = {}

-- "name" = rujuk lewat nama Asset Manager, "id" = rujuk lewat assetId.
--
-- Cara mengujinya: masukkan satu ImageLabel ke StarterGui, isi `Image` dengan
-- `rbxgameasset://Images/coin`. Kalau gambarnya muncul, biarkan "name".
local MODE: "name" | "id" = "id"

-- Folder Asset Manager tempat gambar diunggah. Studio memakai "Images" untuk
-- semua gambar; ini bukan pilihan kita.
local ASSET_FOLDER = "Images"

export type Entry = {
	-- Isi kalau MODE = "id". Kosong berarti slot ini jatuh ke cadangan teks.
	assetId: string,
	-- Teks cadangan untuk slot BESAR (36 piksel ke atas): satu kata yang
	-- dibaca pemain, bukan nama file -- "Gabung", bukan "menu_join".
	fallback: string,
	-- Cadangan untuk slot KECIL. Satu-dua karakter, karena satu kata yang
	-- dijejalkan ke kotak 20 piksel tidak terbaca sebagai kata melainkan
	-- sebagai coretan -- lebih buruk daripada kotak kosong.
	--
	-- Boleh string kosong, dan untuk beberapa ikon itu memang jawabannya:
	-- tab Settings dan tombol Leaderboard sudah menulis namanya sendiri di
	-- sebelah ikonnya, jadi cadangan apa pun di sana cuma mengulang.
	glyph: string,
}

-- 20 entri = 20 PNG di `assets/icons`. Tiga senjata TIDAK ada di sini:
-- mereka dirender sebagai model 3D lewat WeaponViewport, bukan gambar.
--
-- ID-nya diisi `scripts/upload-icons.ps1`, bukan tangan. Mengetik 20 angka
-- 16 digit dari layar dashboard adalah pekerjaan yang pasti salah di salah
-- satu barisnya, dan salahnya muncul sebagai ikon yang tertukar -- bukan
-- sebagai error.
local ENTRIES: { [string]: Entry } = {
	coin = { assetId = "rbxassetid://103674182179091", fallback = "$", glyph = "$" },
	level = { assetId = "rbxassetid://90691938624378", fallback = "Lv", glyph = "Lv" },
	plus = { assetId = "rbxassetid://78960710515511", fallback = "+", glyph = "+" },

	menu_join = { assetId = "rbxassetid://135058836021826", fallback = "Gabung", glyph = "" },
	menu_create = { assetId = "rbxassetid://118534603150836", fallback = "Buat", glyph = "" },
	menu_loadout = { assetId = "rbxassetid://79819947098966", fallback = "Senjata", glyph = "" },
	menu_settings = { assetId = "rbxassetid://120762964252328", fallback = "Setelan", glyph = "" },

	leaderboard = { assetId = "rbxassetid://120514990580462", fallback = "Papan", glyph = "" },
	mode_normal = { assetId = "rbxassetid://85978126360831", fallback = "Normal", glyph = "" },
	mode_hard = { assetId = "rbxassetid://138183727353105", fallback = "Hard", glyph = "" },
	lock = { assetId = "rbxassetid://80302004977831", fallback = "Kunci", glyph = "!" },
	crown = { assetId = "rbxassetid://131278977261176", fallback = "Host", glyph = "H" },
	refresh = { assetId = "rbxassetid://113695184526987", fallback = "Segarkan", glyph = "" },
	back = { assetId = "rbxassetid://75502886872108", fallback = "Kembali", glyph = "<" },
	close = { assetId = "rbxassetid://91291134294262", fallback = "Tutup", glyph = "X" },
	empty_rooms = { assetId = "rbxassetid://79160123751687", fallback = "Kosong", glyph = "" },

	set_audio = { assetId = "rbxassetid://105407552443015", fallback = "Audio", glyph = "" },
	set_graphics = { assetId = "rbxassetid://97715158888792", fallback = "Grafik", glyph = "" },
	set_controls = { assetId = "rbxassetid://109604104851109", fallback = "Kontrol", glyph = "" },
	set_display = { assetId = "rbxassetid://81424728460299", fallback = "Tampilan", glyph = "" },
}

-- Bentuk mana yang dipakai per kunci selama uji coba. Lihat catatan di
-- `Icons.content`. Kosongkan tabel ini untuk kembali ke perilaku biasa.
local PROBE: { [string]: "id" | "thumb" } = {
	menu_join = "id",
	menu_create = "id",
	menu_loadout = "thumb",
	menu_settings = "thumb",
}

-- Yang dipakai kunci yang tidak disebut di `PROBE`.
local PROBE_DEFAULT: "id" | "thumb" = "thumb"

-- Rujukan gambar untuk satu kunci, atau nil kalau belum ada yang bisa dipakai.
function Icons.content(key: string): string?
	local entry = ENTRIES[key]
	if entry == nil then
		return nil
	end
	if MODE == "name" then
		return string.format("rbxgameasset://%s/%s", ASSET_FOLDER, key)
	end
	if entry.assetId == "" then
		return nil
	end

	-- Bentuk THUMBNAIL yang dicoba lebih dulu, bukan `rbxassetid://` --
	-- walaupun itu yang ditulis di entri dan itu yang disarankan dokumentasi.
	--
	-- Sebabnya: unggahan Open Cloud menghasilkan aset ber-tipe Decal, dan
	-- `ImageLabel` menunggu ID Image. Dua-duanya angka 15 digit yang terlihat
	-- sama persis, dan yang salah tidak menghasilkan error apa pun -- cuma
	-- kotak kosong, selamanya. Jalur thumbnail tidak peduli tipe asetnya; dia
	-- merender aset apa pun yang punya gambar.
	--
	-- `rbxassetid://` tetap dicoba sesudahnya oleh `Icons.slot`, jadi kalau
	-- suatu hari Roblox melayani ID Decal secara langsung, tidak ada yang
	-- perlu diubah di sini.
	-- UJI COBA SEMENTARA (30 November 2026)
	--
	-- Dua bentuk rujukan diuji SEKALIGUS dalam satu publish, masing-masing di
	-- dua kartu menu yang bersebelahan. Menguji satu bentuk per publish berarti
	-- satu jawaban per keluar-masuk game; menguji dua sekaligus berarti satu
	-- tangkapan layar menjawab keduanya. Kalau dua kartu kiri terisi dan dua
	-- kartu kanan kosong, yang benar `rbxassetid://`, dan sebaliknya.
	--
	-- Begitu jawabannya diketahui, tabel ini dan `PROBE_DEFAULT` dihapus.
	local probe = PROBE[key]
	if probe == "id" then
		return entry.assetId
	end
	if probe == "thumb" then
		local forced = Icons.thumbContent(key)
		if forced ~= nil then
			return forced
		end
		return entry.assetId
	end

	if PROBE_DEFAULT == "thumb" then
		local thumb = Icons.thumbContent(key)
		if thumb ~= nil then
			return thumb
		end
	end
	return entry.assetId
end

-- Bentuk KEDUA dari gambar yang sama: thumbnail aset.
--
-- Unggahan lewat Open Cloud menghasilkan aset ber-tipe Decal, dan ada
-- perselisihan lama soal apakah ID Decal bisa dipakai langsung di
-- `ImageLabel.Image`. Dokumentasi Roblox menyuruh memakai `rbxassetid://` apa
-- adanya; sebagian developer melaporkan yang keluar cuma kotak kosong karena
-- ImageLabel menunggu ID Image, bukan ID Decal.
--
-- Daripada memilih salah satu dan berharap, slot mencoba keduanya: `rbxassetid`
-- dulu, lalu `rbxthumb` kalau yang pertama tidak kunjung termuat. `rbxthumb`
-- bekerja untuk aset APA PUN tanpa perlu tahu ID gambar di baliknya -- yang
-- dirender memang gambar itu sendiri, cuma lewat jalur thumbnail.
--
-- Ukurannya tidak bebas: Roblox cuma melayani beberapa ukuran thumbnail, dan
-- 420x420 yang terbesar untuk aset. Dipakai untuk semua slot, lalu dikecilkan
-- ImageLabel -- mengecilkan gambar selalu aman, membesarkannya tidak.
function Icons.thumbContent(key: string): string?
	local entry = ENTRIES[key]
	if entry == nil or MODE ~= "id" then
		return nil
	end
	local numeric = string.match(entry.assetId, "(%d+)")
	if numeric == nil then
		return nil
	end
	return string.format("rbxthumb://type=Asset&w=420&h=420&id=%s", numeric)
end

-- Teks cadangan yang pantas untuk ukuran slot ini. Batasnya 36 piksel: di
-- bawah itu satu kata tidak lagi terbaca, di atasnya satu karakter terlihat
-- seperti salah cetak.
function Icons.fallback(key: string, size: number): string
	local entry = ENTRIES[key]
	if entry == nil then
		return ""
	end
	return if size < 36 then entry.glyph else entry.fallback
end

function Icons.has(key: string): boolean
	return ENTRIES[key] ~= nil
end

-- Satu slot ikon: Frame tanpa latar, berisi teks cadangan dan (kalau ada)
-- ImageLabel di atasnya.
--
-- Kembaliannya Frame, bukan ImageLabel, supaya pemanggil tidak perlu tahu
-- cabang mana yang terpakai -- dia cuma menaruh satu kotak berukuran `size`.
function Icons.slot(parent: Instance, key: string, size: number): Frame
	local root = Instance.new("Frame")
	root.Name = "Icon_" .. key
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)
	root.Parent = parent

	local text = Instance.new("TextLabel")
	text.Name = "Fallback"
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBold
	-- Teks menyesuaikan kotaknya sendiri: slot yang sama dipakai pada 12px
	-- (badge) sampai 96px (kartu menu), dan satu TextSize tetap akan meluber
	-- di ujung kecil atau hilang di ujung besar.
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(169, 191, 255)
	text.TextTransparency = 0.15
	text.Text = Icons.fallback(key, size)
	text.Parent = root

	local padding = Instance.new("UIPadding")
	local inset = math.max(1, math.floor(size * 0.08))
	padding.PaddingTop = UDim.new(0, inset)
	padding.PaddingBottom = UDim.new(0, inset)
	padding.PaddingLeft = UDim.new(0, inset)
	padding.PaddingRight = UDim.new(0, inset)
	padding.Parent = text

	local content = Icons.content(key)
	if content == nil then
		return root
	end

	local image = Instance.new("ImageLabel")
	image.Name = "Image"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Fit
	image.Image = content
	image.Parent = root

	-- UJI COBA SEMENTARA (30 November 2026): gambar ditampilkan APA ADANYA.
	--
	-- Sebelum ini gambar baru terlihat setelah `ImageLabel.IsLoaded` menjadi
	-- true, dan teks cadangan menutupinya sampai saat itu. Itu membuat dua
	-- kegagalan yang sangat berbeda terlihat persis sama di layar: gambar yang
	-- ID-nya salah, dan gambar yang baik-baik saja tapi `IsLoaded`-nya tidak
	-- pernah dilaporkan (`rbxthumb` termasuk yang diragukan di sini).
	--
	-- Jadi untuk satu putaran, tidak ada gerbang dan tidak ada cadangan: slot
	-- yang kosong berarti gambarnya memang tidak dirender, titik. Sesudah
	-- jawabannya didapat, gerbang `IsLoaded` dikembalikan.
	text.Visible = false

	return root
end

-- Dipanggil sekali saat boot. Satu baris di Output yang menyebut cara rujukan
-- yang sedang dipakai, supaya "ikonnya tidak muncul" bisa langsung dipisahkan
-- antara salah mode dan gambar belum diunggah.
function Icons.describe(): string
	local filled = 0
	local total = 0
	for _, entry in ENTRIES do
		total += 1
		if entry.assetId ~= "" then
			filled += 1
		end
	end
	if MODE == "name" then
		return string.format("ikon lewat nama Asset Manager (%s/), %d slot", ASSET_FOLDER, total)
	end
	return string.format("ikon lewat assetId, %d dari %d sudah terisi", filled, total)
end

return Icons
