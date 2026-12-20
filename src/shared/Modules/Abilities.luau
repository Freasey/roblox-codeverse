--!strict
-- Abilities.luau — empat kemampuan untuk tiap bentuk senjata, tiga keluarga.
--
-- Modul murni: tanpa game:GetService, tanpa `script`, supaya bisa dites Lune.
--
-- EMPAT SLOT, SELALU EMPAT
--
--   light    klik sebentar        -- serangan sehari-hari
--   heavy    klik ditahan         -- serangan besar, ada harganya
--   ranged   klik kanan           -- lemparan, jarak jauh
--   support  tombol F             -- menolong SELURUH tim, bukan diri sendiri
--
-- Tiap bentuk punya keempatnya, termasuk bentuk dasar polos yang dipakai
-- wave 1 sampai 4. Itu disengaja: pemain harus sudah hafal keempat tombolnya
-- SEBELUM senjatanya berganti di wave 5, supaya yang berubah di wave 5 cuma
-- rasanya, bukan cara mainnya.
--
-- TIGA KELUARGA, DAN APA ARTI EMPAT SLOT DI LUAR JARAK DEKAT
--
-- Pemain memilih keluarga di loadout lobby, lalu lima pilihan stat menentukan
-- bentuknya di wave 5 (`Families.luau` yang memetakannya):
--
--   Wrench   Patch Wrench    -> Hotfix Hammer / Debug Rod / Firewall Shield
--   Pistol   Packet Rifle    -> Zero-Day Magnum / Bruteforce Repeater / Honeypot
--   Granat   Fork Bomb       -> Kernel Panic / Botnet Scatter / Sandbox Charge
--
-- Nama slot "ranged" lahir dari keluarga jarak dekat, dan dia akan menyesatkan
-- kalau dibaca harfiah pada pistol yang SELURUH serangannya jarak jauh. Yang
-- dipertahankan bukan jaraknya, melainkan tata bahasanya, dan tata bahasa itu
-- berlaku sama untuk ketiga keluarga:
--
--   light    murah, sering, satu sasaran
--   heavy    mahal, jarang, banyak sasaran atau satu sasaran besar, ada harga
--   ranged   sesuatu yang DILEPAS lalu bekerja sendiri: lemparan, zona, umpan
--   support  untuk seluruh tim
--
-- Dengan begitu pemain yang pindah keluarga tidak perlu belajar ulang tombol
-- mana yang dipakai kapan; yang dia pelajari cuma bentuk akibatnya.
--
-- KENAPA DAMAGE DITULIS SEBAGAI PENGALI
--
-- `damageMult` dikali damage dasar senjata, bukan angka damage apa adanya.
-- Dengan begitu lima pilihan stat pemain (`FormRules`) cukup mengalikan SATU
-- angka, dan keempat kemampuan ikut naik bersama-sama. Kalau tiap kemampuan
-- menyimpan damage mutlaknya sendiri, pilihan "damage" harus diterapkan di
-- empat tempat, dan yang terlewat satu akan jadi kemampuan yang diam-diam
-- tertinggal makin jauh tiap wave.
--
-- PATOKAN ANGKANYA
--
-- Serangan `light` tiap bentuk disetel ke sekitar 50 damage per detik terhadap
-- SATU musuh -- sama dengan senjata lama. Yang membedakan bentuk bukan DPS-nya
-- melainkan bagaimana DPS itu dikeluarkan: palu menumpuknya di satu pukulan
-- lambat yang kena banyak musuh, tongkat memecahnya jadi pukulan kecil yang
-- cepat. Dengan patokan ini, bentuk dipilih karena cara mainnya, bukan karena
-- satu bentuk jelas lebih besar angkanya.
--
-- PENGECUALIAN KELUARGA GRANAT, DAN KENAPA PENGECUALIAN ITU WAJIB
--
-- Patokan di atas ditulis untuk senjata yang mengenai satu musuh. Menurutinya
-- apa adanya pada granat berarti 50 DPS terhadap SETIAP musuh di dalam radius,
-- dan tiga musuh berdempet di satu lane bukan keadaan langka di game ini --
-- itu keadaan normalnya. Hasilnya 150 DPS sepanjang match, tiga kali lipat
-- keluarga lain, tanpa satu pun angka di tabel ini yang terlihat besar.
--
-- Jadi `light` keluarga granat disetel ke sekitar 50 DPS terhadap TIGA musuh,
-- yaitu sekitar 17 terhadap satu. Akibatnya granat lemah melawan satu `tank`
-- dan kuat melawan kerumunan, dan itu memang yang seharusnya: senjata area
-- yang juga terbaik melawan sasaran tunggal bukan pilihan, dia jawaban.
--
-- Ada unit test yang menjaga kedua patokan ini, satu per keluarga.

local Abilities = {}

-- Satu dari "light", "heavy", "ranged", "support". `string` dengan penjaga
-- `isSlot`, bukan union literal, dengan alasan yang sama seperti
-- `MoveRules.Stance`: nilainya datang dari remote, dan yang memeriksanya harus
-- kode yang berjalan, bukan anotasi yang hilang di perjalanan.
export type Slot = string

-- Bagaimana satu kemampuan mencari korbannya. Server punya satu cabang untuk
-- tiap nilai di sini, dan `Abilities.validate` menolak nilai di luar daftar --
-- jadi kemampuan baru dengan `kind` yang belum ada kodenya akan ketahuan di
-- CI, bukan sebagai serangan yang tidak melakukan apa-apa.
export type Kind =
	"arc" -- kerucut di depan pemain
	| "leap" -- melompat ke arah bidik, lalu menghantam lingkaran di titik mendarat
	| "spin" -- lingkaran penuh di sekitar pemain, sekali atau berdetak
	| "push" -- kerucut yang mendorong musuh mundur
	| "throw" -- proyektil lurus yang menembus
	| "bounce" -- proyektil yang memantul ke musuh terdekat berikutnya
	| "shot" -- tembakan seketika di sepanjang garis bidik, damage meluruh
	| "lob" -- lemparan melengkung yang meledak di titik jatuh
	| "deploy" -- menaruh zona di titik bidik; tidak melukai saat dipasang
	| "support" -- tidak melukai siapa pun; memberi efek ke seluruh tim

