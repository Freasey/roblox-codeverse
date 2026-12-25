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
	"RightWrist",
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
	"strike",
	"chop",
	"thrust",
	"bash",
	"hold_shoot",
	"hold_launch",
	"hold_spin",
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
	strike = 0.42,
	chop = 0.5,
	-- Debug Rod memukul tiap 0.3 detik, jadi tusukannya harus lebih pendek.
	thrust = 0.28,
	bash = 0.4,
	-- Tiga gerakan TAHAN: angkanya lama SATU putaran, bukan lama kemampuannya.
	-- Controller mengulangnya selama atribut `AttackHold`. Dua yang pertama
	-- disamakan dengan `tickSeconds`, jadi satu hentakan per peluru.
	hold_shoot = 0.12,
	hold_launch = 0.2,
	hold_spin = 0.5,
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

local MELEE_LIGHT: { [string]: string } = {
	weapon_starter = "strike",
	weapon_hammer = "chop",
	weapon_rod = "thrust",
	weapon_shield = "bash",
}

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

function Poses.moveFor(kind: string, slot: string, weaponId: string?, held: boolean?): string
	-- Kemampuan yang berdetak selama beberapa detik punya gerakan berulang.
	if held then
		if kind == "shot" then
			return "hold_shoot"
		elseif kind == "lob" then
			return "hold_launch"
		elseif kind == "spin" then
			return "hold_spin"
		end
	end
	-- Empat bentuk wrench bentuknya tidak mirip, jadi serangan ringannya juga
	-- tidak: pukul, hantam, tusuk, bentur.
	if kind == "arc" and slot == "light" and weaponId ~= nil and MELEE_LIGHT[weaponId] then
		return MELEE_LIGHT[weaponId]
	end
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

	-- Setengah lingkaran MENDATAR, dari kiri ke kanan: lengan dan wrench
	-- ditahan setinggi dada, yang berputar pinggang dan `Root`, jadi kakinya
	-- ikut. Versi lama menaik-turunkan bahu dan berakhir dengan wrench
	-- mendongak, terbaca sebagai cungkilan, bukan sapuan.
	local ready = seg(t, 0, 0.3) * (1 - seg(t, 0.82, 1))
	-- +1 = terputar ke kiri, -1 = ke kanan. Sapuannya punya jam sendiri:
	-- `strike` di atas baru mencapai 1 di t = 1, sesudah lengannya turun.
	local sweep = seg(t, 0.42, 0.68)
	local turn = (seg(t, 0, 0.38) - 2 * sweep * sweep) * (1 - seg(t, 0.82, 1))
	local shoulder = 1.3 * ready
	local elbow = 0.25 * ready

	return {
		Root = j(0, 0.5 * turn * SWING_SIGN, 0, -0.3 * ready),
		RightShoulder = j(shoulder * SWING_SIGN, 0, 0.35 * ready),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j(-(shoulder + elbow) * SWING_SIGN, 0, 0),
		LeftShoulder = j(0.7 * ready * SWING_SIGN, 0, -0.5 * ready),
		LeftElbow = j((0.6 + 0.3 * ready) * SWING_SIGN, 0, 0),
		Waist = j(-0.1 * ready, 0.75 * turn * SWING_SIGN, 0),
		Neck = j(0, -0.45 * turn * SWING_SIGN, 0),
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

	-- Palu naik lewat DEPAN ke atas kepala, ditahan selama melayang, lalu
	-- dibanting ke depan-bawah. `head` = arah kepala palu: 0 ke depan, pi/2
	-- ke atas.
	local raised = seg(t, 0.05, 0.4)
	local shoulder = 2.8 * raised - 2.0 * hit - 0.8 * rise
	local elbow = 0.6 * raised - 0.5 * hit - 0.1 * rise
	local head = 2.0 * raised - 2.5 * hit + 0.5 * rise

	return {
		Root = j(
			-0.3 * load + 0.2 * lift - 0.3 * hit + 0.3 * rise,
			0,
			0,
			-0.75 * load + 2.4 * lift - 0.9 * hit + 0.9 * rise
		),
		RightShoulder = j(shoulder * SWING_SIGN, 0, 0.2),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j(head - (shoulder + elbow) * SWING_SIGN, 0, 0),
		LeftShoulder = j(shoulder * SWING_SIGN, 0, -0.3),
		LeftElbow = j(elbow * SWING_SIGN, 0, 0),
		Waist = j(0.15 * lift - 0.5 * hit + 0.5 * rise, 0, 0),
		Neck = j(-0.2 * lift + 0.3 * hit - 0.3 * rise, 0, 0),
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

	return {
		Root = j(0.1 * coil - 0.3 * drive + 0.12 * kick, 0, 0, -0.45 * coil),
		-- Kedua lengan menekuk rapat ke badan saat menarik, lalu menjulur
		-- bersama. Perisai yang didorong satu tangan terbaca sebagai pukulan.
		RightShoulder = j((-0.5 - 0.7 * coil + 0.55 * drive) * SWING_SIGN, 0, 0.45 - 0.2 * coil),
		RightElbow = j((1.5 + 0.5 * coil - 1.1 * drive) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-0.5 - 0.7 * coil + 0.55 * drive) * SWING_SIGN, 0, -0.45 + 0.2 * coil),
		LeftElbow = j((1.5 + 0.5 * coil - 1.1 * drive) * SWING_SIGN, 0, 0),
		Waist = j(0.2 * coil - 0.25 * drive + 0.15 * kick, 0, 0),
		Neck = j(-0.15 * coil + 0.1 * drive, 0, 0),
		LeftHip = j((-0.7 * coil + 0.3 * drive) * SWING_SIGN, 0, 0),
		LeftKnee = j((1.1 * coil + 0.2 * drive) * SWING_SIGN, 0, 0),
		RightHip = j((-0.5 * coil - 0.4 * drive) * SWING_SIGN, 0, 0),
		RightKnee = j((0.9 * coil + 0.7 * drive) * SWING_SIGN, 0, 0),
	}
end

-- MEMBIDIK
--
-- Sudut bahu dan siku POSITIF berarti ke DEPAN (lihat kepala berkas). Versi
-- pertama gerakan tembak memakai angka negatif: lengannya ke belakang punggung
-- dan moncongnya menunjuk lantai.
--
-- Senjata dilas ke telapak dengan laras menghadap depan saat lengan
-- TERGANTUNG, jadi lengan yang diangkat ke depan ikut mengangkat larasnya.
-- Pergelangan yang meluruskannya lagi. `lift` adalah sudut laras terhadap
-- horizontal: 0 mendatar, positif mendongak.
local function aim(
	shoulder: number,
	elbow: number,
	waist: number,
	lift: number,
	spreadRight: number,
	spreadLeft: number
): Pose
	return {
		RightShoulder = j(shoulder * SWING_SIGN, 0, spreadRight),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j((lift - waist) - (shoulder + elbow) * SWING_SIGN, 0, 0),
		LeftShoulder = j((shoulder - 0.1) * SWING_SIGN, 0, spreadLeft),
		LeftElbow = j((elbow + 0.15) * SWING_SIGN, 0, 0),
		Waist = j(waist, 0, 0),
		Neck = j(-waist * 0.6, 0, 0),
	}
end

local function recoil(t: number, peak: number): number
	return if t < peak then t / peak else 1 - (t - peak) / (1 - peak)
end

local function shootHeavyPose(t: number): Pose
	local kick = recoil(t, 0.18)
	local pose = aim(1.35 + 0.4 * kick, 0.15 + 0.35 * kick, 0.26 * kick, 0.6 * kick, -0.12, 0.5)
	pose.Root = j(0, 0, 0, -0.1 * kick)
	return pose
end

local function shootFastPose(t: number): Pose
	local kick = recoil(t, 0.3)
	return aim(1.3 + 0.12 * kick, 0.22 + 0.1 * kick, -0.04, 0.16 * kick, -0.12, 0.5)
end

local function shootChargedPose(t: number): Pose
	local brace = seg(t, 0, 0.45) * (1 - seg(t, 0.78, 1))
	local hold = seg(t, 0.45, 0.6)
	local fire = if t < 0.66 then seg(t, 0.6, 0.66) else 1 - seg(t, 0.66, 1)
	local tremor = math.sin(t * 46) * 0.02 * hold * (1 - fire)
	-- Condong ke depan saat menahan (-), terlempar ke belakang saat lepas (+).
	local pose = aim(
		1.4 - 0.1 * brace + 0.55 * fire,
		0.2 + 0.1 * brace + 0.4 * fire,
		-0.22 * brace + 0.4 * fire,
		0.75 * fire + tremor,
		-0.14,
		0.52
	)
	pose.Root = j(0, 0, 0, -0.1 * brace)
	return pose
end

local function shootSweepPose(t: number): Pose
	local raise = seg(t, 0, 0.18)
	local sweep = seg(t, 0.18, 0.78)
	local hold = raise * (1 - seg(t, 0.82, 1))
	-- -1 di kiri, +1 di kanan.
	local pan = (sweep * 2 - 1) * hold
	local shake = math.sin(t * 58) * 0.06 * seg(t, 0.18, 0.3) * hold
	local pose = aim(1.4, 0.2, 0, shake, -0.12, 0.5)
	-- Yang menyapu PINGGANG. Memutar bahu pada sumbu Y cuma memuntir lengan
	-- di porosnya sendiri, arah bidiknya tidak berubah.
	pose.Waist = j(0, -0.9 * pan, 0)
	pose.Neck = j(0, -0.2 * pan, 0)
	return pose
end

local function shootAroundPose(t: number): Pose
	local ready = seg(t, 0, 0.2)
	local turn = easeOut(seg(t, 0.2, 0.85))
	local hold = ready * (1 - seg(t, 0.85, 1))
	local shake = math.sin(t * 72) * 0.07 * turn * hold
	local pose = aim(1.45, 0.12, 0, shake, 0.15 * hold, -0.6 * hold)
	pose.Root = j(0, turn * math.pi * 2 * SWING_SIGN, 0, -0.1 * hold)
	return pose
end

-- Pelontar: mendorong pemainnya ke BELAKANG, tanpa tarikan lemparan.
local function launchBase(t: number, power: number): Pose
	local raise = seg(t, 0, 0.3) * (1 - seg(t, 0.7, 1))
	local fire = if t < 0.38 then seg(t, 0.3, 0.38) else 1 - seg(t, 0.38, 1)
	local pose = aim(
		1.15 + 0.15 * raise + 0.45 * power * fire,
		0.45 + 0.35 * power * fire,
		0.34 * power * fire,
		0.3 * raise + 0.5 * power * fire,
		-0.1,
		0.5
	)
	pose.Root = j(0, 0, 0, -0.1 * raise - 0.18 * power * fire)
	return pose
end

local function launchPose(t: number): Pose
	return launchBase(t, 0.7)
end

local function launchHeavyPose(t: number): Pose
	return launchBase(t, 1.25)
end

-- Memasang perangkat: JONGKOK. Kakinya ikut ditekuk; menurunkan `Root` saja
-- menenggelamkan telapak kaki ke lantai.
local function deployPose(t: number): Pose
	local low = seg(t, 0, 0.35) - seg(t, 0.62, 1)
	local pose = aim(0.3 + 0.65 * low, 0.25, -0.55 * low, -0.3 * low, -0.1, 0.35)
	pose.Root = j(0, 0, 0, -0.75 * low)
	for _, side in { "Left", "Right" } do
		pose[side .. "Hip"] = j(0.82 * low * SWING_SIGN, 0, 0)
		pose[side .. "Knee"] = j(-1.64 * low * SWING_SIGN, 0, 0)
		pose[side .. "Ankle"] = j(0.82 * low * SWING_SIGN, 0, 0)
	end
	return pose
end

-- Pukulan wrench: dari atas ke bawah, BADAN TIDAK IKUT. Hanya lengan kanan,
-- jadi sendi lain sengaja tidak disebut sama sekali.
local function strikePose(t: number): Pose
	local lift = seg(t, 0, 0.4)
	local hit = seg(t, 0.4, 0.62)
	local back = seg(t, 0.72, 1)
	local slam = hit * hit
	local shoulder = 2.7 * lift - 2.0 * slam - 0.7 * back
	local elbow = 1.2 * lift - 1.1 * slam
	-- Arah kepala wrench: 0 ke depan, pi/2 ke atas.
	local head = 1.9 * lift - 2.6 * slam + 0.7 * back
	return {
		RightShoulder = j(shoulder * SWING_SIGN, 0, 0.12),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j(head - (shoulder + elbow) * SWING_SIGN, 0, 0),
	}
end

-- Debug Rod: TUSUKAN. Siku ditarik, lalu lengan lurus ke depan dengan
-- batangnya tetap mendatar sepanjang gerakan.
local function thrustPose(t: number): Pose
	local pull = seg(t, 0, 0.35)
	local stab = seg(t, 0.35, 0.55)
	local back = seg(t, 0.7, 1)
	local shoulder = -0.6 * pull + 2.1 * stab - 1.5 * back
	local elbow = 1.7 * pull - 1.6 * stab - 0.1 * back
	local lean = (0.5 * pull - 1.1 * stab) * (1 - back)
	return {
		RightShoulder = j(shoulder * SWING_SIGN, 0, 0.1),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j(-(shoulder + elbow) * SWING_SIGN, 0, 0),
		Waist = j(-0.25 * stab * (1 - back), -0.5 * lean * SWING_SIGN, 0),
	}
end

-- Hotfix Hammer: dua tangan, naik ke atas kepala lalu jatuh ke depan.
local function chopPose(t: number): Pose
	local lift = seg(t, 0, 0.45)
	local hit = seg(t, 0.45, 0.66)
	local back = seg(t, 0.76, 1)
	local slam = hit * hit
	local shoulder = 2.6 * lift - 1.9 * slam - 0.7 * back
	local elbow = 0.7 * lift - 0.6 * slam - 0.1 * back
	local head = 1.8 * lift - 2.2 * slam + 0.4 * back
	return {
		Root = j(0, 0, 0, -0.35 * slam * (1 - back)),
		RightShoulder = j(shoulder * SWING_SIGN, 0, -0.1),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j(head - (shoulder + elbow) * SWING_SIGN, 0, 0),
		LeftShoulder = j(shoulder * SWING_SIGN, 0, 0.4),
		LeftElbow = j(elbow * SWING_SIGN, 0, 0),
		Waist = j(0.2 * lift * (1 - hit) - 0.45 * slam * (1 - back), 0, 0),
	}
end

-- Firewall Shield: perisai ditarik rapat lalu dibenturkan ke depan bersama
-- badan.
local function bashPose(t: number): Pose
	local pull = seg(t, 0, 0.35)
	local hit = seg(t, 0.35, 0.55)
	local back = seg(t, 0.68, 1)
	local shoulder = 0.3 * pull + 1.1 * hit - 1.4 * back
	local elbow = 1.5 * pull - 1.2 * hit - 0.3 * back
	local drive = hit * (1 - back)
	return {
		Root = j(0, 0, 0, -0.2 * drive),
		RightShoulder = j(shoulder * SWING_SIGN, 0, -0.1),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j(-(shoulder + elbow) * SWING_SIGN, 0, 0),
		LeftShoulder = j(0.6 * pull * (1 - back) * SWING_SIGN, 0, 0.2),
		LeftElbow = j(1.2 * pull * (1 - back) * SWING_SIGN, 0, 0),
		Waist = j(-0.4 * drive, 0.35 * (hit - pull) * (1 - back) * SWING_SIGN, 0),
	}
end

-- Tiga gerakan tahan. `t` = posisi di dalam satu putaran; ujung dan pangkalnya
-- harus sama supaya pengulangannya tidak tersentak.
local function holdShootPose(t: number): Pose
	local kick = recoil(t, 0.3)
	local pose =
		aim(1.3 + 0.14 * kick, 0.22 + 0.14 * kick, -0.08 + 0.05 * kick, 0.2 * kick, -0.12, 0.5)
	return pose
end

local function holdLaunchPose(t: number): Pose
	local kick = recoil(t, 0.25)
	local pose =
		aim(1.2 + 0.35 * kick, 0.45 + 0.25 * kick, 0.16 * kick, 0.25 + 0.4 * kick, -0.1, 0.5)
	pose.Root = j(0, 0, 0, -0.1 * kick)
	return pose
end

local function holdSpinPose(t: number): Pose
	return {
		Root = j(0, t * math.pi * 2 * SWING_SIGN, 0, -0.1),
		RightShoulder = j(0.25 * SWING_SIGN, 0, 1.35),
		RightElbow = j(0.15 * SWING_SIGN, 0, 0),
		LeftShoulder = j(0.25 * SWING_SIGN, 0, -1.2),
		LeftElbow = j(0.2 * SWING_SIGN, 0, 0),
		Waist = j(-0.12, 0, 0.18 * SWING_SIGN),
		Neck = j(0.1, 0, 0),
	}
end

local function throwPose(t: number): Pose
	-- Tarik ke atas kepala, lecutkan sampai lengan lurus ke depan, turunkan.
	local wind = seg(t, 0, 0.34)
	local whip = seg(t, 0.34, 0.54)
	local settle = seg(t, 0.66, 1)

	local shoulder = 2.8 * wind - 1.5 * whip - 1.3 * settle
	local elbow = 1.5 * wind - 1.4 * whip - 0.1 * settle
	local head = 2.2 * wind - 2.1 * whip - 0.1 * settle
	local chest = (-0.6 * wind + 1.1 * whip) * (1 - settle)

	return {
		Root = j(0, 0.4 * chest * SWING_SIGN, 0, -0.2 * wind * (1 - settle)),
		RightShoulder = j(shoulder * SWING_SIGN, 0, 0.25 * wind * (1 - settle)),
		RightElbow = j(elbow * SWING_SIGN, 0, 0),
		RightWrist = j(head - (shoulder + elbow) * SWING_SIGN, 0, 0),
		LeftShoulder = j((1.4 * wind - 1.6 * whip + 0.2 * settle) * SWING_SIGN, 0, -0.3),
		LeftElbow = j((0.3 + 0.5 * whip * (1 - settle)) * SWING_SIGN, 0, 0),
		Waist = j((0.2 * wind - 0.55 * whip) * (1 - settle), 0.6 * chest * SWING_SIGN, 0),
		Neck = j(0, -0.3 * chest * SWING_SIGN, 0),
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
		RightShoulder = j((2.75 * up + pulse) * SWING_SIGN, 0, 0.22),
		RightElbow = j((0.35 * up + 0.12) * SWING_SIGN, 0, 0),
		LeftShoulder = j((-0.8 * up) * SWING_SIGN, 0, -0.35 - 0.2 * up),
		LeftElbow = j((0.6 + 0.4 * up) * SWING_SIGN, 0, 0),
		Waist = j(0.12 * up, 0, 0),
		-- Kepala menengadah mengikuti senjata yang diangkat.
		Neck = j(-0.3 * up + pulse, 0, 0),
	}
end

local function shootPose(t: number): Pose
	local kick = recoil(t, 0.25)
	-- Hentakan = senjata terdorong MUNDUR (bahu turun, siku menekuk) sambil
	-- moncong mendongak. Bahu yang maju terbaca sebagai menyodok.
	return aim(1.35 - 0.3 * kick, 0.2 + 0.55 * kick, 0.16 * kick, 0.45 * kick, -0.12, 0.5)
end

-- TETAP MEMBIDIK SESUDAH MENEMBAK
--
-- Tanpa ini tiap peluru mengangkat lengan dari pinggang lalu menurunkannya
-- lagi, dan gerakan naik-turun itu jauh lebih besar daripada hentakannya:
-- yang terlihat ayunan lengan, bukan tembakan.
Poses.AIM_LINGER = 1

-- Pose bidik yang ditahan sesudah gerakan `move`; nil untuk gerakan yang bukan
-- tembakan.
function Poses.aimRest(move: string): Pose?
	if move:find("launch") then
		return aim(1.15, 0.45, 0, 0, -0.1, 0.5)
	elseif move:find("shoot") then
		return aim(1.35, 0.2, 0, 0, -0.12, 0.5)
	end
	return nil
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
	strike = strikePose,
	chop = chopPose,
	thrust = thrustPose,
	bash = bashPose,
	hold_shoot = holdShootPose,
	hold_launch = holdLaunchPose,
	hold_spin = holdSpinPose,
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
local function solveState(state: string, phase: number, amp: number, swing: number?): Pose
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

function Poses.solve(state: string, phase: number, amp: number, swing: number?): Pose
	local pose = solveState(state, phase, amp, swing)
	-- Pergelangan hanya dipakai gerakan serangan. Tanpa nilai nol di sini dia
	-- tertinggal menekuk sesudah serangannya selesai.
	pose.RightWrist = pose.RightWrist or j(0, 0, 0)
	return pose
end

-- Peredam menuju sasaran. Di sini, bukan di controller, supaya pratinjau di
-- browser memutar persis yang terlihat di game.
--
-- Serangan dikejar jauh lebih cepat: pada 14, hentakan 0.1 detik hanya sempat
-- menempuh sebagian jalan dan yang terlihat nyaris tidak bergerak.
Poses.BLEND_RATE = 14
Poses.ATTACK_BLEND_RATE = 40

function Poses.blend(joint: string, now: JointPose, goal: JointPose, dt: number, rate: number)
	local alpha = 1 - math.exp(-dt * rate)
	for index = 1, 6 do
		local delta = goal[index] - now[index]
		-- Putaran penuh berakhir di 2*pi, sudut yang sama dengan 0. Tanpa
		-- jalan terpendek badannya memutar balik satu lingkaran sesudahnya.
		if joint == "Root" and index == 2 then
			delta = (delta + math.pi) % (math.pi * 2) - math.pi
		end
		now[index] += delta * alpha
	end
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
