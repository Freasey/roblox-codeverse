--!strict
-- Poses.luau: data animasi karakter: sudut tiap sendi untuk tiap tindakan.
--
-- Modul murni: tanpa game:GetService, tanpa `script`, dan tanpa CFrame. Yang
-- dikembalikan cuma ANGKA. Itu bukan kerumitan yang dicari-cari, justru
-- karena bentuknya angka, seluruh animasi di game ini bisa diuji Lune tanpa
-- menjalankan Roblox sama sekali: "apakah fase 0.0 dan 0.5 pada lari benar-
-- benar cerminan satu sama lain" adalah pertanyaan yang bisa dijawab test,
-- bukan cuma dilihat dengan mata di playtest.
--
-- KENAPA ANIMASINYA DIHITUNG, BUKAN DIPUTAR DARI KLIP
--
-- Jalur biasa di Roblox adalah membuat klip di Animation Editor, meng-upload-
-- nya, lalu memutarnya lewat AnimationId. Jalur itu TIDAK dipakai di sini, dan
-- alasannya ada tiga:
--
--   1. AnimationId terikat ke akun yang meng-upload. Klip yang di-upload satu
--      anggota kelompok tidak bisa diputar di place milik anggota lain tanpa
--      di-upload ulang, file .rbxl-nya pindah, animasinya tidak ikut.
--   2. Roblox tidak menyediakan klip bawaan untuk JONGKOK. Soal 4 memintanya.
--      Jadi satu dari empat tindakan yang diminta memang harus dibuat sendiri,
--      bagaimanapun caranya.
--   3. Animasi yang berupa angka bisa diikat ke kecepatan sungguhan karakter.
--      Klip berjalan pada kecepatan tetap; yang di sini ikut melambat saat
--      pemain jongkok dan ikut cepat saat berlari, tanpa klip tambahan.
--
-- Konsekuensinya jujur dan disebutkan di laporan: gerakan hasil hitungan ini
-- lebih sederhana daripada klip yang dianimasikan tangan per keyframe.
--
-- ARAH PUTARAN TIAP SENDI
--
-- Angka di bawah tidak bisa dibaca tanpa tahu arah sumbunya, jadi ini
-- diturunkan sekali di sini. Pada rig R15, tiap Motor6D memutar Part1
-- terhadap sumbu Part0. Sumbu torso: +X kanan, +Y atas, -Z DEPAN.
--
--   Paha menunjuk ke -Y. Diputar +X sebesar t, komponen Z-nya jadi -sin(t),
--   yaitu ke arah -Z. Jadi: PINGGUL +X = kaki maju.
--   Lengan atas juga menunjuk -Y, jadi BAHU +X = lengan maju.
--   Betis menekuk ke BELAKANG (+Z), jadi LUTUT bertekuk di -X.
--   Lengan bawah menekuk ke DEPAN (-Z), jadi SIKU bertekuk di +X.
--   Torso atas menunjuk +Y. Condong ke depan berarti puncaknya ke -Z, dan
--   dari hitungan yang sama itu berarti PINGGANG condong depan di -X.
--   Leher mengikuti torso atas: menunduk di -X.
--   Bahu diputar +Z menggeser lengan ke +X (kanan). Jadi lengan MERENGGANG
--   dari badan berarti +Z untuk lengan kanan dan -Z untuk lengan kiri.
--
-- Kalau saat playtest ternyata kaki berayun terbalik, yang salah adalah satu
-- tanda ini untuk seluruh game, bukan satu pose. Karena itu disediakan
-- `SWING_SIGN` di bawah: ubah satu angka, bukan tiga puluh.

local Poses = {}

-- Pengali tanda untuk seluruh ayunan maju-mundur (pinggul, bahu, siku, lutut).
-- Ditulis sebagai konstanta supaya kalau turunan arah sumbu di atas keliru,
-- perbaikannya satu baris dan tidak ada pose yang ketinggalan diperbaiki.
local SWING_SIGN = 1

-- Satu entri pose: { rx, ry, rz, tx, ty, tz }.
-- Rotasi dalam RADIAN, translasi dalam STUD. Translasi hanya dipakai sendi
-- `Root` (naik-turun badan saat lari dan saat jongkok); sendi lain memakai
-- rotasi saja.
export type JointPose = { number }
export type Pose = { [string]: JointPose }

-- Sendi R15 yang dianimasikan. Dipakai juga oleh controller di client sebagai
-- daftar Motor6D yang perlu di-cache, supaya dua tempat tidak punya daftar
-- sendiri yang bisa berbeda.
Poses.JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"RightShoulder",
	"RightElbow",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}

Poses.STATES = { "idle", "run", "crouch", "dash", "jump", "fall" }

local TAU = math.pi * 2

-- Panjang kaki rig R15 (paha + betis), dalam stud. Dipakai menghitung panjang
-- langkah, jadi dia bukan angka hiasan: salah di sini berarti kaki menggeser
-- di lantai.
Poses.LEG_LENGTH = 4.4

-- Amplitudo ayunan pinggul pada kecepatan penuh, dalam radian.
local HIP_SWING = 0.85

-- SIKAP ISTIRAHAT LENGAN. Dipakai BERSAMA oleh pose diam dan pose lari, dan
-- itulah gunanya ditulis sebagai konstanta alih-alih diketik dua kali.
--
-- Pose lari memakai kedua angka ini sebagai titik awal, lalu menambahkan
-- ayunan sebanding kecepatan di atasnya. Akibatnya `run(fase, 0)` menghasilkan
-- sikap lengan yang SAMA PERSIS dengan pose diam, jadi peralihan berhenti
-- berjalan tidak punya lompatan sudut sama sekali.
--
-- Kalau salah satunya diubah, yang satunya ikut berubah sendiri. Versi
-- sebelumnya menulis angkanya dua kali, dan saat angka di pose diam dinaikkan
-- dari 0.08 ke 0.15, pose lari tertinggal di angka lama tanpa ada yang sadar.
local REST_SHOULDER_SPREAD = 0.15
local REST_ELBOW = 0.12

-- Diekspor supaya test bisa memeriksa kontinuitas idle/lari tanpa menebak
-- angkanya sendiri.
Poses.REST_SHOULDER_SPREAD = REST_SHOULDER_SPREAD
Poses.REST_ELBOW = REST_ELBOW

-- BERAPA LANGKAH PER DETIK, dan kenapa ini dihitung, bukan dipatok.
--
-- Versi sebelumnya memakai irama tetap: `0.75 + 1.35 * amp` siklus per detik,
-- dengan `amp = kecepatan / WalkSpeed`. Kelihatannya masuk akal, tapi ada
-- lubang yang membuat lari terlihat salah dan sulit disebut kenapa:
-- `WalkSpeed` IKUT BERUBAH mengikuti sikap badan. Saat sprint, WalkSpeed jadi
-- 25 dan kecepatan sungguhan juga 25, jadi `amp` tetap 1, dan iramanya
-- tetap sama persis dengan berjalan. Pemain bergerak 56% lebih cepat dengan
-- jumlah langkah yang sama, dan telapak kakinya menggeser di lantai.
--
-- Menggeser di lantai ("foot skating") adalah satu hal yang paling cepat
-- membuat gerakan terbaca sebagai animasi amatir, bahkan oleh orang yang tidak
-- tahu namanya.
--
-- Hubungan yang harus dipenuhi supaya kaki tidak menggeser cuma satu:
--
--     kecepatan = irama x 2 x panjang langkah
--     panjang langkah = 2 x panjang kaki x sin(sudut ayun)
--
-- Satu persamaan, dua hal yang bisa ditentukan. Percobaan pertama menetapkan
-- SUDUT AYUN lalu menghitung irama, dan test langsung menunjukkan kenapa itu
-- keliru: iramanya nyaris tidak berubah (1,67 langkah/detik saat merayap
-- 3 stud/detik, 1,89 saat sprint 25). Karakternya melangkah secepat orang
-- sprint sambil memindahkan kaki 0,9 stud, terbaca sebagai menyeret kaki.
--
-- Jadi dibalik: IRAMA yang ditetapkan dari kecepatan, dan sudut ayun yang
-- dihitung dari sisanya. Ini juga yang lebih dekat ke gerak manusia, orang
-- yang mempercepat langkah menambah frekuensi DAN panjang langkah sekaligus.
--
-- Mengembalikan (irama dalam siklus per detik, sudut ayun pinggul dalam
-- radian). Keduanya dipakai bersama; memakai salah satunya dengan angka lain
-- mengembalikan masalah geser yang baru saja dibuang.
local MAX_SWING = 0.95
local CADENCE_BASE = 1.1
local CADENCE_PER_SPEED = 0.055
local CADENCE_CAP = 2.8