export type Buff = {
	seconds: number,
	-- Semua opsional: tiap bentuk memberi satu hal yang berbeda, dan buff yang
	-- menyebutkan semuanya dengan nilai 1 akan menyembunyikan mana yang
	-- sebenarnya jadi ciri bentuk itu.
	damageTakenMult: number?,
	damageMult: number?,
	speedMult: number?,
	-- Persen dari HP MAKSIMUM, bukan angka tetap: pemain yang memilih HP tiga
	-- kali punya 175 HP, dan heal tetap akan terasa makin tidak berarti justru
	-- bagi orang yang paling membutuhkannya.
	healPercent: number?,
}

export type Ability = {
	id: string,
	name: string,
	slot: Slot,
	kind: Kind,
	-- Satu kalimat yang dibaca pemain di HUD. Sama seperti `summary` alur
	-- lama: ini janji, bukan catatan. Yang tertulis di sini harus yang
	-- benar-benar dilakukan angkanya.
	hint: string,
	damageMult: number,
	cooldown: number,

	-- Jangkauan. Untuk `arc`/`push` ini panjang kerucut, untuk `spin` jari-jari
	-- lingkaran, untuk `leap` jarak lompatan maksimum, untuk lemparan tidak
	-- dipakai (lihat `maxDistance`).
	range: number,
	-- Berapa musuh yang boleh kena sekali pakai.
	maxTargets: number,
	-- Cosinus setengah sudut kerucut. Nilai yang lebih KECIL berarti kerucut
	-- lebih LEBAR, dan itu arah yang mudah terbalik kalau dibaca cepat:
	-- 0.5 ~ 60 derajat setengah sudut, 0 ~ 90 derajat (kerucut 180 penuh).
	arcCos: number?,

	-- Berapa lama pemain TERPAKU di tempat sebelum pukulannya mendarat.
	-- Ini harga yang dibayar serangan besar, dan harus terasa: serangan kuat
	-- tanpa jeda adalah serangan yang tidak punya alasan untuk tidak dipakai
	-- setiap saat.
	windup: number?,

	-- `spin` yang berdetak: lama putaran dan jarak antar detak.
	channelSeconds: number?,
	tickSeconds: number?,

	-- Lemparan: lama isian penuh, jarak terdekat dan terjauh, kecepatan
	-- terbang, jari-jari tabrakan.
	chargeSeconds: number?,
	minDistance: number?,
	maxDistance: number?,
	projectileSpeed: number?,
	projectileRadius: number?,
	-- Khusus `bounce`: batas pantulan dan radius pencarian sasaran berikutnya.
	maxBounces: number?,
	bounceRadius: number?,

	-- `leap`: lama melayang dan jari-jari hantaman saat mendarat.
	leapSeconds: number?,
	slamRadius: number?,

	-- `push`: berapa stud musuh terlempar mundur.
	pushStuds: number?,

	-- `shot`: mulai jarak berapa damage meluruh, dan sampai pengali berapa di
	-- ujung jangkauan.
	--
	-- Peluruhan ini HARGA yang dibayar senjata jarak jauh, bukan hiasan. Di
	-- peta tiga lane yang semuanya menuju satu Core, menembak dari seberang
	-- arena tanpa kehilangan apa pun membuat senjata jarak dekat tidak punya
	-- satu pun alasan untuk dipilih -- dan keluarga yang tidak pernah dipilih
	-- sama saja dengan kerja yang dibuang.
	falloffFrom: number?,
	falloffMult: number?,

	-- `lob`: jari-jari ledakan di titik jatuh, jeda sumbu sebelum meledak, dan
	-- berapa ledakan susulan yang lebih kecil menyusul sesudahnya.
	blastRadius: number?,
	fuseSeconds: number?,
	shardCount: number?,

	-- Zona yang ditinggalkan: dipakai `deploy`, dan boleh juga oleh `lob` yang
	-- meninggalkan bekas. Memakai satuan yang sama dengan
	-- `EnemyService.addZone`.
	zoneRadius: number?,
	zoneSeconds: number?,
	zoneSlowMult: number?,
	zoneDps: number?,

	-- Efek yang menempel ke musuh yang kena.
	slowMult: number?,
	slowSeconds: number?,
	markMult: number?,
	markSeconds: number?,

	buff: Buff?,
}

export type Set = {
	weaponId: string,
	-- Nama yang dibaca pemain. Disimpan di sini, bukan di `Weapons.luau`,
	-- karena tiga dari empat bentuk ini belum jadi entri senjata di sana --
	-- mereka tidak dibeli, tidak dimiliki, dan tidak punya level; mereka
	-- hadiah dari lima pilihan stat.
	displayName: string,
	light: Ability,
	heavy: Ability,
	ranged: Ability,
	support: Ability,
}

-- Lama tombol harus ditahan sebelum `heavy` menggantikan `light`.
--
-- Diletakkan di sini, bukan di client, karena server memakai angka yang sama
-- untuk memeriksa: client yang mengaku menahan 0.001 detik lalu meminta
-- `heavy` tidak boleh dilayani. Satu angka, dua pembaca.
Abilities.HOLD_SECONDS = 0.22

-- Damage dasar seluruh keluarga Wrench, sebelum dikali `damageMult` kemampuan
-- dan sebelum dikali pilihan stat pemain.
--
-- Satu angka untuk keempat bentuk, bukan satu per bentuk, karena yang
-- membedakan bentuk memang bukan "senjata ini lebih besar angkanya" melainkan
-- bagaimana angka yang sama dikeluarkan: sekali besar dan lambat, atau
-- berkali-kali kecil dan cepat. Nilainya disamakan dengan damage dasar Patch
-- Wrench yang lama supaya seluruh penyetelan musuh yang sudah ada tetap
-- berlaku, dan ada unit test yang menjaga keduanya tetap sama.
Abilities.BASE_DAMAGE = 25

-- Buff `support` seragam untuk keempat bentuk: lama berlakunya dan jedanya
-- sama, yang berbeda cuma ISI buff-nya. Itu membuat tombol F punya irama yang
-- sama siapa pun yang memegangnya -- empat orang dengan empat jeda berbeda
-- tidak akan pernah bisa menyusun giliran.
local BUFF_SECONDS = 8
local SUPPORT_COOLDOWN = 45
local HEAL_PERCENT = 0.12

