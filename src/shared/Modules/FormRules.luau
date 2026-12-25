--!strict
-- FormRules.luau — lima pilihan stat yang menentukan bentuk senjata pemain.
--
-- Modul murni: tanpa game:GetService, tanpa `script`, supaya bisa dites Lune.
--
-- APA YANG DIGANTIKANNYA
--
-- Sebelum ini, senjata naik level 1 sampai 10 di dalam match dengan membayar
-- cash, dan di level 4 pemain memilih satu dari tiga alur. Sistem itu punya
-- lubang yang baru terlihat setelah dihitung: seluruh cash yang bisa
-- dikumpulkan satu match solo sekitar 1.758, sementara naik ke level 10 butuh
-- 5.951. Artinya tiga perempat isi tiap senjata tidak pernah dilihat siapa
-- pun, dan pemain solo berhenti di level 6 -- itu pun kalau dia tidak membeli
-- satu turret pun.
--
-- Yang menggantikannya tidak memakai mata uang sama sekali, dan itu yang
-- akhirnya mencabut cash: sesudah panel ini, cash tidak punya satu pun barang
-- untuk dibeli, dan pada 25 Desember 2026 cash serta Toko Match dihapus.
--
-- ATURANNYA
--
-- Pemain memilih LIMA kali: sekali saat masuk arena (Warmup), lalu di tiap
-- jeda sesudah wave 1, 2, 3, dan 4. Tiap pilihan menaikkan satu dari tiga
-- stat: HP, kecepatan, atau damage.
--
-- Dua batas yang berlaku:
--   1. Maksimal TIGA kali untuk stat yang sama.
--   2. Begitu dua stat berbeda pernah dipilih, stat KETIGA terkunci selamanya.
--
-- Di wave 5, stat yang lebih dulu menyentuh tiga menentukan bentuk senjata
-- pemain untuk sisa match: damage jadi palu, kecepatan jadi tongkat, HP jadi
-- perisai.
--
-- KENAPA LIMA, DAN KENAPA TIGA
--
-- Angkanya bukan selera. Lima pilihan dengan batas tiga per stat, dan hanya
-- dua stat yang hidup, cuma punya satu pembagian yang muat: 3 + 2. Jadi tepat
-- satu stat SELALU sampai tiga. Tidak ada seri yang harus diputuskan, tidak
-- ada keadaan di mana pemain kehabisan pilihan sah, dan tidak ada pemain yang
-- sampai wave 5 tanpa senjata. Itu bukan kebetulan yang berhasil, itu
-- aritmetika yang terkunci -- dan ada unit test yang menjalankan SELURUH 243
-- urutan yang mungkin untuk membuktikannya tetap begitu.

local FormRules = {}

-- Satu dari "hp", "speed", "damage". Ditulis `string` dengan penjaga
-- `isStat`, bukan sebagai union literal, mengikuti pola `MoveRules.Stance`:
-- union literal kehilangan kesempitannya begitu dia lewat satu tabel atau satu
-- remote, dan yang tersisa cuma cast di mana-mana yang tidak memeriksa apa pun.
-- Penjaga runtime memeriksa; anotasi tidak.
export type Stat = string

export type Picks = {
	hp: number,
	speed: number,
	damage: number,
}

-- Dideklarasikan sebagai local bertipe lebih dulu, baru dipasang ke modul:
-- field tabel modul kehilangan tipe sempitnya saat di-iterasi, dan `stat` di
-- dalam loop jatuh jadi `string` yang tidak bisa dipakai sebagai `Stat`.
local STATS: { Stat } = { "hp", "speed", "damage" }
FormRules.STATS = STATS

-- Lima pilihan, batas tiga per stat. Jangan ubah salah satunya sendirian:
-- 3 + 2 = 5 itu yang membuat selalu ada tepat satu pemenang, dan mengubah satu
-- angka tanpa yang lain mengembalikan seri dan jalan buntu yang justru
-- dihindari rancangan ini.
FormRules.PICKS_TOTAL = 5
FormRules.MAX_PER_STAT = 3

-- Wave tempat tiap pilihan ditawarkan. Nol berarti Warmup, sebelum wave 1
-- dimulai; sisanya jeda SESUDAH wave bernomor itu. Jadi pilihan terakhir jatuh
-- di jeda sesudah wave 4 -- tepat sebelum wave 5, tempat bentuknya terkunci.
FormRules.PICK_WAVES = { 0, 1, 2, 3, 4 }

-- Wave tempat bentuk senjata mulai berlaku.
FormRules.FORM_WAVE = 5