function Poses.gait(speed: number): (number, number)
	if speed < 0.1 then
		return 0, 0
	end

	local cadence = math.clamp(CADENCE_BASE + speed * CADENCE_PER_SPEED, CADENCE_BASE, CADENCE_CAP)
	local stepLength = speed / (2 * cadence)
	local sinAngle = stepLength / (2 * Poses.LEG_LENGTH)

	local maxSin = math.sin(MAX_SWING)
	if sinAngle > maxSin then
		-- Langkah yang dibutuhkan lebih panjang daripada yang sanggup dicapai
		-- kaki. Yang dinaikkan iramanya, BUKAN sudutnya: kaki yang direntang
		-- melebihi batas ini terlihat seperti split, dan tetap tidak akan
		-- menutup selisihnya.
		sinAngle = maxSin
		cadence = speed / (2 * (2 * Poses.LEG_LENGTH * maxSin))
	end

	return cadence, math.asin(sinAngle)
end

local function j(rx: number, ry: number, rz: number, ty: number?): JointPose
	return { rx, ry, rz, 0, ty or 0, 0 }
end

-- --------------------------------------------------------------------------
-- idle, berdiri diam
-- --------------------------------------------------------------------------
--
-- Yang membedakan "diam" dari "patung" cuma satu hal: napas. Amplitudonya
-- sengaja kecil (di bawah 0.04 radian, sekitar 2 derajat). Lebih besar dari
-- itu dan karakter terlihat bergoyang, bukan bernapas.
local function idle(phase: number): Pose
	local b = math.sin(phase * TAU)

	-- Perpindahan berat badan, berjalan pada sepertiga kecepatan napas.
	--
	-- Napas saja membuat karakter terlihat bernapas tapi tetap terpaku di satu
	-- titik. Manusia yang berdiri lama memindahkan berat dari satu kaki ke
	-- kaki lain, pelan dan tidak teratur. Frekuensi yang BUKAN kelipatan
	-- frekuensi napas itu yang penting: kalau kelipatan, keduanya kembali
	-- sefase secara berkala dan matanya menangkap pengulangan.
	local shift = math.sin(phase * TAU * 0.37)

	return {
		Root = j(0, shift * 0.02, shift * 0.035, b * 0.035),
		Waist = j(-0.02 + b * 0.015, shift * -0.03, shift * -0.02),
		Neck = j(0.012 - b * 0.012, shift * 0.02, 0),

		-- Lengan merenggang dari badan supaya siluetnya tidak jadi satu balok.
		-- Dinaikkan dari 0.08 ke 0.15 radian setelah melihat rekaman playtest:
		-- pada 0.08 lengan masih menyentuh sisi rompi, dan ayunannya hilang di
		-- dalam bayangan badan sendiri.
		LeftShoulder = j(b * 0.03 * SWING_SIGN, 0, -REST_SHOULDER_SPREAD),
		RightShoulder = j(b * 0.03 * SWING_SIGN, 0, REST_SHOULDER_SPREAD),
		LeftElbow = j((REST_ELBOW + b * 0.03) * SWING_SIGN, 0, 0),
		RightElbow = j((REST_ELBOW + b * 0.03) * SWING_SIGN, 0, 0),

		LeftHip = j(0, 0, 0),
		RightHip = j(0, 0, 0),
		LeftKnee = j(-0.03 * SWING_SIGN, 0, 0),
		RightKnee = j(-0.03 * SWING_SIGN, 0, 0),
		LeftAnkle = j(0, 0, 0),
		RightAnkle = j(0, 0, 0),
	}
end

-- --------------------------------------------------------------------------
-- run, berlari
-- --------------------------------------------------------------------------
--
-- `amp` adalah kecepatan ternormalisasi 0..1. Dia mengalikan SELURUH
-- amplitudo, jadi pose ini sekaligus menjadi pose berjalan saat amp kecil.
-- Itu yang membuat tidak perlu ada klip "walk" terpisah: satu rumus, dua
-- tampilan, dan peralihannya mulus karena memang satu nilai yang berubah.
--
-- "SELURUH amplitudo" itu syarat, bukan keterangan, dan ada test yang
-- menjaganya: `run(phase, 0)` harus menghasilkan pose netral, semua sendi
-- nol. Versi pertama fungsi ini punya dua suku tetap yang tidak dikalikan
-- `amp` (lengan merenggang 0.08 dan siku menekuk 0.3), dan akibatnya pose lari
-- pada kecepatan nyaris nol tetap berbeda 0.18 radian dari pose diam. Pemain
-- yang berhenti berjalan karena itu menyentak sedikit di sendi sikunya, dan
-- sentakan sebesar itu terlalu kecil untuk dicari penyebabnya lewat mata,
-- yang menemukannya test, bukan playtest.
local function run(phase: number, amp: number, swing: number): Pose
	local s = math.sin(phase * TAU)
	local c = math.cos(phase * TAU)

	-- Lutut menekuk hanya saat kakinya ada di belakang badan. `math.max(0, -s)`
	-- untuk kaki kanan: bernilai nol sepanjang ayunan maju, lalu naik mulus
	-- sampai 1 di titik paling belakang. Tanpa ini kedua lutut menekuk
	-- bersamaan dan larinya terlihat seperti meloncat-loncat.
	local rightBack = math.max(0, -s)
	local leftBack = math.max(0, s)

	-- Sudut pinggul dan lutut dihitung lebih dulu, karena pergelangan kaki
	-- dihitung DARI keduanya (lihat catatan "menapak rata" di bawah).
	local leftHip = -s * swing
	local rightHip = s * swing
	local leftKnee = -(0.16 + 0.8 * leftBack) * amp
	local rightKnee = -(0.16 + 0.8 * rightBack) * amp

	-- MENAPAK RATA. Telapak kaki harus mendatar saat berada di bawah badan,
	-- dan boleh miring saat melayang. Tanpa ini karakter berlari dengan ujung
	-- kaki menunjuk ke bawah terus-menerus, terlihat seperti balerina, dan
	-- itu satu lagi penanda animasi yang dibuat seadanya.
	--
	-- `1 - |s|` adalah perkiraan "seberapa dekat kaki ini ke titik terendah":
	-- bernilai 1 tepat saat kaki ada di bawah badan, turun ke 0 di ujung
	-- ayunan depan maupun belakang. Pergelangan melawan jumlah sudut pinggul
	-- dan lutut sebanding nilai itu.
	local plant = 1 - math.abs(s)
	local leftAnkle = -(leftHip + leftKnee) * plant * 0.85
	local rightAnkle = -(rightHip + rightKnee) * plant * 0.85

	return {
		-- Badan naik-turun dua kali per langkah, karena itu `math.abs`:
		-- satu puncak saat kaki kiri menapak, satu lagi saat kaki kanan.
		--
		-- Pinggul juga BERPUTAR mengikuti langkah (sumbu Y). Ini pasangan dari
		-- putaran torso di bawah: manusia berlari dengan bahu dan pinggul
		-- berlawanan arah, dan tanpa itu badan atas terlihat kaku seperti
		-- papan yang kakinya digerakkan dari bawah.
		Root = j(0, s * 0.07 * amp, s * 0.04 * amp, math.abs(c) * 0.09 * amp),

		-- Condong ke depan sebanding kecepatan. Ini yang paling membuat lari
		-- terbaca sebagai lari dan bukan berjalan cepat. Sumbu Y-nya memutar
		-- torso berlawanan dengan pinggul.
		Waist = j(-0.17 * amp, -s * 0.13 * amp, 0),
		-- Leher melawan condongnya badan DAN melawan putaran torso, supaya
		-- kepala tetap menghadap ke arah lari. Kepala yang ikut berputar
		-- bersama bahu membuat pemain terlihat celingukan sambil berlari.
		Neck = j(0.13 * amp, s * 0.1 * amp, 0),

		-- Lengan berlawanan fase dengan kaki di sisi yang sama: kaki kanan
		-- maju bersamaan dengan lengan kiri maju. Itu cara manusia berjalan,
		-- dan kalau dibuat sefase hasilnya langsung terlihat aneh.
		LeftShoulder = j(s * 0.72 * amp * SWING_SIGN, 0, -(REST_SHOULDER_SPREAD + 0.1 * amp)),
		RightShoulder = j(-s * 0.72 * amp * SWING_SIGN, 0, REST_SHOULDER_SPREAD + 0.1 * amp),
		LeftElbow = j((REST_ELBOW + (0.58 + 0.2 * math.abs(s)) * amp) * SWING_SIGN, 0, 0),
		RightElbow = j((REST_ELBOW + (0.58 + 0.2 * math.abs(s)) * amp) * SWING_SIGN, 0, 0),

		LeftHip = j(leftHip * SWING_SIGN, 0, 0),
		RightHip = j(rightHip * SWING_SIGN, 0, 0),
		LeftKnee = j(leftKnee * SWING_SIGN, 0, 0),
		RightKnee = j(rightKnee * SWING_SIGN, 0, 0),
		LeftAnkle = j(leftAnkle * SWING_SIGN, 0, 0),
		RightAnkle = j(rightAnkle * SWING_SIGN, 0, 0),
	}
end

