--!strict
-- Abilities.luau — empat kemampuan untuk tiap bentuk senjata keluarga Wrench.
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
-- Tiap bentuk punya keempatnya, termasuk Patch Wrench polos yang dipakai
-- wave 1 sampai 4. Itu disengaja: pemain harus sudah hafal keempat tombolnya
-- SEBELUM senjatanya berganti di wave 5, supaya yang berubah di wave 5 cuma
-- rasanya, bukan cara mainnya.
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
	support = true,
}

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