-- Yang diberikan kalau pemain tidak memilih sampai waktunya habis: AFK, masuk
-- telat, atau menutup panel.
--
-- HP, bukan "tidak dapat apa-apa". Pemain yang tidak memilih tetap harus
-- sampai ke wave 5 dengan senjata, karena aturannya menjamin itu untuk SEMUA
-- orang; memberinya nol pilihan akan membuat dia satu-satunya yang tidak punya
-- bentuk, dan tidak ada satu pun kode di hilir yang siap menghadapi itu.
local DEFAULT_STAT: Stat = "hp"
FormRules.DEFAULT_STAT = DEFAULT_STAT

-- Berapa lama pemain punya waktu memilih sebelum pilihan bawaan diambilkan.
-- Sengaja lebih pendek dari jeda 20 detik: hitungan mundur yang habis TEPAT
-- saat wave dimulai berarti stat yang baru dipilih tidak sempat berlaku.
FormRules.PICK_SECONDS = 15

-- Bentuk senjata yang dihasilkan tiap stat.
FormRules.FORM_OF = {
	damage = "weapon_hammer",
	speed = "weapon_rod",
	hp = "weapon_shield",
} :: { [Stat]: string }

-- Nilai satu pilihan.
--
-- HP penambahan TETAP, bukan persen, dan itu keputusan yang terasa di
-- permainan: `tank` memukul 60, jadi pemain 100 HP mati dalam dua pukulan.
-- Dengan +25 per pilihan, tiga pilihan membawanya ke 175 -- tiga pukulan.
-- Perbedaan antara dua dan tiga pukulan itu perbedaan antara "mati sebelum
-- sempat bereaksi" dan "sempat mundur".
FormRules.HP_PER_PICK = 25

-- Kecepatan sengaja paling kecil. Di game ini kecepatan bukan sekadar sampai
-- lebih cepat: dia menentukan apakah kamu bisa menghindari `tank`, menambal
-- lane yang bobol, dan lepas dari `fast` yang memburumu sampai 37 stud.
-- Kenaikan yang terdengar kecil di sini berpengaruh jauh lebih besar daripada
-- kenaikan damage dengan persen yang sama.
FormRules.SPEED_MULT_PER_PICK = 1.08
FormRules.DAMAGE_MULT_PER_PICK = 1.15

-- Hadiah merata wave 6 sampai 10: ketiga stat sekaligus, tanpa pilihan, tanpa
-- biaya. Nilainya SETENGAH dari pilihan wave awal justru karena dia memberi
-- ketiganya sekaligus -- dengan nilai penuh, lima wave terakhir akan memberi
-- lebih banyak daripada seluruh perjalanan wave 1 sampai 5, dan pilihan yang
-- susah payah dibuat pemain di awal jadi tidak berarti.
FormRules.EQUAL_HP = 12
FormRules.EQUAL_SPEED_MULT = 1.04
FormRules.EQUAL_DAMAGE_MULT = 1.07

-- Wave tempat hadiah merata ditawarkan: jeda sesudah wave 5 sampai sesudah
-- wave 9, jadi yang terakhir berlaku di wave 10.
FormRules.EQUAL_WAVES = { 5, 6, 7, 8, 9 }

function FormRules.empty(): Picks
	return { hp = 0, speed = 0, damage = 0 }
end

function FormRules.isStat(value: unknown): boolean
	return value == "hp" or value == "speed" or value == "damage"
end

function FormRules.countOf(picks: Picks, stat: Stat): number
	if stat == "hp" then
		return picks.hp
	elseif stat == "speed" then
		return picks.speed
	end
	return picks.damage
end

function FormRules.total(picks: Picks): number
	return picks.hp + picks.speed + picks.damage
end

-- Stat yang sudah pernah dipilih minimal sekali.
local function chosenCount(picks: Picks): number
	local count = 0
	for _, stat in STATS do
		if FormRules.countOf(picks, stat) > 0 then
			count += 1
		end
	end
	return count
end

-- Boleh tidaknya satu stat dipilih sekarang, dengan alasannya.
--
-- Alasannya dikembalikan sebagai teks karena dia sampai ke layar: tombol yang
-- mati tanpa keterangan terlihat persis seperti tombol yang rusak, dan pemain
-- akan terus menekannya.
function FormRules.canPick(picks: Picks, stat: Stat): (boolean, string?)
	if FormRules.total(picks) >= FormRules.PICKS_TOTAL then
		return false, "Semua pilihan sudah dipakai"
	end
	if FormRules.countOf(picks, stat) >= FormRules.MAX_PER_STAT then
		return false, "Sudah tiga kali, batas maksimum"
	end
	if chosenCount(picks) >= 2 and FormRules.countOf(picks, stat) == 0 then
		return false, "Terkunci: kamu sudah memilih dua stat lain"
	end
	return true, nil
end

-- Daftar stat yang masih boleh dipilih. Dipakai panel untuk menggambar tombol
-- yang hidup, dan server untuk memilihkan kalau pemain diam.
function FormRules.available(picks: Picks): { Stat }
	local list: { Stat } = {}
	for _, stat in STATS do
		local ok = FormRules.canPick(picks, stat)
		if ok then
			table.insert(list, stat)
		end
	end
	return list