-- --------------------------------------------------------------------------
-- crouch, jongkok
-- --------------------------------------------------------------------------
--
-- Roblox tidak punya klip jongkok, jadi inilah satu-satunya tindakan yang
-- diminta Soal 4 yang memang WAJIB dibuat sendiri, bagaimanapun caranya.
--
-- SUDUTNYA DIHITUNG, BUKAN DIKIRA-KIRA. Menurunkan badan lewat `Root` saja
-- akan menenggelamkan kaki ke dalam lantai, karena kaki menempel pada torso
-- bawah dan ikut turun bersamanya. Yang benar: pinggul dan lutut menekuk
-- sehingga telapak kaki NAIK terhadap torso, sebanyak badan diturunkan.
--
-- Dengan panjang paha dan betis masing-masing sekitar 2.2 stud, menekuk
-- pinggul sebesar t dan lutut sebesar -2t menaikkan telapak kaki kira-kira
-- sebesar 2 * 2.2 * (1 - cos t). Untuk t = 0.9 radian hasilnya 1.67 stud,
-- dan itulah sebabnya `Root` diturunkan 1.6, bukan angka yang terasa enak
-- dilihat. Ketiganya harus berubah bersama; mengubah salah satu saja membuat
-- karakter melayang atau terbenam.
local CROUCH_HIP = 0.9
local CROUCH_DROP = -1.6

local function crouch(phase: number, amp: number): Pose
	local b = math.sin(phase * TAU)
	-- Saat jongkok sambil bergerak, kaki tetap melangkah, amplitudonya kecil
	-- karena langkah jongkok memang pendek.
	local step = math.sin(phase * TAU) * 0.3 * amp

	return {
		Root = j(0, 0, 0, CROUCH_DROP + b * 0.02),
		-- Badan condong ke depan menyeimbangkan pinggul yang mundur. Tanpa ini
		-- karakter terlihat duduk di kursi tak terlihat, bukan berjongkok.
		Waist = j(-0.42 + b * 0.01, 0, 0),
		Neck = j(0.34, 0, 0),

		LeftShoulder = j((-0.1 + step) * SWING_SIGN, 0, -0.22),
		RightShoulder = j((-0.1 - step) * SWING_SIGN, 0, 0.22),
		LeftElbow = j(0.95 * SWING_SIGN, 0, 0),
		RightElbow = j(0.95 * SWING_SIGN, 0, 0),

		LeftHip = j((CROUCH_HIP - step) * SWING_SIGN, 0, 0),
		RightHip = j((CROUCH_HIP + step) * SWING_SIGN, 0, 0),
		LeftKnee = j(-CROUCH_HIP * 2 * SWING_SIGN, 0, 0),
		RightKnee = j(-CROUCH_HIP * 2 * SWING_SIGN, 0, 0),
		-- Pergelangan mengimbangi sisa kemiringan supaya telapak tetap datar
		-- di lantai, bukan berjinjit.
		LeftAnkle = j(CROUCH_HIP * SWING_SIGN, 0, 0),
		RightAnkle = j(CROUCH_HIP * SWING_SIGN, 0, 0),
	}
end

-- --------------------------------------------------------------------------
-- dash, lesatan pendek
-- --------------------------------------------------------------------------
--
-- Cuma tampil 0.22 detik, jadi yang penting SILUETNYA, bukan kehalusannya:
-- badan rendah ke depan, satu kaki menjejak di belakang, kedua lengan tersapu
-- ke belakang. Dalam waktu sesingkat itu mata cuma sempat menangkap bentuk.
local function dash(): Pose
	return {
		Root = j(0, 0, 0, -0.5),
		Waist = j(-0.62, 0, 0),
		Neck = j(0.5, 0, 0),

		-- Lengan ke belakang, bukan ke depan: itu bentuk tubuh yang dibaca
		-- orang sebagai "melesat", bukan "mendorong".
		LeftShoulder = j(-0.95 * SWING_SIGN, 0, -0.35),
		RightShoulder = j(-0.95 * SWING_SIGN, 0, 0.35),
		LeftElbow = j(0.3 * SWING_SIGN, 0, 0),
		RightElbow = j(0.3 * SWING_SIGN, 0, 0),

		LeftHip = j(0.95 * SWING_SIGN, 0, 0),
		RightHip = j(-0.75 * SWING_SIGN, 0, 0),
		LeftKnee = j(-1.15 * SWING_SIGN, 0, 0),
		RightKnee = j(-0.35 * SWING_SIGN, 0, 0),
		LeftAnkle = j(0.25 * SWING_SIGN, 0, 0),
		RightAnkle = j(0.45 * SWING_SIGN, 0, 0),
	}
end

-- --------------------------------------------------------------------------
-- jump, fase naik
-- --------------------------------------------------------------------------
--
-- Dipisah dari `fall` karena bentuk tubuhnya memang berbeda, bukan sekadar
-- supaya ada dua state: saat naik lutut ditarik ke dada, saat jatuh kaki
-- terjulur mencari pijakan. Satu pose untuk keduanya membuat lompatan terlihat
-- menggantung.
local function jump(): Pose
	return {
		Root = j(0, 0, 0, 0),
		Waist = j(-0.12, 0, 0),
		Neck = j(0.1, 0, 0),

		LeftShoulder = j(-0.42 * SWING_SIGN, 0, -0.9),
		RightShoulder = j(-0.42 * SWING_SIGN, 0, 0.9),
		LeftElbow = j(0.8 * SWING_SIGN, 0, 0),
		RightElbow = j(0.8 * SWING_SIGN, 0, 0),

		LeftHip = j(0.55 * SWING_SIGN, 0, 0),
		RightHip = j(0.5 * SWING_SIGN, 0, 0),
		LeftKnee = j(-1.0 * SWING_SIGN, 0, 0),
		RightKnee = j(-0.9 * SWING_SIGN, 0, 0),
		LeftAnkle = j(0.2 * SWING_SIGN, 0, 0),
		RightAnkle = j(0.2 * SWING_SIGN, 0, 0),
	}
end

-- --------------------------------------------------------------------------
-- fall, melayang turun
-- --------------------------------------------------------------------------
local function fall(): Pose
	return {
		Root = j(0, 0, 0, 0),
		Waist = j(0.08, 0, 0),
		Neck = j(-0.06, 0, 0),

		LeftShoulder = j(-0.12 * SWING_SIGN, 0, -1.25),
		RightShoulder = j(-0.12 * SWING_SIGN, 0, 1.25),
		LeftElbow = j(0.35 * SWING_SIGN, 0, 0),
		RightElbow = j(0.35 * SWING_SIGN, 0, 0),

		LeftHip = j(0.24 * SWING_SIGN, 0, 0),
		RightHip = j(0.1 * SWING_SIGN, 0, 0),
		LeftKnee = j(-0.45 * SWING_SIGN, 0, 0),
		RightKnee = j(-0.2 * SWING_SIGN, 0, 0),
		LeftAnkle = j(0, 0, 0),
		RightAnkle = j(0, 0, 0),
	}
end

-- --------------------------------------------------------------------------
-- Serangan: lapisan di ATAS pose yang sedang berjalan
-- --------------------------------------------------------------------------
--
-- Berbeda dari enam state di atas, ini BUKAN pose utuh. Yang dikembalikan cuma
-- sendi yang benar-benar dipakai menyerang; sisanya dibiarkan apa adanya.
--
-- Alasannya: menyerang tidak membatalkan apa yang sedang dilakukan pemain.
-- Seseorang bisa menembak sambil berlari, dan kalau serangan mengembalikan
-- pose utuh, kakinya akan berhenti melangkah setiap kali dia menembak,
-- empat kali per detik dengan Packet Rifle.
--
-- `t` berjalan 0..1 sepanjang satu gerakan.

-- Durasi tiap jenis serangan, dalam detik. Jarak dekat lebih lama karena
-- ayunan memang perjalanan; jarak jauh pendek karena yang digambarkan cuma
-- hentakan laras.
-- SATU GERAKAN PER KEMAMPUAN, BUKAN SATU PER JENIS SENJATA.
--
-- Sebelumnya cuma ada dua: "melee" dan "ranged". Itu cukup saat tiap senjata
-- punya satu serangan. Sejak tiap bentuk punya empat kemampuan, dua gerakan
-- berarti lompat-hantam palu, putaran rod, dorongan perisai, dan pukulan biasa
-- semuanya memakai ayunan tangan yang sama -- dan pemain tidak bisa melihat
-- bedanya sama sekali.
--
-- Kuncinya `kind` milik kemampuan (`Abilities.luau`), bukan slot-nya, karena
-- itu yang benar-benar menentukan bentuk gerakannya: "throw" tetap lemparan
-- entah dia di slot klik kanan wrench atau rod. Satu pengecualian, "arc", yang
-- dipecah jadi ringan dan berat: keduanya ayunan, tapi yang berat punya
-- tarikan ke belakang yang jauh lebih dalam dan badan yang ikut berputar, dan
-- memakai gerakan yang sama untuk keduanya membuang satu-satunya isyarat bahwa
-- serangan berat memang berat.
Poses.MOVES = {
	"arc_light",
	"arc_heavy",
	"leap",
	"spin",
	"push",
	"throw",
	"support",
	"shoot",
	"shoot_heavy",
	"shoot_fast",
	"shoot_charged",
	"shoot_sweep",
	"shoot_around",
	"launch",
	"launch_heavy",
	"deploy",
}