local SETS: { [string]: Set } = {
	-- PATCH WRENCH — bentuk dasar, dipakai wave 1 sampai 4.
	--
	-- Sengaja paling polos: dia bukan pilihan, dia yang dipegang semua orang
	-- sebelum memilih. Tugasnya mengajarkan empat tombol, bukan punya ciri.
	weapon_starter = {
		weaponId = "weapon_starter",
		displayName = "Patch Wrench",
		light = {
			id = "wrench_light",
			name = "Pukul",
			slot = "light",
			kind = "arc",
			hint = "Satu musuh di depan.",
			damageMult = 1.0,
			cooldown = 0.5,
			range = 12,
			maxTargets = 1,
			arcCos = 0.35,
		},
		heavy = {
			id = "wrench_heavy",
			name = "Ayun Lebar",
			slot = "heavy",
			kind = "arc",
			hint = "Setengah lingkaran di depan. Kamu terpaku sesaat.",
			damageMult = 2.2,
			cooldown = 3,
			range = 13,
			maxTargets = 6,
			arcCos = 0,
			windup = 0.35,
		},
		ranged = {
			id = "wrench_throw",
			name = "Lempar Wrench",
			slot = "ranged",
			kind = "throw",
			hint = "Menembus semua yang dilewatinya. Makin lama ditahan, makin jauh.",
			damageMult = 1.0,
			cooldown = 5,
			range = 0,
			maxTargets = 5,
			chargeSeconds = 1,
			minDistance = 30,
			maxDistance = 70,
			projectileSpeed = 80,
			projectileRadius = 4,
		},
		support = {
			id = "wrench_support",
			name = "Patch Darurat",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: damage masuk -25% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				damageTakenMult = 0.75,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- HOTFIX HAMMER — hadiah tiga pilihan DAMAGE.
	--
	-- Paling lambat dan paling besar. Tiap tombolnya mengenai banyak musuh
	-- sekaligus, dan tiap tombolnya membuat pemain berhenti bergerak sebentar.
	-- Itu bentuk yang hanya enak dipakai kalau kamu membaca gelombang lebih
	-- dulu, bukan kalau kamu panik.
	weapon_hammer = {
		weaponId = "weapon_hammer",
		displayName = "Hotfix Hammer",
		light = {
			id = "hammer_light",
			name = "Hantam",
			slot = "light",
			kind = "arc",
			hint = "Lambat, tapi kena beberapa musuh sekaligus.",
			damageMult = 2.0,
			cooldown = 1.2,
			range = 13,
			maxTargets = 3,
			arcCos = 0.3,
		},
		heavy = {
			id = "hammer_leap",
			name = "Lompat Hantam",
			slot = "heavy",
			kind = "leap",
			hint = "Melompat ke arah bidik, lalu menghantam tanah di titik mendarat.",
			damageMult = 3.2,
			cooldown = 7,
			range = 28,
			maxTargets = 8,
			leapSeconds = 0.45,
			slamRadius = 12,
		},
		ranged = {
			id = "hammer_spin",
			name = "Putar Palu",
			slot = "ranged",
			kind = "spin",
			hint = "Berputar penuh satu lingkaran. Kamu terpaku selama memutar.",
			damageMult = 2.4,
			cooldown = 6,
			range = 14,
			maxTargets = 8,
			windup = 0.25,
			channelSeconds = 0.6,
		},
		support = {
			id = "hammer_support",
			name = "Overclock",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: damage +25% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				damageMult = 1.25,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- DEBUG ROD — hadiah tiga pilihan KECEPATAN.
	--
	-- Kebalikan palu: satu target, pukulan kecil, tapi hampir tanpa jeda. Satu-
	-- satunya bentuk yang serangan besarnya ditahan, bukan ditekan sekali.
	weapon_rod = {
		weaponId = "weapon_rod",
		displayName = "Debug Rod",
		light = {
			id = "rod_light",
			name = "Tusuk",
			slot = "light",
			kind = "arc",
			hint = "Cepat, satu musuh.",
			damageMult = 0.6,
			cooldown = 0.3,
			range = 14,
			maxTargets = 1,
			arcCos = 0.5,
		},
		heavy = {
			id = "rod_spin",
			name = "Putar Kelilingi",
			slot = "heavy",
			kind = "spin",
			hint = "Berputar selama tombol ditahan, maksimal 2 detik. Lepas kepagian, jadi serangan biasa.",
			damageMult = 0.5,
			cooldown = 5,
			range = 12,
			maxTargets = 6,
			channelSeconds = 2,
			tickSeconds = 0.35,
		},
		ranged = {
			id = "rod_throw",
			name = "Lempar Rod",
			slot = "ranged",
			kind = "throw",
			hint = "Melayang mendatar sambil berputar; areanya lebar.",
			damageMult = 1.4,
			cooldown = 4.5,
			range = 0,
			maxTargets = 6,
			chargeSeconds = 1,
			minDistance = 25,
			maxDistance = 60,
			projectileSpeed = 70,
			projectileRadius = 7,
		},
		support = {
			id = "rod_support",
			name = "Bandwidth",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: kecepatan +20% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				speedMult = 1.2,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- FIREWALL SHIELD — hadiah tiga pilihan HP.
	--
	-- Satu-satunya bentuk yang serangannya MEMINDAHKAN musuh. Di game bertahan
	-- tiga lane, mendorong musuh mundur lima detik perjalanan sering lebih
	-- berharga daripada damage yang sama besarnya.
	weapon_shield = {
		weaponId = "weapon_shield",
		displayName = "Firewall Shield",
		light = {
			id = "shield_light",
			name = "Bentur",
			slot = "light",
			kind = "arc",
			hint = "Dua musuh sekaligus, damage sedang.",
			damageMult = 0.9,
			cooldown = 0.55,
			range = 12,
			maxTargets = 2,
			arcCos = 0.2,
		},
		heavy = {
			id = "shield_push",
			name = "Dorong",
			slot = "heavy",
			kind = "push",
			hint = "Mendorong musuh di depan mundur jauh.",
			damageMult = 1.0,
			cooldown = 6,
			range = 10,
			maxTargets = 4,
			arcCos = 0.3,
			windup = 0.15,
			pushStuds = 14,
		},
		ranged = {
			id = "shield_throw",
			name = "Lempar Perisai",
			slot = "ranged",
			kind = "bounce",
			hint = "Memantul ke musuh terdekat berikutnya, sampai tujuh kali.",
			damageMult = 1.1,
			cooldown = 7,
			range = 0,
			maxTargets = 1,
			chargeSeconds = 0.6,
			minDistance = 30,
			maxDistance = 55,
			projectileSpeed = 90,
			projectileRadius = 4,
			maxBounces = 7,
			bounceRadius = 25,
		},
		support = {
			id = "shield_support",
			name = "Firewall",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: damage masuk -40% dan sembuh 20% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				damageTakenMult = 0.6,
				healPercent = 0.2,
			},
		},
	},

	-- ======================================================================
	-- KELUARGA PISTOL
	--
	-- Temanya menyelidiki lalu menembak tepat sasaran. Wrench memperbaiki yang
	-- rusak; pistol mencari tahu apa yang rusak, lalu melubanginya.
	--
	-- Keluarga ini satu-satunya yang `light`-nya mengenai dari jauh, jadi dia
	-- satu-satunya yang membayar `falloffFrom`/`falloffMult`.
	-- ======================================================================

	-- PACKET RIFLE — bentuk dasar keluarga Pistol, dipakai wave 1 sampai 4.
	--
	-- Id-nya `weapon_ranged`, warisan senjata lama, dan sengaja TIDAK diganti:
	-- id adalah kunci penyimpanan. Pemain sudah memilikinya di DataStore dan
	-- sudah bisa memilihnya di loadout, jadi memakai ulang id lama berarti
	-- keluarga ini hadir tanpa satu baris migrasi data pun.
	weapon_ranged = {
		weaponId = "weapon_ranged",
		displayName = "Packet Rifle",
		light = {
			id = "rifle_ping",
			name = "Ping",
			slot = "light",
			kind = "shot",
			hint = "Satu peluru, satu musuh. Makin jauh, makin kecil damage-nya.",
			damageMult = 0.55,
			cooldown = 0.27,
			range = 45,
			maxTargets = 1,
			arcCos = 0.985,
			falloffFrom = 30,
			falloffMult = 0.6,
		},
		heavy = {
			id = "rifle_traceroute",
			name = "Traceroute",
			slot = "heavy",
			kind = "shot",
			hint = "Tembakan yang menembus satu barisan musuh. Kamu terpaku sesaat.",
			damageMult = 2.2,
			cooldown = 3,
			range = 50,
			maxTargets = 5,
			arcCos = 0.99,
			windup = 0.3,
			falloffFrom = 35,
			falloffMult = 0.75,
		},
		ranged = {
			id = "rifle_broadcast",
			name = "Broadcast",
			slot = "ranged",
			kind = "arc",
			hint = "Sekali tembak ke semua musuh di depanmu, sampai enam.",
			damageMult = 0.9,
			cooldown = 6,
			range = 30,
			maxTargets = 6,
			arcCos = 0.1,
		},
		support = {
			id = "rifle_support",
			name = "Health Check",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: sembuh 18% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				healPercent = 0.18,
			},
		},
	},

	-- ZERO-DAY MAGNUM — hadiah tiga pilihan DAMAGE.
	--
	-- Angka terbesar di seluruh game ada di sini, dan itu bukan kebetulan
	-- tematik: zero-day adalah celah yang belum diketahui siapa pun, jadi belum
	-- ada tambalannya, jadi tidak ada yang bisa menahannya.
	weapon_magnum = {
		weaponId = "weapon_magnum",
		displayName = "Zero-Day Magnum",
		light = {
			id = "magnum_exploit",
			name = "Exploit",
			slot = "light",
			kind = "shot",
			hint = "Satu peluru besar, lambat, satu musuh.",
			damageMult = 1.6,
			cooldown = 0.8,
			range = 50,
			maxTargets = 1,
			arcCos = 0.99,
			falloffFrom = 35,
			falloffMult = 0.7,
		},
		heavy = {
			id = "magnum_payload",
			name = "Payload",
			slot = "heavy",
			kind = "shot",
			hint = "Menembus seluruh lane. Damage terbesar di game ini, dan jedanya paling lama.",
			damageMult = 5,
			cooldown = 8,
			range = 60,
			maxTargets = 8,
			arcCos = 0.995,
			windup = 0.5,
		},
		ranged = {
			id = "magnum_backdoor",
			name = "Backdoor",
			slot = "ranged",
			kind = "lob",
			hint = "Menanam muatan yang meledak 2 detik kemudian.",
			damageMult = 2.4,
			cooldown = 7,
			range = 0,
			maxTargets = 6,
			chargeSeconds = 0.8,
			minDistance = 25,
			maxDistance = 60,
			projectileSpeed = 95,
			projectileRadius = 3,
			blastRadius = 10,
			fuseSeconds = 2,
		},
		support = {
			id = "magnum_support",
			name = "Full Disclosure",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: damage +30% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				damageMult = 1.3,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- BRUTEFORCE REPEATER — hadiah tiga pilihan KECEPATAN.
	--
	-- Brute force mencoba ribuan kemungkinan per detik. Tiap percobaan
	-- sendirian tidak berarti apa-apa; yang mematikan volumenya. Itu watak
	-- jalur kecepatan, ditulis ulang sebagai senjata.
	weapon_repeater = {
		weaponId = "weapon_repeater",
		displayName = "Bruteforce Repeater",
		light = {
			id = "repeater_spray",
			name = "Spray",
			slot = "light",
			kind = "shot",
			hint = "Peluru kecil, nyaris tanpa jeda. Jangkauannya paling pendek di keluarganya.",
			damageMult = 0.22,
			cooldown = 0.11,
			range = 38,
			maxTargets = 1,
			arcCos = 0.98,
			falloffFrom = 22,
			falloffMult = 0.5,
		},
		heavy = {
			id = "repeater_dictionary",
			name = "Dictionary Attack",
			slot = "heavy",
			kind = "shot",
			hint = "Ditahan: menembak terus sampai 2.5 detik. Kamu terpaku selama menembak.",
			damageMult = 0.25,
			cooldown = 6,
			range = 38,
			maxTargets = 2,
			arcCos = 0.96,
			channelSeconds = 2.5,
			tickSeconds = 0.12,
		},
		ranged = {
			id = "repeater_rainbow",
			name = "Rainbow Table",
			slot = "ranged",
			kind = "spin",
			hint = "Satu peluru ke SETIAP musuh di sekitarmu sekaligus, sampai sepuluh.",
			damageMult = 0.6,
			cooldown = 9,
			range = 40,
			maxTargets = 10,
			windup = 0.2,
			channelSeconds = 0.25,
		},
		support = {
			id = "repeater_support",
			name = "Throughput",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: kecepatan +20% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				speedMult = 1.2,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- HONEYPOT — hadiah tiga pilihan HP.
	--
	-- Honeypot adalah mesin umpan yang sengaja dipasang supaya penyerang
	-- menyerangnya, bukan menyerang yang asli. Di game bertahan Core, "membuat
	-- musuh salah sasaran" adalah cara bertahan yang paling harfiah yang ada.
	--
	-- Bandingkan dengan dua bentuk HP lain: perisai MEMINDAHKAN musuh menjauh,
	-- sandbox MENGURUNG musuh di tempat, honeypot MENGALIHKAN musuh ke sasaran
	-- palsu. Tiga cara bertahan, tiga kata kerja berbeda -- itu yang menjaga
	-- ketiganya tidak terasa sebagai senjata yang sama dengan tiga nama.
	weapon_honeypot = {
		weaponId = "weapon_honeypot",
		displayName = "Honeypot",
		light = {
			id = "honeypot_decoy",
			name = "Decoy Shot",
			slot = "light",
			kind = "shot",
			hint = "Musuh yang kena jadi lebih mudah dilukai siapa pun selama 4 detik.",
			damageMult = 0.8,
			cooldown = 0.4,
			range = 40,
			maxTargets = 1,
			arcCos = 0.98,
			falloffFrom = 26,
			falloffMult = 0.6,
			markMult = 1.15,
			markSeconds = 4,
		},
		heavy = {
			id = "honeypot_deploy",
			name = "Pasang Honeypot",
			slot = "heavy",
			kind = "deploy",
			hint = "Menaruh umpan: musuh di sekitarnya nyaris berhenti berjalan selama 10 detik.",
			damageMult = 0,
			cooldown = 14,
			range = 35,
			maxTargets = 0,
			zoneRadius = 13,
			zoneSeconds = 10,
			zoneSlowMult = 0.25,
			zoneDps = 6,
		},
		ranged = {
			id = "honeypot_tarpit",
			name = "Tarpit",
			slot = "ranged",
			kind = "lob",
			hint = "Meledak lalu meninggalkan genangan yang memperlambat selama 5 detik.",
			damageMult = 1,
			cooldown = 8,
			range = 0,
			maxTargets = 5,
			chargeSeconds = 0.8,
			minDistance = 25,
			maxDistance = 55,
			projectileSpeed = 70,
			projectileRadius = 3,
			blastRadius = 9,
			zoneRadius = 9,
			zoneSeconds = 5,
			zoneSlowMult = 0.55,
		},
		support = {
			id = "honeypot_support",
			name = "Air Gap",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: damage masuk -45% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				damageTakenMult = 0.55,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- ======================================================================
	-- KELUARGA GRANAT
	--
	-- Temanya membersihkan dalam jumlah besar. Seluruh keluarga ini memakai
	-- patokan DPS yang berbeda (lihat "PENGECUALIAN KELUARGA GRANAT" di atas):
	-- sekitar 50 DPS terhadap TIGA musuh, bukan terhadap satu.
	--
	-- Tiap lemparan punya `minDistance` yang jauh lebih besar daripada nol.
	-- Itu bukan penyetelan, itu syarat: granat yang bisa dijatuhkan di kaki
	-- sendiri menghapus seluruh kelemahan senjata area, yaitu bahwa dia tidak
	-- berguna untuk musuh yang sudah sampai ke wajahmu.
	-- ======================================================================

	-- FORK BOMB — bentuk dasar keluarga Granat, dipakai wave 1 sampai 4.
	--
	-- Id-nya `weapon_boss_a`, alasan yang sama dengan Packet Rifle: id adalah
	-- kunci penyimpanan, dan memakai ulang yang sudah dimiliki pemain berarti
	-- nol migrasi.
	--
	-- Fork bomb adalah satu baris yang menggandakan dirinya sampai mesinnya
	-- kehabisan tempat: `:(){ :|:& };:`. Keempat kemampuannya memakai kosakata
	-- proses, bukan kosakata peledak.
	weapon_boss_a = {
		weaponId = "weapon_boss_a",
		displayName = "Fork Bomb",
		light = {
			id = "fork_spawn",
			name = "Spawn",
			slot = "light",
			kind = "lob",
			hint = "Lemparan pendek yang meledak di titik jatuh. Tidak bisa dilempar ke kaki sendiri.",
			damageMult = 0.75,
			cooldown = 1.1,
			range = 0,
			maxTargets = 4,
			chargeSeconds = 0.5,
			minDistance = 14,
			maxDistance = 34,
			projectileSpeed = 60,
			projectileRadius = 3,
			blastRadius = 8,
		},
		heavy = {
			id = "fork_process_table",
			name = "Process Table",
			slot = "heavy",
			kind = "lob",
			hint = "Ledakan lebar yang mengenai sampai sepuluh musuh. Kamu terpaku sesaat.",
			damageMult = 3.2,
			cooldown = 8,
			range = 0,
			maxTargets = 10,
			windup = 0.5,
			chargeSeconds = 0.8,
			minDistance = 16,
			maxDistance = 40,
			projectileSpeed = 55,
			projectileRadius = 4,
			blastRadius = 15,
		},
		ranged = {
			id = "fork_recursion",
			name = "Recursion",
			slot = "ranged",
			kind = "lob",
			hint = "Meledak 1.5 detik setelah jatuh, lalu pecah jadi dua ledakan kecil.",
			damageMult = 1.6,
			cooldown = 7,
			range = 0,
			maxTargets = 8,
			chargeSeconds = 1,
			minDistance = 20,
			maxDistance = 65,
			projectileSpeed = 65,
			projectileRadius = 4,
			blastRadius = 11,
			fuseSeconds = 1.5,
			shardCount = 2,
		},
		support = {
			id = "fork_support",
			name = "Renice",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: sembuh 20% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				healPercent = 0.2,
			},
		},
	},

	-- KERNEL PANIC — hadiah tiga pilihan DAMAGE.
	--
	-- Kernel panic adalah saat inti sistem operasi memutuskan bahwa melanjutkan
	-- lebih berbahaya daripada berhenti, lalu menghentikan SEMUANYA sekaligus.
	-- Itu ledakan terbesar yang bisa dibenarkan oleh sebuah nama.
	weapon_panic = {
		weaponId = "weapon_panic",
		displayName = "Kernel Panic",
		light = {
			id = "panic_trap",
			name = "Trap",
			slot = "light",
			kind = "lob",
			hint = "Lemparan pendek, ledakan sedang.",
			damageMult = 0.85,
			cooldown = 1.1,
			range = 0,
			maxTargets = 4,
			chargeSeconds = 0.5,
			minDistance = 14,
			maxDistance = 34,
			projectileSpeed = 60,
			projectileRadius = 3,
			blastRadius = 8,
		},
		heavy = {
			id = "panic_halt",
			name = "Panic",
			slot = "heavy",
			kind = "lob",
			hint = "Ledakan terlebar di game ini, sampai dua belas musuh. Kamu terpaku lama.",
			damageMult = 4,
			cooldown = 10,
			range = 0,
			maxTargets = 12,
			windup = 0.7,
			chargeSeconds = 0.8,
			minDistance = 18,
			maxDistance = 42,
			projectileSpeed = 55,
			projectileRadius = 4,
			blastRadius = 18,
		},
		ranged = {
			id = "panic_coredump",
			name = "Core Dump",
			slot = "ranged",
			kind = "lob",
			hint = "Meledak 1.2 detik setelah jatuh, lalu pecah jadi tiga ledakan susulan.",
			damageMult = 2,
			cooldown = 8,
			range = 0,
			maxTargets = 8,
			chargeSeconds = 1,
			minDistance = 20,
			maxDistance = 60,
			projectileSpeed = 65,
			projectileRadius = 4,
			blastRadius = 12,
			fuseSeconds = 1.2,
			shardCount = 3,
		},
		support = {
			id = "panic_support",
			name = "Priority Boost",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: damage +30% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				damageMult = 1.3,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- BOTNET SCATTER — hadiah tiga pilihan KECEPATAN.
	--
	-- Botnet adalah pasukan komputer orang lain yang sudah dibajak, dipakai
	-- serentak untuk membanjiri satu sasaran. Banyak, kecil, dan datang dari
	-- mana-mana sekaligus.
	weapon_botnet = {
		weaponId = "weapon_botnet",
		displayName = "Botnet Scatter",
		light = {
			id = "botnet_toss",
			name = "Bot Toss",
			slot = "light",
			kind = "lob",
			hint = "Bomlet kecil, dilempar cepat. Radiusnya paling sempit di keluarganya.",
			-- Lebih besar per ledakan daripada granat lain, dan itu bukan
			-- kelonggaran: radiusnya 5 dan batas sasarannya DUA, jadi dia
			-- menukar luas dengan pukulan. Patokan keluarga granat diukur
			-- terhadap rombongan, dan rombongan yang cuma dua orang harus
			-- dibayar lebih mahal per orangnya.
			damageMult = 0.4,
			cooldown = 0.4,
			range = 0,
			maxTargets = 2,
			chargeSeconds = 0.3,
			minDistance = 12,
			maxDistance = 30,
			projectileSpeed = 75,
			projectileRadius = 2,
			blastRadius = 5,
		},
		heavy = {
			id = "botnet_ddos",
			name = "DDoS",
			slot = "heavy",
			kind = "lob",
			hint = "Ditahan: melempar bomlet terus sampai 2.5 detik. Kamu terpaku selama melempar.",
			damageMult = 0.3,
			cooldown = 7,
			range = 0,
			maxTargets = 2,
			channelSeconds = 2.5,
			tickSeconds = 0.2,
			chargeSeconds = 0.3,
			minDistance = 12,
			maxDistance = 32,
			projectileSpeed = 80,
			projectileRadius = 2,
			blastRadius = 5,
		},
		ranged = {
			id = "botnet_c2",
			name = "Command and Control",
			slot = "ranged",
			kind = "deploy",
			hint = "Menaruh sarang yang terus meledak kecil di satu titik selama 5 detik.",
			damageMult = 0,
			cooldown = 10,
			range = 50,
			maxTargets = 0,
			zoneRadius = 10,
			zoneSeconds = 5,
			zoneDps = 18,
		},
		support = {
			id = "botnet_support",
			name = "Scale Out",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: kecepatan +20% dan sembuh 12% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				speedMult = 1.2,
				healPercent = HEAL_PERCENT,
			},
		},
	},

	-- SANDBOX CHARGE — hadiah tiga pilihan HP.
	--
	-- Sandbox adalah wadah terisolasi tempat kode mencurigakan dijalankan,
	-- supaya kalau dia ternyata jahat, yang rusak cuma wadahnya. Satu-satunya
	-- bentuk di game ini yang MENGURUNG, bukan mendorong atau mengalihkan.
	weapon_sandbox = {
		weaponId = "weapon_sandbox",
		displayName = "Sandbox Charge",
		light = {
			id = "sandbox_containment",
			name = "Containment",
			slot = "light",
			kind = "lob",
			hint = "Damage-nya paling kecil di keluarganya, tapi yang kena jalan 35% lebih lambat.",
			damageMult = 0.55,
			cooldown = 1,
			range = 0,
			maxTargets = 4,
			chargeSeconds = 0.5,
			minDistance = 14,
			maxDistance = 32,
			projectileSpeed = 60,
			projectileRadius = 3,
			blastRadius = 8,
			slowMult = 0.65,
			slowSeconds = 2,
		},
		heavy = {
			id = "sandbox_dome",
			name = "Sandbox",
			slot = "heavy",
			kind = "deploy",
			hint = "Kurungan selebar 14 stud selama 6 detik: yang di dalam nyaris tidak bisa jalan.",
			damageMult = 0,
			cooldown = 16,
			range = 40,
			maxTargets = 0,
			zoneRadius = 14,
			zoneSeconds = 6,
			zoneSlowMult = 0.2,
			zoneDps = 10,
		},
		ranged = {
			id = "sandbox_quarantine",
			name = "Quarantine",
			slot = "ranged",
			kind = "lob",
			hint = "Mengunci sampai dua musuh di tempat selama 2.5 detik.",
			damageMult = 1.4,
			cooldown = 8,
			range = 0,
			maxTargets = 2,
			chargeSeconds = 0.8,
			minDistance = 20,
			maxDistance = 55,
			projectileSpeed = 80,
			projectileRadius = 3,
			blastRadius = 6,
			slowMult = 0.15,
			slowSeconds = 2.5,
		},
		support = {
			id = "sandbox_support",
			name = "Snapshot",
			slot = "support",
			kind = "support",
			hint = "Seluruh tim: damage masuk -40% dan sembuh 20% selama 8 detik.",
			damageMult = 0,
			cooldown = SUPPORT_COOLDOWN,
			range = 0,
			maxTargets = 0,
			buff = {
				seconds = BUFF_SECONDS,
				damageTakenMult = 0.6,
				healPercent = 0.2,
			},
		},
	},
}

-- Local bertipe dulu, baru dipasang ke modul: field tabel modul kehilangan
-- tipe sempitnya saat di-iterasi.
local SLOTS: { Slot } = { "light", "heavy", "ranged", "support" }
Abilities.SLOTS = SLOTS

function Abilities.nameOf(weaponId: string): string
	local set = SETS[weaponId]
	return if set ~= nil then set.displayName else weaponId
end

function Abilities.setFor(weaponId: string): Set?
	return SETS[weaponId]
end

function Abilities.get(weaponId: string, slot: Slot): Ability?
	local set = SETS[weaponId]
	if set == nil then
		return nil
	end
	if slot == "light" then
		return set.light
	elseif slot == "heavy" then
		return set.heavy
	elseif slot == "ranged" then
		return set.ranged
	end
	return set.support
end

function Abilities.isSlot(value: unknown): boolean
	return value == "light" or value == "heavy" or value == "ranged" or value == "support"
end

-- Jarak lemparan dari lama tombol ditahan, dijepit di kedua ujungnya.
--
-- Dijepit di SINI dan bukan di client karena angkanya datang dari client:
-- yang mengaku menahan tombol satu jam harus mendapat lemparan terjauh yang
-- sah, bukan proyektil yang terbang melintasi seluruh peta.
function Abilities.throwDistance(ability: Ability, charge: number): number
	local minDistance = ability.minDistance or 0
	local maxDistance = ability.maxDistance or minDistance
	local window = ability.chargeSeconds or 0
	if window <= 0 then
		return maxDistance
	end
	if charge ~= charge then
		-- NaN lolos dari perbandingan apa pun, jadi disaring lebih dulu.
		return minDistance
	end
	local ratio = math.clamp(charge / window, 0, 1)
	return minDistance + (maxDistance - minDistance) * ratio
end

local KINDS = {
	arc = true,
	leap = true,
	spin = true,
	push = true,
	throw = true,
	bounce = true,
	shot = true,
	lob = true,
	deploy = true,
	support = true,
}

-- Pengali damage satu tembakan pada jarak tertentu.
--
-- Di SINI dan bukan di CombatService karena dia dipanggil tiap peluru dan
-- karena dia harus bisa dites tanpa Roblox: peluruhan jarak adalah satu-
-- satunya harga yang dibayar keluarga Pistol, dan harga yang salah hitung
-- tidak memunculkan error apa pun -- dia cuma diam-diam membuat satu keluarga
-- lebih kuat dari dua lainnya sepanjang sisa umur game.
--
-- Senjata tanpa `falloffFrom` tidak meluruh sama sekali, dan itu memang benar:
-- jarak dekat sudah dibatasi oleh panjang kerucutnya sendiri.
function Abilities.falloffAt(ability: Ability, distance: number): number
	local from = ability.falloffFrom
	local floor = ability.falloffMult
	if from == nil or floor == nil then
		return 1
	end
	if distance ~= distance then
		-- NaN: kembalikan pengali terkecil yang sah, bukan 1. Jarak yang tidak
		-- bisa dihitung tidak boleh jadi jalan pintas ke damage penuh.
		return floor
	end
	if distance <= from then
		return 1
	end
	local span = ability.range - from
	if span <= 0 then
		return floor
	end
	local ratio = math.clamp((distance - from) / span, 0, 1)
	return 1 + (floor - 1) * ratio
end

-- Dipanggil unit test DAN sekali saat server boot. Yang diperiksa di sini
-- bukan selera desain melainkan hal-hal yang membuat kemampuan diam-diam
-- tidak melakukan apa-apa: `kind` yang tidak punya cabang di server, cooldown
-- nol yang membuat serangan tak terbatas, dan lemparan tanpa kecepatan yang
-- akan menggantung di udara selamanya.
function Abilities.validate(): (boolean, string?)
	for weaponId, set in SETS do
		if set.weaponId ~= weaponId then
			return false, string.format("%s menyimpan weaponId %s", weaponId, set.weaponId)
		end
		if set.displayName == "" then
			return false, string.format("%s tanpa nama yang bisa dibaca pemain", weaponId)
		end

		for _, slot in SLOTS do
			local ability = Abilities.get(weaponId, slot)
			if ability == nil then
				return false, string.format("%s tidak punya slot %s", weaponId, slot)
			end
			local a = ability :: Ability
			if a.slot ~= slot then
				return false, string.format("%s/%s mengaku slot %s", weaponId, slot, a.slot)
			end
			if not KINDS[a.kind] then
				return false, string.format("%s/%s kind tak dikenal: %s", weaponId, slot, a.kind)
			end
			if a.hint == "" then
				return false, string.format("%s/%s tanpa hint", weaponId, slot)
			end
			if a.cooldown <= 0 then
				return false, string.format("%s/%s cooldown harus > 0", weaponId, slot)
			end
			if a.damageMult < 0 then
				return false, string.format("%s/%s damageMult negatif", weaponId, slot)
			end

			if a.kind == "support" then
				if a.buff == nil then
					return false, string.format("%s/%s support tanpa buff", weaponId, slot)
				end
				local buff = a.buff :: Buff
				if buff.seconds <= 0 then
					return false, string.format("%s/%s buff tanpa durasi", weaponId, slot)
				end
			elseif a.kind == "deploy" then
				-- Satu-satunya jenis selain `support` yang boleh tidak melukai
				-- siapa pun saat dipakai: yang melukai zonanya, bukan
				-- pemasangannya. Tapi dia tetap harus MELAKUKAN sesuatu.
				if (a.zoneRadius or 0) <= 0 then
					return false, string.format("%s/%s deploy tanpa radius zona", weaponId, slot)
				end
				if (a.zoneSeconds or 0) <= 0 then
					return false, string.format("%s/%s deploy tanpa durasi zona", weaponId, slot)
				end
				if a.range <= 0 then
					return false,
						string.format("%s/%s deploy tanpa jarak pemasangan", weaponId, slot)
				end
				local slows = (a.zoneSlowMult or 1) < 1
				local burns = (a.zoneDps or 0) > 0
				if not slows and not burns then
					return false,
						string.format(
							"%s/%s zona tidak memperlambat dan tidak melukai",
							weaponId,
							slot
						)
				end
			else
				if a.damageMult <= 0 then
					return false, string.format("%s/%s tidak melukai siapa pun", weaponId, slot)
				end
				if a.maxTargets < 1 then
					return false, string.format("%s/%s maxTargets < 1", weaponId, slot)
				end
			end

			if a.kind == "arc" or a.kind == "push" then
				if a.arcCos == nil then
					return false, string.format("%s/%s kerucut tanpa arcCos", weaponId, slot)
				end
				if a.range <= 0 then
					return false, string.format("%s/%s kerucut tanpa jangkauan", weaponId, slot)
				end
			end

			if a.kind == "shot" then
				if a.arcCos == nil then
					return false, string.format("%s/%s tembakan tanpa arcCos", weaponId, slot)
				end
				if a.range <= 0 then
					return false, string.format("%s/%s tembakan tanpa jangkauan", weaponId, slot)
				end
				-- Dua field peluruhan harus datang berpasangan. Yang satu
				-- tanpa yang lain dibaca `falloffAt` sebagai "tidak meluruh
				-- sama sekali", dan itu persis kesalahan yang tidak akan
				-- dilaporkan siapa pun: senjatanya jadi lebih kuat.
				local from = a.falloffFrom
				local floor = a.falloffMult
				if (from == nil) ~= (floor == nil) then
					return false,
						string.format("%s/%s peluruhan jarak setengah terisi", weaponId, slot)
				end
				if from ~= nil and floor ~= nil then
					if from <= 0 or from >= a.range then
						return false,
							string.format(
								"%s/%s peluruhan mulai di %.1f, di luar jangkauan %.1f",
								weaponId,
								slot,
								from,
								a.range
							)
					end
					if floor <= 0 or floor > 1 then
						return false,
							string.format("%s/%s pengali peluruhan %.2f", weaponId, slot, floor)
					end
				end
			end

			if a.kind == "lob" then
				if (a.blastRadius or 0) <= 0 then
					return false, string.format("%s/%s lemparan tanpa radius ledak", weaponId, slot)
				end
				if (a.projectileSpeed or 0) <= 0 then
					return false, string.format("%s/%s lemparan tanpa kecepatan", weaponId, slot)
				end
				if (a.maxDistance or 0) <= 0 then
					return false, string.format("%s/%s lemparan tanpa jarak", weaponId, slot)
				end
				-- Jarak minimum wajib ada DAN wajib lebih dari nol. Alasannya
				-- di catatan keluarga Granat: granat yang bisa dijatuhkan di
				-- kaki sendiri menghapus satu-satunya kelemahan senjata area.
				if (a.minDistance or 0) <= 0 then
					return false,
						string.format("%s/%s lemparan tanpa jarak minimum", weaponId, slot)
				end
				if (a.minDistance or 0) > (a.maxDistance or 0) then
					return false,
						string.format("%s/%s jarak minimum di atas maksimum", weaponId, slot)
				end
			end

			-- Efek yang menempel juga berpasangan, dengan alasan yang sama
			-- dengan peluruhan: pengali tanpa durasi akan dibaca sebagai efek
			-- yang tidak pernah berlaku, dan hint-nya menjanjikan sesuatu yang
			-- tidak terjadi.
			if (a.slowMult == nil) ~= (a.slowSeconds == nil) then
				return false, string.format("%s/%s perlambatan setengah terisi", weaponId, slot)
			end
			if (a.markMult == nil) ~= (a.markSeconds == nil) then
				return false, string.format("%s/%s penandaan setengah terisi", weaponId, slot)
			end
			if a.slowMult ~= nil and (a.slowMult <= 0 or a.slowMult >= 1) then
				return false, string.format("%s/%s perlambatan %.2f", weaponId, slot, a.slowMult)
			end
			if a.markMult ~= nil and a.markMult <= 1 then
				return false, string.format("%s/%s penandaan %.2f", weaponId, slot, a.markMult)
			end
			if a.zoneRadius ~= nil and (a.zoneSeconds or 0) <= 0 then
				return false, string.format("%s/%s zona tanpa durasi", weaponId, slot)
			end

			if a.kind == "throw" or a.kind == "bounce" then
				if (a.projectileSpeed or 0) <= 0 then
					return false, string.format("%s/%s lemparan tanpa kecepatan", weaponId, slot)
				end
				if (a.maxDistance or 0) <= 0 then
					return false, string.format("%s/%s lemparan tanpa jarak", weaponId, slot)
				end
				if (a.projectileRadius or 0) <= 0 then
					return false, string.format("%s/%s lemparan tanpa radius", weaponId, slot)
				end
			end

			if a.kind == "bounce" and (a.maxBounces or 0) < 1 then
				return false, string.format("%s/%s pantulan tanpa batas", weaponId, slot)
			end

			if a.kind == "leap" then
				if (a.leapSeconds or 0) <= 0 then
					return false, string.format("%s/%s lompatan tanpa durasi", weaponId, slot)
				end
				if (a.slamRadius or 0) <= 0 then
					return false, string.format("%s/%s lompatan tanpa radius", weaponId, slot)
				end
			end

			if a.kind == "push" and (a.pushStuds or 0) <= 0 then
				return false, string.format("%s/%s dorongan tanpa jarak", weaponId, slot)
			end
		end
	end

	return true, nil
end

return Abilities