end

-- Salinan baru, bukan tabel yang sama yang diubah: pemanggil di server
-- menyimpan pilihan per pemain, dan tabel yang diubah di tempat membuat
-- "sebelum" dan "sesudah" jadi objek yang sama -- tidak ada cara
-- membandingkannya lagi.
function FormRules.apply(picks: Picks, stat: Stat): Picks
	local next: Picks = { hp = picks.hp, speed = picks.speed, damage = picks.damage }
	if stat == "hp" then
		next.hp += 1
	elseif stat == "speed" then
		next.speed += 1
	else
		next.damage += 1
	end
	return next
end

-- Stat yang diambilkan kalau pemain tidak memilih: HP selama masih boleh,
-- kalau tidak, apa pun yang tersisa.
function FormRules.fallbackStat(picks: Picks): Stat?
	local ok = FormRules.canPick(picks, DEFAULT_STAT)
	if ok then
		return DEFAULT_STAT
	end
	local available = FormRules.available(picks)
	return available[1]
end

-- Bentuk senjata yang sudah ditentukan pilihan sejauh ini, atau nil kalau
-- belum ada stat yang menyentuh tiga.
--
-- Bisa menjawab SEBELUM kelima pilihan terpakai -- stat yang sampai tiga di
-- pilihan ketiga sudah mengunci bentuknya, dan dua pilihan sisanya murni
-- menambah stat. Panel memakai ini untuk memberi tahu pemain bentuk apa yang
-- sedang dia tuju, dan itu bukan kebocoran informasi melainkan syarat supaya
-- pilihannya bermakna: pilihan permanen yang akibatnya disembunyikan bukan
-- pilihan, itu undian.
function FormRules.formFor(picks: Picks): string?
	local stat = FormRules.winningStat(picks)
	if stat == nil then
		return nil
	end
	return FormRules.FORM_OF[stat]
end

-- Stat yang sudah menyentuh batas, atau nil kalau belum ada.
--
-- Dipisahkan dari `formFor` begitu keluarga senjata bertambah dari satu jadi
-- tiga: aritmetika "stat mana yang menang" tetap milik file ini dan tetap
-- dijaga 243 urutan di unit test, sementara "stat itu jadi senjata apa"
-- berpindah ke `Families.luau` karena jawabannya sekarang bergantung pada
-- keluarga yang dipilih pemain di lobby.
--
-- `formFor` sengaja dibiarkan hidup di atas fungsi ini, bukan dihapus. Dia
-- masih benar untuk keluarga Wrench, dan menghapusnya berarti mengubah unit
-- test aritmetika yang justru tidak boleh ikut berubah saat keluarga ditambah.
function FormRules.winningStat(picks: Picks): Stat?
	for _, stat in STATS do
		if FormRules.countOf(picks, stat) >= FormRules.MAX_PER_STAT then
			return stat
		end
	end
	return nil
end

export type Bonuses = {
	hpBonus: number,
	speedMult: number,
	damageMult: number,
}

-- Stat akhir dari pilihan DITAMBAH hadiah merata yang sudah diterima.
--
-- `equalGrants` dipisah dari `picks` dan bukan dijadikan pilihan keempat
-- karena keduanya menjawab pertanyaan yang berbeda: `picks` menentukan BENTUK
-- senjata, `equalGrants` tidak pernah. Menggabungkannya akan membuat hadiah
-- wave 7 diam-diam mengubah senjata yang sudah dipegang pemain.
function FormRules.bonuses(picks: Picks, equalGrants: number): Bonuses
	local grants = math.max(0, math.floor(equalGrants))
	return {
		hpBonus = picks.hp * FormRules.HP_PER_PICK + grants * FormRules.EQUAL_HP,
		speedMult = FormRules.SPEED_MULT_PER_PICK ^ picks.speed
			* FormRules.EQUAL_SPEED_MULT ^ grants,
		damageMult = FormRules.DAMAGE_MULT_PER_PICK ^ picks.damage
			* FormRules.EQUAL_DAMAGE_MULT ^ grants,
	}
end

-- Pilihan keberapa yang ditawarkan di wave ini, atau nil kalau wave ini tidak
-- menawarkan pilihan. Wave 0 berarti Warmup.
function FormRules.pickIndexForWave(wave: number): number?
	for index, pickWave in FormRules.PICK_WAVES do
		if pickWave == wave then
			return index
		end
	end
	return nil
end

function FormRules.grantsEqualAt(wave: number): boolean
	for _, equalWave in FormRules.EQUAL_WAVES do
		if equalWave == wave then
			return true
		end
	end
	return false
end

return FormRules