-- Durasi tiap gerakan, dalam detik.
--
-- Angka-angka ini TIDAK disalin dari `cooldown` di Abilities.luau, dan itu
-- disengaja: cooldown mengatur kapan boleh menyerang lagi, durasi mengatur
-- berapa lama gerakannya terlihat. Lompat-hantam ber-cooldown 7 detik tapi
-- gerakannya selesai di bawah satu detik -- kalau keduanya disamakan, pemain
-- berdiri dengan palu terangkat selama enam detik setelah hantamannya mendarat.
--
-- Yang mengikat keduanya cuma satu arah: durasi tidak boleh LEBIH PANJANG dari
-- cooldown, kalau tidak gerakan berikutnya memotong yang sekarang. Dijaga tes.
Poses.ATTACK_DURATION = {
	-- 0.28 dan bukan 0.36 seperti dulu, karena Debug Rod memukul tiap 0.30
	-- detik. Dengan 0.36, tiap pukulan rod dipotong sebelum sampai ke
	-- hentakannya, dan yang terlihat bukan "terpotong" melainkan lengan yang
	-- bergetar di tengah ayunan tanpa pernah menghantam. Tes menjaganya.
	arc_light = 0.28,
	arc_heavy = 0.58,
	leap = 0.85,
	spin = 0.72,
	push = 0.52,
	throw = 0.52,
	support = 0.7,
	shoot = 0.2,
	-- Magnum menembak tiap 0.8 detik dan pelurunya 3.4x damage Packet Rifle.
	-- 0.34 dipilih supaya hentakannya sempat terlihat sampai habis; lebih
	-- panjang dari itu dan dia mulai memakan jeda antar tembakan.
	shoot_heavy = 0.34,
	-- 0.10, dan angka ini bukan selera: Bruteforce Repeater menembak tiap
	-- 0.11 detik. Gerakan 0.2 detik yang sekarang dipakai semua senjata api
	-- akan dipotong di tengah SETIAP tembakan, dan yang terlihat bukan
	-- tembakan beruntun melainkan lengan yang bergetar terus.
	shoot_fast = 0.1,
	-- Tembakan besar slot KEDUA, cooldown-nya 3 sampai 8 detik di keempat
	-- senjata api. Dia panjang karena yang digambarkan bukan hentakannya
	-- melainkan persiapannya: senjata yang ditahan sebentar sebelum meletus
	-- adalah satu-satunya cara memberi tahu pemain lain bahwa yang keluar ini
	-- bukan tembakan biasa.
	shoot_charged = 0.5,
	-- Menyapu kerucut di depan. Broadcast ber-cooldown 6 detik dan mengenai
	-- enam musuh sekaligus, jadi 0.45 masih jauh di dalam jedanya.
	shoot_sweep = 0.45,
	-- Berputar penuh sambil menembak. Rainbow Table punya windup 0.2 dan
	-- channel 0.25 detik; 0.6 menutupi keduanya, jadi putarannya tidak
	-- berhenti sebelum peluru terakhirnya keluar.
	shoot_around = 0.6,
	launch = 0.34,
	launch_heavy = 0.6,
	deploy = 0.65,
} :: { [string]: number }

-- Nama gerakan untuk sebuah kemampuan. Ditulis di sini, bukan di server
-- maupun di client, supaya yang memilih gerakan dan yang menggambarnya tidak
-- pernah bisa punya daftar yang berbeda.
--
-- `bounce` memakai gerakan lempar yang sama: yang membedakan keduanya terjadi
-- SESUDAH benda lepas dari tangan, dan badan pelemparnya tidak tahu apa-apa
-- soal itu.
--
-- KENAPA SENJATANYA IKUT MENENTUKAN, BUKAN CUMA `kind`
--
-- Sampai ada keluarga Pistol dan Granat, `kind` sendirian cukup. Dengan dua
-- belas bentuk dia tidak lagi cukup, dan kegagalannya ada dua:
--
--   Tujuh kemampuan berbeda ber-`kind` "shot", dari Packet Rifle sampai
--   Zero-Day Magnum, semuanya memutar hentakan 0.2 detik yang sama. Magnum
--   menembak tiap 0.8 detik dengan 3.4x damage; Bruteforce Repeater menembak
--   tiap 0.11 detik. Dua senjata yang kecepatannya tujuh kali berbeda terlihat
--   persis sama -- dan yang lebih buruk, gerakan 0.2 detik itu TIDAK PERNAH
--   selesai pada Repeater.
--
--   Sepuluh kemampuan ber-`kind` "lob" memutar lemparan tangan overhand,
--   termasuk empat pelontar bertabung. Orang yang memegang tabung sepanjang
--   tiga stud lalu melemparkannya seperti bola kasti bukan animasi yang
--   kurang halus, itu animasi yang salah.
--
-- Jadi yang dikirim sekarang `weaponId` juga. Dia opsional: pemanggil lama
-- yang tidak mengirimnya tetap mendapat gerakan yang sama seperti dulu.
-- Kedelapan bentuk keluarga Pistol dan Granat. Diketik di sini dan bukan
-- dibaca dari `Families` supaya modul ini tetap murni angka tanpa dependensi,
-- dan supaya dia bisa dites dengan Lune tanpa memuat separuh game. Yang
-- menjaga daftar ini tetap cocok sebuah test: kalau keluarga keempat
-- ditambahkan dan lupa didaftarkan di sini, test itu yang gagal, bukan
-- pemain yang melihat senapannya diayunkan seperti palu.
local FIREARMS: { [string]: boolean } = {
	weapon_ranged = true,
	weapon_magnum = true,
	weapon_repeater = true,
	weapon_honeypot = true,
	weapon_boss_a = true,
	weapon_panic = true,
	weapon_botnet = true,
	weapon_sandbox = true,
}
Poses.FIREARMS = FIREARMS

local LAUNCHERS: { [string]: boolean } = {
	weapon_boss_a = true,
	weapon_panic = true,
	weapon_botnet = true,
	weapon_sandbox = true,
}

local SHOT_MOVES: { [string]: string } = {
	weapon_magnum = "shoot_heavy",
	weapon_repeater = "shoot_fast",
}

function Poses.moveFor(kind: string, slot: string, weaponId: string?): string
	local firearm = weaponId ~= nil and FIREARMS[weaponId]

	if kind == "arc" then
		-- `kind` di game ini menyatakan BENTUK SASARAN, bukan gerakan: "arc"
		-- berarti kerucut di depan pemain. Di wrench kerucut itu memang
		-- dihasilkan oleh ayunan, di senapan oleh sapuan tembakan.
		if firearm then
			return "shoot_sweep"
		end
		return if slot == "light" then "arc_light" else "arc_heavy"
	elseif kind == "spin" then
		-- Begitu juga "spin": sasarannya melingkari pemain. Yang berputar
		-- tetap badannya, yang berbeda apa yang dilakukan lengannya.
		if firearm then
			return "shoot_around"
		end
		return "spin"
	elseif kind == "bounce" then
		return "throw"
	elseif kind == "shot" then
		-- Slot kedua selalu tembakan besar, senjatanya apa pun: di keempat
		-- senjata api slot itu ber-cooldown 3 detik ke atas, dan kemampuan
		-- yang cuma bisa dipakai sekali tiap beberapa detik harus terlihat
		-- berbeda dari yang bisa ditahan terus.
		if slot == "heavy" then
			return "shoot_charged"
		end
		-- Packet Rifle dan Honeypot tetap memakai hentakan sedang yang sudah
		-- ada; cuma dua senjata yang punya hentakannya sendiri, dan keduanya
		-- karena kecepatan tembaknya memaksa.
		local own = if weaponId ~= nil then SHOT_MOVES[weaponId] else nil
		return if own ~= nil then own else "shoot"
	elseif kind == "deploy" then
		-- Memasang perangkat di tanah. Dulu ini memutar lemparan, dan itu
		-- membuang satu-satunya isyarat bahwa yang dipasang TINGGAL di tempat.
		return "deploy"
	elseif kind == "lob" then
		-- Lontaran dari tabung, atau lemparan tangan? Yang menentukan bukan
		-- kemampuannya tapi benda yang dipegang: pistol melempar granat dengan
		-- tangan, pelontar menembakkannya.
		if weaponId ~= nil and LAUNCHERS[weaponId] then
			-- Kernel Panic selalu berat: itu seluruh identitasnya. Tiga
			-- pelontar lain memakai lontaran berat cuma di slot kedua.
			-- Kernel Panic berat di slot kedua dan ketiga, tapi TIDAK di slot
			-- pertama: "Trap" cuma lemparan pendek berledakan sedang, dan
			-- memberinya gerakan terberat di game ini membuat serangan
			-- teringannya terlihat lebih mahal daripada "Panic" sendiri.
			if slot ~= "light" and (weaponId == "weapon_panic" or slot == "heavy") then
				return "launch_heavy"
			end
			return "launch"
		end
		return "throw"
	elseif Poses.ATTACK_DURATION[kind] ~= nil then
		return kind
	end
	-- Jenis yang belum punya gerakan sendiri jatuh ke ayunan ringan, bukan ke
	-- diam: tangan yang tidak bergerak sama sekali terbaca sebagai serangan
	-- yang tidak keluar.
	return "arc_light"
end

-- Melambat di ujung. Dipakai untuk bagian gerakan yang BERHENTI, bukan yang
-- menghantam.
local function easeOut(t: number): number
	local inv = 1 - t
	return 1 - inv * inv * inv
end

-- Satu puncak di tengah, nol di kedua ujung. Dipakai untuk bagian yang pergi
-- lalu kembali, seperti badan yang naik saat melompat.
local function hump(t: number): number
	return math.sin(math.clamp(t, 0, 1) * math.pi)
end

-- Potongan 0..1 dari sebuah rentang. Mengembalikan 0 sebelum `from` dan 1
-- sesudah `to`, jadi fase yang belum tiba tidak pernah ikut menggerakkan apa
-- pun.
local function seg(t: number, from: number, to: number): number
	if to <= from then
		return if t >= to then 1 else 0
	end
	return math.clamp((t - from) / (to - from), 0, 1)
end

local function arcPose(t: number, heavy: boolean): Pose
	-- Dua fase. Ayunan yang kecepatannya rata terlihat seperti lengan yang
	-- didorong, bukan diayunkan: tenaga ada pada perbedaan kecepatan antara
	-- tarikan ke belakang yang lambat dan hentakan ke depan yang cepat.
	local split = if heavy then 0.42 else 0.35
	local windup = seg(t, 0, split)
	local swing = seg(t, split, 1)

	-- Pangkat tiga pada hentakan: nyaris diam di awal lalu melesat di akhir.
	local strike = swing * swing * swing
	local raise = windup * (1 - swing)

	if not heavy then
		return {
			RightShoulder = j((-1.5 * raise + 1.35 * strike) * SWING_SIGN, 0, 0.3 + 0.35 * raise),
			RightElbow = j((1.5 * raise + 0.15) * SWING_SIGN, 0, 0),
			LeftShoulder = j((0.3 * raise - 0.45 * strike) * SWING_SIGN, 0, -0.3),
			LeftElbow = j((0.7 + 0.3 * raise) * SWING_SIGN, 0, 0),
			-- Badan ikut berputar sedikit. Ayunan yang cuma melibatkan lengan
			-- terlihat seperti mengibaskan tangan.
			Waist = j(-0.12 * strike, (0.3 * raise - 0.35 * strike) * SWING_SIGN, 0),
		}
	end

	-- Yang berat memutar SELURUH badan lewat `Root`, bukan cuma pinggang.
	-- Ayunan 180 derajat yang pinggangnya saja yang berputar membuat kaki
	-- tetap menghadap depan sementara dada menghadap samping, dan itu terbaca
	-- sebagai badan yang terpelintir, bukan sebagai ayunan bertenaga.
	-- Putaran badan DIKEMBALIKAN di seperlima terakhir. Tanpa ini ayunan
	-- berat berakhir dengan seluruh badan masih terputar 36 derajat, dan
	-- karena lapisan serangan berhenti seketika di t=1, yang menarik badan
	-- kembali lurus cuma peredam di CharacterAnimatorController -- terlihat
	-- sebagai pemain yang berputar sendiri sesudah ayunannya selesai.
	--
	-- Ini cacat lama, bukan bagian keluarga Pistol dan Granat. Ketahuan waktu
	-- test "gerakan yang memutar badan mengembalikannya" diperluas dari lima
	-- gerakan yang diketik tangan ke seluruh Poses.MOVES.
	local recover = 1 - seg(t, 0.8, 1)

	return {
		Root = j(0, (0.5 * raise - 0.62 * strike * recover) * SWING_SIGN, 0, -0.32 * raise),
		RightShoulder = j((-2 * raise + 1.75 * strike) * SWING_SIGN, 0, 0.25 + 0.5 * raise),
		RightElbow = j((1.75 * raise + 0.1) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-1.1 * raise - 0.3 * strike) * SWING_SIGN, 0, -0.25 - 0.3 * raise),
		LeftElbow = j((1.2 + 0.4 * raise) * SWING_SIGN, 0, 0),
		Waist = j(
			-0.1 + 0.12 * raise - 0.3 * strike,
			(0.42 * raise - 0.5 * strike) * SWING_SIGN,
			0
		),
		Neck = j(0.12 * strike, (-0.3 * raise + 0.35 * strike) * SWING_SIGN, 0),
	}
end

-- Lompat-hantam. Tiga fase yang panjangnya sengaja tidak sama: menekuk lutut
-- cepat, melayang lama, menghantam seketika. Dibagi rata, lompatannya terbaca
-- sebagai melayang santai dan hantamannya kehilangan seluruh bobotnya.
local function leapPose(t: number): Pose
	local gather = seg(t, 0, 0.2)
	local air = seg(t, 0.2, 0.68)
	local slam = seg(t, 0.68, 0.82)
	local settle = seg(t, 0.82, 1)

	local load = gather * (1 - air)
	local lift = hump(air)
	local hit = slam * slam
	local rise = easeOut(settle)

	-- Palu diangkat tinggi di atas kepala selama melayang, lalu dibanting.
	local overhead = math.max(load * 0.6, lift)

	return {
		Root = j(
			-0.5 * load + 0.3 * lift + 0.45 * hit - 0.45 * rise,
			0,
			0,
			-0.75 * load + 2.4 * lift - 0.9 * hit + 0.9 * rise
		),
		RightShoulder = j((-2.6 * overhead + 2.3 * hit - 2.3 * rise) * SWING_SIGN, 0, 0.3),
		RightElbow = j((1.4 * overhead + 0.1) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-2.3 * overhead + 2 * hit - 2 * rise) * SWING_SIGN, 0, -0.3),
		LeftElbow = j((1.2 * overhead + 0.1) * SWING_SIGN, 0, 0),
		Waist = j(0.25 * load - 0.2 * lift + 0.5 * hit - 0.5 * rise, 0, 0),
		Neck = j(-0.2 * overhead + 0.3 * hit - 0.3 * rise, 0, 0),
		-- Lutut tertekuk saat menolak DAN saat mendarat, lurus saat melayang.
		LeftHip = j((-0.9 * load - 0.5 * lift + 1 * hit - 1 * rise) * SWING_SIGN, 0, 0),
		LeftKnee = j((1.5 * load + 0.9 * lift + 1.4 * hit - 1.4 * rise) * SWING_SIGN, 0, 0),
		RightHip = j((-0.9 * load - 0.3 * lift + 1 * hit - 1 * rise) * SWING_SIGN, 0, 0),
		RightKnee = j((1.5 * load + 0.6 * lift + 1.4 * hit - 1.4 * rise) * SWING_SIGN, 0, 0),
	}
end

-- Putaran penuh. Yang berputar `Root`, jadi kaki ikut; lengan terentang ke
-- samping supaya senjatanya menyapu lingkaran yang terlihat, bukan tersembunyi
-- di depan dada.
local function spinPose(t: number): Pose
	local wind = seg(t, 0, 0.2)
	local turn = seg(t, 0.2, 0.86)
	local stop = seg(t, 0.86, 1)

	-- Satu putaran penuh, melambat di ujung. Dimulai dari sedikit ke belakang
	-- supaya putarannya punya ancang-ancang.
	local angle = -0.45 * wind * (1 - turn) + TAU * easeOut(turn)
	-- Lengan terentang selama putaran dan ditarik kembali saat berhenti.
	-- Ditulis sebagai hasil kali, bukan `math.max`: dengan max, `wind` yang
	-- sudah mencapai 1 menahan lengan tetap terentang sampai akhir klip.
	local out = wind * (1 - stop)

	return {
		Root = j(0, angle * SWING_SIGN, 0, -0.2 * out),
		RightShoulder = j(-0.25 * out * SWING_SIGN, 0, 1.35 * out),
		RightElbow = j(0.15 * SWING_SIGN, 0, 0),
		LeftShoulder = j(-0.25 * out * SWING_SIGN, 0, -1.2 * out),
		LeftElbow = j(0.2 * SWING_SIGN, 0, 0),
		-- Badan miring sedikit keluar dari sumbu putar, seperti orang yang
		-- benar-benar diseret gaya sentrifugal.
		Waist = j(-0.12 * out, 0, 0.18 * out * SWING_SIGN),
		Neck = j(0.1 * out, 0, 0),
	}
end

-- Dorongan perisai. Tenaganya dari kaki, bukan dari tangan: pemain jongkok,
-- menarik perisai dekat ke badan, lalu seluruh badannya yang maju. Benturannya
-- berhenti MENDADAK dan badannya terpental balik sedikit -- itu pentalan yang
-- membuat dorongan terasa membentur sesuatu, bukan menembus udara.
local function pushPose(t: number): Pose
	local load = seg(t, 0, 0.28)
	local lunge = seg(t, 0.28, 0.44)
	local rebound = seg(t, 0.44, 0.58)
	local settle = seg(t, 0.58, 1)

	local coil = load * (1 - lunge)
	local drive = lunge * lunge * (1 - rebound)
	local kick = hump(rebound) * (1 - settle)
	-- Pemulihan dibuat naik-lalu-turun, bukan naik saja: `easeOut(settle)`
	-- bernilai 1 di akhir gerakan, dan itu meninggalkan badan condong
	-- permanen sampai sistem peredam menariknya balik.
	local back = hump(settle)

	return {
		Root = j(0.22 * coil + 0.3 * drive - 0.18 * kick - 0.34 * back, 0, 0, -0.45 * coil),
		-- Kedua lengan menekuk rapat ke badan saat menarik, lalu menjulur
		-- bersama. Perisai yang didorong satu tangan terbaca sebagai pukulan.
		RightShoulder = j((-0.5 - 0.7 * coil + 0.55 * drive) * SWING_SIGN, 0, 0.45 - 0.2 * coil),
		RightElbow = j((1.5 + 0.5 * coil - 1.1 * drive) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-0.5 - 0.7 * coil + 0.55 * drive) * SWING_SIGN, 0, -0.45 + 0.2 * coil),
		LeftElbow = j((1.5 + 0.5 * coil - 1.1 * drive) * SWING_SIGN, 0, 0),
		Waist = j(0.3 * coil + 0.25 * drive - 0.3 * kick - 0.25 * back, 0, 0),
		Neck = j(-0.15 * coil + 0.1 * drive, 0, 0),
		LeftHip = j((-0.7 * coil + 0.3 * drive) * SWING_SIGN, 0, 0),
		LeftKnee = j((1.1 * coil + 0.2 * drive) * SWING_SIGN, 0, 0),
		RightHip = j((-0.5 * coil - 0.4 * drive) * SWING_SIGN, 0, 0),
		RightKnee = j((0.9 * coil + 0.7 * drive) * SWING_SIGN, 0, 0),
	}
end

-- Lemparan. Tangan BUKAN yang melempar: pinggul berputar lebih dulu, dada
-- menyusul, tangan jadi ujung pecut yang lepas paling akhir. Urutan itu yang
-- membedakan lemparan dari sekadar mengibaskan lengan ke depan.
--
-- Sesudah lepas, tangannya tetap meneruskan ayunan ke seberang badan. Gerakan
-- yang berhenti tepat di titik lepas terbaca seperti rem, bukan seperti
-- lemparan.
-- Hentakan senapan besar. Bentuknya sama dengan `shoot` -- naik cepat, turun
-- pelan -- tapi semua angkanya dikalikan, dan satu hal ditambahkan yang tidak
-- dipunyai hentakan kecil: BADAN ikut mundur. Itu yang membedakan senjata yang
-- menendang dari senjata yang berdecit.
local function shootHeavyPose(t: number): Pose
	-- Puncaknya lebih awal daripada `shoot` (0.18 lawan 0.25) dan turunnya
	-- lebih lama. Senjata berat menendang lebih cepat daripada yang ringan,
	-- yang lama justru pulihnya.
	local kick = if t < 0.18 then t / 0.18 else 1 - (t - 0.18) / 0.82
	local settle = seg(t, 0.35, 1)

	return {
		-- Laras terangkat 0.62 radian, dua kali lipat `shoot`. Di senjata
		-- sepanjang 3 stud itu memindahkan moncongnya hampir satu stud ke atas.
		RightShoulder = j((-1.2 - 0.62 * kick) * SWING_SIGN, 0, 0.2),
		RightElbow = j((0.5 + 0.5 * kick) * SWING_SIGN, 0, 0),
		-- Tangan kiri menahan pergelangan kanan, jadi dia ikut naik hampir
		-- sebanyak yang kanan. Tangan kiri yang diam saat yang kanan tersentak
		-- terbaca sebagai dua lengan yang tidak saling kenal.
		LeftShoulder = j((-1.1 - 0.5 * kick) * SWING_SIGN, 0, -0.38),
		LeftElbow = j((0.8 + 0.4 * kick) * SWING_SIGN, 0, 0),
		Waist = j(-0.06 - 0.3 * kick + 0.04 * settle, 0, 0),
		Neck = j(0.08 + 0.22 * kick, 0, 0),
		Root = j(0, 0, 0, -0.12 * kick),
	}
end

-- Hentakan senapan serbu. Cuma 0.10 detik, jadi seluruh gerakannya harus
-- selesai dalam enam frame pada 60 fps. Yang tersisa pada durasi sependek itu
-- cuma satu hal: getaran laras. Badan sengaja TIDAK ikut -- pada 0.11 detik
-- per tembakan, badan yang ikut bergerak tiap kali akan terlihat kejang.
local function shootFastPose(t: number): Pose
	local kick = if t < 0.3 then t / 0.3 else 1 - (t - 0.3) / 0.7

	return {
		RightShoulder = j((-1.28 - 0.14 * kick) * SWING_SIGN, 0, 0.16),
		RightElbow = j((0.58 + 0.1 * kick) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-1.18 - 0.1 * kick) * SWING_SIGN, 0, -0.44),
		LeftElbow = j((0.88 + 0.08 * kick) * SWING_SIGN, 0, 0),
		Waist = j(-0.08 - 0.03 * kick, 0, 0),
		Neck = j(0.1, 0, 0),
	}
end

-- Pelontar yang ditembakkan dari bahu, dan ini gerakan yang sebelumnya TIDAK
-- ADA: `lob` dan `deploy` dua-duanya memutar lemparan tangan. Fork Bomb,
-- Kernel Panic, Botnet Scatter, dan Sandbox Charge semuanya pelontar bertabung,
-- dan pemain yang melihat rekannya melempar granat overhand sambil memegang
-- tabung sepanjang tiga stud melihat dua benda yang tidak nyambung.
--
-- Bedanya dengan lemparan ada pada arahnya: lemparan berputar di bidang
-- samping, peluncuran bergerak di garis maju-mundur. Tidak ada tarikan ke
-- belakang sama sekali -- yang dilontarkan sudah ada di dalam tabung.
-- Tembakan besar: tahan dulu, baru lepas. Bentuknya kebalikan dari ketiga
-- hentakan lain -- di sana tendangan datang di awal dan sisanya pemulihan, di
-- sini dua pertiga klip habis SEBELUM apa pun terjadi.
--
-- Itu yang membuatnya terbaca sebagai tembakan yang mahal, dan itu juga alasan
-- gerakan ini tidak dipakai di slot pertama: menahan setengah detik sebelum
-- tiap tembakan akan terasa seperti game yang lag.
local function shootChargedPose(t: number): Pose
	-- Mengunci badan: bahu turun sedikit, siku merapat, kepala menunduk ke
	-- garis bidik.
	local brace = seg(t, 0, 0.45) * (1 - seg(t, 0.78, 1))
	local hold = seg(t, 0.45, 0.6)
	local fire = if t < 0.66 then seg(t, 0.6, 0.66) else 1 - seg(t, 0.66, 1)
	-- Getaran halus selama menahan. Tanpa ini setengah detik pertama terlihat
	-- seperti animasi yang macet, bukan seperti orang yang sedang menahan.
	local tremor = math.sin(t * 46) * 0.012 * hold * (1 - fire)

	return {
		RightShoulder = j((-1.3 - 0.08 * brace - 0.8 * fire + tremor) * SWING_SIGN, 0, 0.14),
		RightElbow = j((0.52 + 0.14 * brace + 0.55 * fire) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-1.2 - 0.1 * brace - 0.6 * fire) * SWING_SIGN, 0, -0.34),
		LeftElbow = j((0.82 + 0.16 * brace + 0.45 * fire) * SWING_SIGN, 0, 0),
		-- Condong ke DEPAN saat menahan, terlempar ke BELAKANG saat lepas.
		-- Pembalikan arah itu yang membawa seluruh tenaganya.
		Waist = j(0.16 * brace - 0.46 * fire, 0, 0),
		Neck = j(-0.14 * brace + 0.3 * fire, 0, 0),
		Root = j(0, 0, 0, -0.1 * brace - 0.16 * fire),
	}
end

-- Menyapu kerucut di depan sambil menembak. Dulu Broadcast memutar
-- `arc_heavy` -- ayunan palu 180 derajat dengan seluruh badan berputar --
-- padahal kemampuannya "sekali tembak ke semua musuh di depanmu". Pemain
-- memegang senapan lalu mengayunkannya seperti pemukul kasti sementara
-- moncongnya mengeluarkan kilatan.
--
-- Yang membedakannya dari ayunan: badan TIDAK berputar, yang berputar
-- lengannya, dan senjatanya tetap mendatar setinggi dada sepanjang sapuan.
local function shootSweepPose(t: number): Pose
	-- Dari kiri ke kanan, dengan tahanan singkat di tengah supaya sapuannya
	-- terbaca sebagai membidik berurutan, bukan sebagai mengibas.
	local raise = seg(t, 0, 0.18)
	local sweep = easeOut(seg(t, 0.18, 0.78))
	local drop = seg(t, 0.82, 1)
	local hold = raise * (1 - drop)
	-- -1 di kiri, +1 di kanan.
	local pan = (sweep * 2 - 1) * hold
	local recoil = math.sin(t * 58) * 0.03 * seg(t, 0.18, 0.78) * (1 - drop)

	return {
		RightShoulder = j(
			(-1.25 - 0.05 * hold + recoil) * SWING_SIGN,
			-0.55 * pan,
			0.2 - 0.25 * pan
		),
		RightElbow = j((0.55 + 0.2 * hold) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-1.15 - 0.05 * hold) * SWING_SIGN, -0.4 * pan, -0.36 - 0.2 * pan),
		LeftElbow = j((0.85 + 0.15 * hold) * SWING_SIGN, 0, 0),
		-- Pinggang ikut sedikit saja, dan kepala mengikuti arah bidik: itu
		-- yang membuat sapuannya terlihat disengaja.
		Waist = j(-0.08 * hold, -0.22 * pan, 0),
		Neck = j(0.1 * hold, -0.3 * pan, 0),
	}
end

-- Berputar penuh sambil menembak ke segala arah. Dulu Rainbow Table memutar
-- `spin`, ayunan memutar jarak dekat. Putarannya sendiri tidak salah --
-- kemampuannya memang mengenai SETIAP musuh di sekeliling -- yang salah
-- lengannya: di `spin` senjatanya diayunkan seperti pentungan, di sini dia
-- harus terentang mendatar dan tetap membidik ke luar sepanjang putaran.
local function shootAroundPose(t: number): Pose
	local ready = seg(t, 0, 0.2)
	local turn = easeOut(seg(t, 0.2, 0.85))
	local settle = seg(t, 0.85, 1)
	local hold = ready * (1 - settle)
	-- Satu putaran penuh: 2*pi, jadi dia berakhir menghadap arah semula.
	local spin = turn * math.pi * 2
	local recoil = math.sin(t * 72) * 0.035 * turn * (1 - settle)

	return {
		Root = j(0, spin * SWING_SIGN, 0, -0.12 * hold),
		-- Lengan terentang ke samping-depan, nyaris lurus, dan diam di sana.
		-- Yang bergerak cuma badannya.
		RightShoulder = j((-1.35 - 0.1 * hold + recoil) * SWING_SIGN, 0, 0.5 + 0.35 * hold),
		RightElbow = j((0.3 + 0.1 * hold) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-0.6 * hold) * SWING_SIGN, 0, -0.5 - 0.3 * hold),
		LeftElbow = j((0.7 + 0.3 * hold) * SWING_SIGN, 0, 0),
		Waist = j(-0.06 * hold, 0, 0),
		Neck = j(0.08 * hold, 0, 0),
	}
end

local function launchBase(t: number, power: number): Pose
	-- Moncong diangkat lebih dulu (lontaran memang melengkung), baru
	-- tendangannya datang.
	-- `aim` naik lalu LURUH lagi di sepertiga terakhir. Tanpa peluruhan itu
	-- dia bertahan di 1 sampai t=1, dan badan pemain berakhir 0.1 stud lebih
	-- rendah daripada saat dia mulai -- selisih yang dibayar dengan sentakan
	-- satu frame begitu klipnya habis.
	local aim = seg(t, 0, 0.3) * (1 - seg(t, 0.7, 1))
	local fire = if t < 0.38 then seg(t, 0.3, 0.38) else 1 - seg(t, 0.38, 1)
	local hold = seg(t, 0.3, 0.55) * (1 - seg(t, 0.72, 1))

	return {
		-- Negatif = lengan naik. Membidik ke atas 0.35 radian, lalu tendangan
		-- menambah lagi sebanyak `power`.
		RightShoulder = j((-1.05 - 0.35 * aim - 0.45 * power * fire) * SWING_SIGN, 0, 0.22),
		RightElbow = j((0.62 + 0.2 * aim + 0.3 * power * fire) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-1.0 - 0.3 * aim - 0.3 * power * fire) * SWING_SIGN, 0, -0.4),
		LeftElbow = j((0.9 + 0.25 * aim) * SWING_SIGN, 0, 0),
		-- Badan mundur, bukan maju. Inilah satu-satunya gerakan serangan di
		-- game ini yang mendorong pemainnya ke BELAKANG.
		Waist = j(-0.1 * aim - 0.34 * power * fire + 0.06 * hold, 0, 0),
		Neck = j(0.12 * aim + 0.2 * power * fire, 0, 0),
		Root = j(0, 0, 0, -0.1 * aim - 0.18 * power * fire),
	}
end

local function launchPose(t: number): Pose
	return launchBase(t, 0.7)
end

local function launchHeavyPose(t: number): Pose
	return launchBase(t, 1.25)
end

-- Memasang sesuatu di tanah. Ini juga gerakan yang sebelumnya tidak ada:
-- Pasang Honeypot, Command and Control, dan Sandbox semuanya memutar lemparan,
-- padahal ketiganya MENARUH benda yang tinggal di tempat.
--
-- Perbedaan yang membawa seluruh maknanya cuma satu, dan dia bukan di tangan:
-- pemainnya JONGKOK. Tangan yang turun sambil badan tetap tegak terbaca
-- sebagai menjatuhkan sesuatu; badan yang ikut turun terbaca sebagai menaruh.
local function deployPose(t: number): Pose
	local down = seg(t, 0, 0.35)
	local place = seg(t, 0.35, 0.55)
	local up = seg(t, 0.62, 1)
	local low = (down - up)

	return {
		-- Lengan turun ke depan-bawah, hampir lurus di titik menaruh.
		RightShoulder = j((-0.95 + 0.75 * low + 0.2 * place) * SWING_SIGN, 0, 0.16 - 0.1 * low),
		RightElbow = j((0.7 - 0.45 * low) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-0.9 + 0.5 * low) * SWING_SIGN, 0, -0.36),
		LeftElbow = j((0.85 - 0.2 * low) * SWING_SIGN, 0, 0),
		-- Membungkuk ke depan, lalu tegak lagi.
		Waist = j(0.5 * low, 0, 0),
		Neck = j(-0.3 * low, 0, 0),
		-- Turun 0.75 stud: jongkok, bukan membungkuk saja.
		Root = j(0, 0, 0, -0.75 * low),
	}
end

local function throwPose(t: number): Pose
	local wind = seg(t, 0, 0.3)
	local whip = seg(t, 0.3, 0.42)
	local follow = seg(t, 0.42, 0.72)
	local settle = seg(t, 0.72, 1)

	local coil = wind * (1 - whip)
	-- `snap` memudar begitu `follow` jalan. Tanpa itu dia bertahan di 1
	-- sampai akhir klip, dan lengannya membeku di titik lepas.
	local snap = whip * whip * (1 - follow)
	local past = follow * (1 - settle)

	-- Pinggul mendahului dada: puncak `coil` pinggul terjadi lebih awal, dan
	-- itu ditulis sebagai bobot yang berbeda, bukan sebagai fase terpisah.
	local hipTurn = (0.45 * coil - 0.5 * snap - 0.35 * past) * SWING_SIGN
	local chestTurn = (0.62 * coil - 0.7 * snap - 0.55 * past) * SWING_SIGN

	return {
		Root = j(0, hipTurn, 0, -0.25 * coil),
		-- Lengan ditarik jauh ke belakang-atas, lalu melesat ke depan dan
		-- menyeberang ke sisi kiri badan.
		RightShoulder = j(
			(-2.5 * coil + 1.9 * snap + 1.2 * past) * SWING_SIGN,
			0,
			0.3 + 0.45 * coil - 0.55 * past
		),
		RightElbow = j((1.9 * coil + 0.15 - 0.8 * snap) * SWING_SIGN, 0, 0),
		LeftShoulder = j(
			(-0.9 * coil - 0.2 * snap + 0.4 * past) * SWING_SIGN,
			0,
			-0.3 - 0.3 * coil
		),
		LeftElbow = j((0.8 + 0.5 * coil) * SWING_SIGN, 0, 0),
		Waist = j(-0.1 * coil + 0.3 * snap + 0.2 * past, chestTurn, 0),
		Neck = j(-0.12 * coil + 0.15 * snap, -0.25 * chestTurn, 0),
	}
end

-- Tombol F. Bukan serangan, jadi gerakannya tidak boleh terbaca seperti
-- serangan: tidak ada tarikan ke belakang dan tidak ada hentakan. Senjata
-- diangkat ke atas dan DITAHAN di sana, karena yang dikabarkan ke rekan setim
-- adalah "sesuatu sedang berlaku untuk kita semua", bukan "aku memukul".
local function supportPose(t: number): Pose
	local raise = seg(t, 0, 0.3)
	local hold = seg(t, 0.3, 0.72)
	local lower = seg(t, 0.72, 1)

	local up = math.max(raise * (1 - lower), 0)
	-- Getaran halus selama ditahan, supaya pose tahan tidak terlihat seperti
	-- animasi yang macet.
	local pulse = math.sin(hold * math.pi * 3) * 0.06 * (1 - lower)

	return {
		Root = j(0, 0, 0, 0.12 * up),
		RightShoulder = j((-2.75 * up + pulse) * SWING_SIGN, 0, 0.22),
		RightElbow = j((0.35 * up + 0.12) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-0.8 * up) * SWING_SIGN, 0, -0.35 - 0.2 * up),
		LeftElbow = j((0.6 + 0.4 * up) * SWING_SIGN, 0, 0),
		Waist = j(0.12 * up, 0, 0),
		-- Kepala menengadah mengikuti senjata yang diangkat.
		Neck = j(-0.3 * up + pulse, 0, 0),
	}
end

local function shootPose(t: number): Pose
	-- Hentakan naik cepat lalu turun pelan: itu bentuk recoil. Dibalik,
	-- naik pelan turun cepat, gerakannya terbaca sebagai mengangkat senjata,
	-- bukan sebagai senjata yang menendang.
	local kick = if t < 0.25 then t / 0.25 else 1 - (t - 0.25) / 0.75

	return {
		-- Kedua lengan terangkat ke depan membidik, dan tetap begitu sepanjang
		-- gerakan; yang berubah cuma hentakannya.
		RightShoulder = j((-1.25 - 0.3 * kick) * SWING_SIGN, 0, 0.18),
		RightElbow = j((0.55 + 0.25 * kick) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-1.15 - 0.2 * kick) * SWING_SIGN, 0, -0.42),
		LeftElbow = j((0.85 + 0.2 * kick) * SWING_SIGN, 0, 0),
		Waist = j(-0.08 - 0.12 * kick, 0, 0),
		Neck = j(0.1 + 0.08 * kick, 0, 0),
	}
end

local MOVE_POSES: { [string]: (number) -> Pose } = {
	arc_light = function(t)
		return arcPose(t, false)
	end,
	arc_heavy = function(t)
		return arcPose(t, true)
	end,
	leap = leapPose,
	spin = spinPose,
	push = pushPose,
	throw = throwPose,
	support = supportPose,
	shoot = shootPose,
	shoot_heavy = shootHeavyPose,
	shoot_fast = shootFastPose,
	shoot_charged = shootChargedPose,
	shoot_sweep = shootSweepPose,
	shoot_around = shootAroundPose,
	launch = launchPose,
	launch_heavy = launchHeavyPose,
	deploy = deployPose,
}

-- `t` dijepit di sini, sama seperti `amp` di `solve`: pemanggil yang salah
-- hitung tidak boleh bisa menghasilkan sudut di luar rancangan.
--
-- Nama lama "melee" dan "ranged" masih diterima. Bukan demi kerapian sejarah:
-- atribut di karakter ditulis server, dan karakter yang sudah hidup saat
-- server baru naik masih membawa nilai lama sampai dia menyerang lagi.
function Poses.attack(move: string, t: number): Pose
	local clamped = math.clamp(t, 0, 1)
	local fn = MOVE_POSES[move]
	if fn ~= nil then
		return fn(clamped)
	end
	if move == "ranged" then
		return shootPose(clamped)
	end
	return arcPose(clamped, false)
end

function Poses.attackDuration(move: string): number
	local seconds = Poses.ATTACK_DURATION[move]
	if seconds ~= nil then
		return seconds
	end
	if move == "ranged" then
		return Poses.ATTACK_DURATION.shoot
	end
	return Poses.ATTACK_DURATION.arc_light
end

-- --------------------------------------------------------------------------
-- Mendarat: lapisan di atas pose, seperti serangan
-- --------------------------------------------------------------------------
--
-- Tanpa ini, lompatan berakhir dengan karakter yang tiba-tiba berdiri tegak di
-- frame berikutnya setelah menyentuh lantai. Mata menangkapnya sebagai gerakan
-- yang terpotong, bukan sebagai pendaratan, dan inilah satu dari dua hal
-- (bersama kaki yang menggeser) yang paling membedakan lompatan yang terasa
-- berbobot dari yang terasa seperti karakter ditarik tali.
--
-- `t` berjalan 0..1. `strength` 0..1 ikut kecepatan jatuh: turun dari platform
-- setinggi 6 stud harus terlihat lebih berat daripada melompat di tempat.
Poses.LAND_DURATION = 0.3

local function easeOutBack(t: number): number
	-- Naik cepat, melewati sasaran sedikit, lalu kembali. Itu yang membuat
	-- badan terlihat memantul balik setelah menekuk, bukan sekadar lurus lagi.
	local inverted = 1 - t
	return 1 - (inverted * inverted * (1 + 1.6 * inverted) - 0.6 * inverted)
end

function Poses.land(t: number, strength: number): Pose
	local clampedT = math.clamp(t, 0, 1)
	local power = math.clamp(strength, 0, 1)

	-- Tekukan paling dalam di awal, lalu pulih.
	local depth = (1 - easeOutBack(clampedT)) * power

	return {
		Root = j(0, 0, 0, -1.1 * depth),
		Waist = j(-0.4 * depth, 0, 0),
		Neck = j(0.3 * depth, 0, 0),
		LeftHip = j(0.75 * depth * SWING_SIGN, 0, 0),
		RightHip = j(0.75 * depth * SWING_SIGN, 0, 0),
		LeftKnee = j(-1.5 * depth * SWING_SIGN, 0, 0),
		RightKnee = j(-1.5 * depth * SWING_SIGN, 0, 0),
		LeftAnkle = j(0.75 * depth * SWING_SIGN, 0, 0),
		RightAnkle = j(0.75 * depth * SWING_SIGN, 0, 0),
	}
end

-- --------------------------------------------------------------------------
-- Condong mengikuti arah gerak
-- --------------------------------------------------------------------------
--
-- Bukan pose, melainkan dua angka yang DITAMBAHKAN ke pose yang sedang
-- berjalan. Pemain yang berlari ke samping sambil menghadap depan, yang
-- terjadi sepanjang waktu di game ini, karena arah hadap ditentukan bidikan
-- dan arah lari ditentukan tombol, akan terlihat meluncur menyamping tanpa
-- condong sama sekali. Condongnya yang memberi tahu mata bahwa dia sedang
-- berpindah, bukan digeser.
--
-- `forward` dan `lateral` adalah kecepatan ternormalisasi -1..1 pada sumbu
-- badan: +forward maju, +lateral ke kanan.
function Poses.lean(forward: number, lateral: number): (number, number)
	local f = math.clamp(forward, -1, 1)
	local l = math.clamp(lateral, -1, 1)
	-- Condong ke samping jauh lebih kecil daripada ke depan: badan yang miring
	-- berlebihan saat bergerak menyamping terlihat seperti kehilangan
	-- keseimbangan.
	return -f * 0.1, -l * 0.13
end

-- --------------------------------------------------------------------------
-- Pintu masuk
-- --------------------------------------------------------------------------
--
-- `phase` berputar 0..1 dan BOLEH melewati 1; sinus mengurusnya sendiri, jadi
-- pemanggil tidak perlu membungkusnya. `amp` dijepit di sini, bukan di
-- pemanggil, supaya kecepatan yang aneh (karakter terlempar ledakan) tidak
-- pernah bisa menghasilkan sudut sendi di luar rancangan.
function Poses.solve(state: string, phase: number, amp: number, swing: number?): Pose
	local clamped = math.clamp(amp, 0, 1)
	-- Sudut ayun bawaan dipakai kalau pemanggil tidak menghitungnya sendiri
	-- lewat `Poses.gait`. Dipertahankan supaya pose bisa dilihat pada satu
	-- amplitudo tanpa perlu memilih kecepatan, dipakai test dan alat bantu.
	local hipSwing = swing or (HIP_SWING * clamped)

	if state == "run" then
		return run(phase, clamped, hipSwing)
	elseif state == "crouch" then
		return crouch(phase, clamped)
	elseif state == "dash" then
		return dash()
	elseif state == "jump" then
		return jump()
	elseif state == "fall" then
		return fall()
	end
	return idle(phase)
end

-- Dipakai test. Dua hal yang dijaga, dan dua-duanya pernah jadi bug nyata saat
-- pose ditambah dengan menyalin blok yang sudah ada:
--   1. tiap state mengisi SEMUA sendi di `Poses.JOINTS`. Sendi yang terlewat
--      tidak error, dia cuma tertinggal di pose state sebelumnya dan
--      karakternya terlihat patah saat berpindah tindakan.
--   2. tiap entri berisi tepat enam angka.
function Poses.validate(): (boolean, string?)
	for _, state in Poses.STATES do
		local pose = Poses.solve(state, 0.25, 1)
		for _, joint in Poses.JOINTS do
			local entry = pose[joint]
			if entry == nil then
				return false, string.format("state %s tidak mengisi sendi %s", state, joint)
			end
			if #entry ~= 6 then
				return false,
					string.format(
						"state %s sendi %s berisi %d angka, harus 6",
						state,
						joint,
						#entry
					)
			end
			for index, value in entry do
				if value ~= value then
					return false,
						string.format(
							"state %s sendi %s angka ke-%d bukan bilangan",
							state,
							joint,
							index
						)
				end
			end
		end
	end
	return true, nil
end

return Poses
