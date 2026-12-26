-- MoveRules.spec.luau — aturan sikap badan, stamina, dan dash (Soal 4).
--
-- Modul ini di-require DUA SISI: `MovementService` memakainya untuk
-- menegakkan aturan, `StanceController` memakainya untuk menggambar bar
-- stamina. Itu yang membuat test di sini berbeda nilainya dari test modul
-- lain: selisih sekecil apa pun di sini tidak muncul sebagai error, dia
-- muncul sebagai bar di layar yang berbohong tentang apa yang sebenarnya
-- diizinkan server, dan pemain tidak punya cara menyadarinya.
--
-- Yang SENGAJA tidak dites di sini: dorongan dash dan penulisan WalkSpeed.
-- Keduanya menyentuh Humanoid dan BasePart, jadi tempatnya harness Studio,
-- bukan Lune. Yang bisa dites di sini cuma keputusannya, dan keputusan itulah
-- yang dipegang kedua sisi.

local MoveRules = require("../src/shared/Modules/MoveRules")

local cases = {}

-- --------------------------------------------------------------------------
-- Angka yang di-ship
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "validate() lolos dengan angka yang di-ship",
	run = function()
		local ok, err = MoveRules.validate()
		assert(ok, tostring(err))
	end,
})

table.insert(cases, {
	name = "tiap sikap punya kecepatan DAN tinggi lompat",
	run = function()
		-- Sikap yang punya kecepatan tapi tidak punya tinggi lompat tidak
		-- error: `jumpHeightFor` diam-diam mengembalikan tinggi `walk`, dan
		-- pemain melompat setinggi berjalan sambil jongkok.
		for name in MoveRules.SPEEDS do
			assert(
				MoveRules.JUMP_HEIGHTS[name] ~= nil,
				string.format("sikap %s tidak punya tinggi lompat", name)
			)
		end
	end,
})

table.insert(cases, {
	name = "jongkok lebih lambat daripada sikap bawaan",
	run = function()
		assert(
			MoveRules.SPEEDS.crouch < MoveRules.SPEEDS[MoveRules.DEFAULT_STANCE],
			"jongkok harus lebih lambat"
		)
		assert(
			MoveRules.SPEEDS[MoveRules.DEFAULT_STANCE] ~= nil,
			"sikap bawaan harus punya kecepatan"
		)
	end,
})

table.insert(cases, {
	name = "jongkok tidak bisa melompat sama sekali, bukan melompat kecil",
	run = function()
		-- Nol, bukan angka kecil. Lompatan kecil terbaca sebagai lompatan yang
		-- GAGAL, dan pemain akan terus mencobanya sambil mengira ada bug.
		assert(
			MoveRules.jumpHeightFor("crouch") == 0,
			string.format("tinggi lompat jongkok %f", MoveRules.jumpHeightFor("crouch"))
		)
	end,
})

table.insert(cases, {
	name = "jongkok memulihkan stamina lebih cepat daripada berlari",
	run = function()
		-- Kalau tidak, tidak ada satu pun alasan untuk menekan tombol jongkok,
		-- dan sikap yang diminta Soal 4 jadi tombol yang cuma memperlambat.
		-- Ini satu-satunya alasan jongkok masih ada sejak berlari jadi gratis.
		local crouched = MoveRules.stepStamina(0, "crouch", 1)
		local ran = MoveRules.stepStamina(0, MoveRules.DEFAULT_STANCE, 1)
		assert(crouched > ran, string.format("jongkok %f, lari %f", crouched, ran))
	end,
})

table.insert(cases, {
	name = "biaya dash bisa dibayar dari stamina penuh",
	run = function()
		-- Angka yang sah sendirian tapi menjadikan satu tombol mustahil
		-- ditekan. Gejalanya terbaca sebagai tombol rusak, bukan sebagai angka
		-- salah, jadi yang dicari orang pertama kali adalah input-nya.
		assert(MoveRules.DASH_COST <= MoveRules.MAX_STAMINA, "dash lebih mahal dari stamina penuh")
	end,
})

table.insert(cases, {
	name = "dash benar-benar memindahkan badan lebih jauh daripada berlari",
	run = function()
		-- Dash yang jaraknya setara berlari bukan gerakan menghindar, dia cuma
		-- animasi. Pernah terjadi: 64 stud/detik selama 0,22 detik, sementara
		-- berlari sendiri sudah 25.
		local dash = MoveRules.DASH_SPEED * MoveRules.DASH_DURATION
		local run = MoveRules.SPEEDS[MoveRules.DEFAULT_STANCE] * MoveRules.DASH_DURATION
		assert(dash >= run * 2, string.format("dash %.1f stud, lari %.1f stud", dash, run))
	end,
})

-- --------------------------------------------------------------------------
-- isStance: gerbang untuk data yang datang dari client
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "isStance menerima kedua nama sikap",
	run = function()
		assert(MoveRules.isStance("sprint"), "sprint harus diterima")
		assert(MoveRules.isStance("crouch"), "crouch harus diterima")
	end,
})

table.insert(cases, {
	name = "isStance menolak yang bukan string tanpa error",
	run = function()
		-- `MovementService` meneruskan muatan remote apa adanya ke sini, dan
		-- muatan remote bisa berisi apa saja. Yang dituntut bukan cuma
		-- "menolak", melainkan menolak TANPA error: error di handler remote
		-- menjatuhkan satu frame gerak untuk semua pemain, bukan cuma untuk
		-- client yang nakal.
		assert(not MoveRules.isStance(nil), "nil harus ditolak")
		assert(not MoveRules.isStance(7), "angka harus ditolak")
		assert(not MoveRules.isStance(true), "boolean harus ditolak")
		assert(not MoveRules.isStance({}), "tabel harus ditolak")
	end,
})

table.insert(cases, {
	name = "isStance menolak nama yang hampir benar",
	run = function()
		-- "run" sengaja ikut disebut: `Poses.STATES` memang punya "run", dan
		-- dua kosakata yang mirip tapi tidak sama adalah tempat orang keliru
		-- mengirim nama yang satu ke tempat yang satunya.
		assert(not MoveRules.isStance("sprintt"), "salah ketik harus ditolak")
		assert(not MoveRules.isStance("Sprint"), "beda huruf besar harus ditolak")
		assert(not MoveRules.isStance("run"), "nama state animasi bukan nama sikap")
		assert(not MoveRules.isStance("walk"), "sikap jalan sudah dicabut")
	end,
})

table.insert(cases, {
	name = "nama sikap 'crouch' dipatok, karena file lain menulisnya literal",
	run = function()
		-- `CharacterAnimatorController` membandingkan atribut `Stance` dengan
		-- string "crouch" langsung, bukan lewat konstanta. Mengganti nama
		-- sikap ini di modul ini TIDAK akan menghasilkan error di mana pun:
		-- pose jongkoknya cuma berhenti muncul, dan karakternya tetap berjalan
		-- pelan seperti biasa. Test ini yang menghentikannya di sini.
		assert(MoveRules.SPEEDS.crouch ~= nil, "nama sikap 'crouch' tidak boleh diganti")
	end,
})

-- --------------------------------------------------------------------------
-- resolveStance
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "resolveStance menjatuhkan nama tak dikenal ke sikap bawaan",
	run = function()
		assert(MoveRules.resolveStance("terbang") == MoveRules.DEFAULT_STANCE, "tak dikenal")
		assert(MoveRules.resolveStance("") == MoveRules.DEFAULT_STANCE, "kosong")
		assert(MoveRules.resolveStance("walk") == MoveRules.DEFAULT_STANCE, "sikap yang dicabut")
	end,
})

table.insert(cases, {
	name = "sikap tidak lagi pernah ditahan stamina",
	run = function()
		-- Dulu sprint putus saat stamina habis, dan pemain melambat di tengah
		-- kepungan justru pada saat dia paling perlu lari. Sejak 26 Desember
		-- 2026 stamina tidak menyentuh sikap sama sekali, cuma dash.
		assert(MoveRules.resolveStance("crouch") == "crouch", "jongkok selalu boleh")
		assert(MoveRules.resolveStance("sprint") == "sprint", "lari selalu boleh")
	end,
})

table.insert(cases, {
	name = "apa pun yang dikembalikan resolveStance punya kecepatan dan tinggi lompat",
	run = function()
		-- `MovementService` menulis hasil fungsi ini apa adanya ke atribut
		-- `Stance`, dan dari situ dia dibaca animator di setiap client. Satu
		-- nilai balik yang tidak ada di SPEEDS berarti pemain yang diam-diam
		-- berlari dengan kecepatan bawaan padahal atributnya bukan nama sikap.
		for _, requested in { "walk", "sprint", "crouch", "terbang", "", "run" } do
			local resolved = MoveRules.resolveStance(requested)
			assert(
				MoveRules.SPEEDS[resolved] ~= nil,
				string.format("resolveStance mengembalikan %q", resolved)
			)
			assert(
				MoveRules.JUMP_HEIGHTS[resolved] ~= nil,
				string.format("sikap balik %q tidak punya tinggi lompat", resolved)
			)
		end
	end,
})

-- --------------------------------------------------------------------------
-- stepStamina
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "berlari TIDAK lagi menguras stamina, dia memulihkannya",
	run = function()
		-- Inti perubahan 26 Desember 2026. Kalau lari kembali menguras,
		-- pemain akan kehabisan tenaga tanpa pernah menekan tombol apa pun,
		-- karena sekarang tidak ada cara untuk tidak berlari.
		local after = MoveRules.stepStamina(50, MoveRules.DEFAULT_STANCE, 1)
		assert(
			math.abs(after - (50 + MoveRules.RUN_REGEN)) < 1e-6,
			string.format("berlari satu detik jadi %f, harusnya pulih", after)
		)
	end,
})

table.insert(cases, {
	name = "jongkok memulihkan lebih deras",
	run = function()
		local after = MoveRules.stepStamina(0, "crouch", 1)
		assert(
			math.abs(after - MoveRules.CROUCH_REGEN) < 1e-6,
			string.format("jongkok jadi %f", after)
		)
	end,
})

table.insert(cases, {
	name = "stamina tidak pernah melewati batas atas",
	run = function()
		-- dt besar bukan karangan: satu frame yang tersendat (server lag
		-- spike, Studio yang baru selesai compile) benar-benar mengirim dt
		-- sebesar ini, dan tanpa clamp bar stamina melebihi lebar panelnya.
		assert(MoveRules.stepStamina(100, "sprint", 10) == MoveRules.MAX_STAMINA, "lari")
		assert(MoveRules.stepStamina(100, "crouch", 10) == MoveRules.MAX_STAMINA, "jongkok")
	end,
})

table.insert(cases, {
	name = "dt nol tidak mengubah apa pun",
	run = function()
		-- Heartbeat bisa mengirim dt nol pada frame pertama.
		for _, stance in { "sprint", "crouch" } do
			assert(
				MoveRules.stepStamina(42, stance, 0) == 42,
				string.format("sikap %s mengubah stamina pada dt nol", stance)
			)
		end
	end,
})

table.insert(cases, {
	name = "stamina kosong pulih cukup cepat untuk dash berikutnya",
	run = function()
		-- Diuji sebagai LANGKAH, bukan sebagai pembagian, supaya yang
		-- dibuktikan jalur yang benar-benar dipakai server tiap frame. Kalau
		-- pemulihannya terlalu lambat, dash hilang dari permainan beberapa
		-- detik setelah wave dimulai dan tidak pernah kembali.
		local stamina = 0
		local elapsed = 0
		local dt = 1 / 60
		while stamina < MoveRules.DASH_COST and elapsed < 30 do
			stamina = MoveRules.stepStamina(stamina, MoveRules.DEFAULT_STANCE, dt)
			elapsed += dt
		end
		assert(elapsed <= 4, string.format("menunggu dash %.1f detik sambil berlari", elapsed))
	end,
})

-- --------------------------------------------------------------------------
-- canDash
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "dash menuntut DUA syarat, dan masing-masing cukup untuk menolak",
	run = function()
		local cost = MoveRules.DASH_COST
		local cooldown = MoveRules.DASH_COOLDOWN

		-- Tenaga cukup, cooldown belum lewat.
		assert(not MoveRules.canDash(100, 10, 10 - cooldown * 0.5), "cooldown harus menolak")
		-- Cooldown sudah lewat, tenaga kurang.
		assert(not MoveRules.canDash(cost - 1, 10, 0), "tenaga kurang harus menolak")
		-- Keduanya terpenuhi.
		assert(MoveRules.canDash(cost, 10, 0), "keduanya terpenuhi harus lolos")
	end,
})

table.insert(cases, {
	name = "dash pertama dalam satu nyawa tidak tertahan cooldown",
	run = function()
		-- `MovementService` memulai `lastDashAt` di -math.huge supaya pemain
		-- yang baru spawn tidak perlu menunggu. Nol tidak akan cukup: `now`
		-- adalah os.clock(), dan nilainya tidak dijamin besar.
		assert(MoveRules.canDash(100, 0, -math.huge), "dash pertama harus boleh")
	end,
})

table.insert(cases, {
	name = "tepat di batas cooldown sudah boleh",
	run = function()
		assert(MoveRules.canDash(100, MoveRules.DASH_COOLDOWN, 0), "tepat di batas harus boleh")
	end,
})

table.insert(cases, {
	name = "dash kedua beruntun selalu tertahan oleh salah satu syarat",
	run = function()
		-- Dua dash beruntun adalah cara paling murah keluar dari arena. Yang
		-- dipatok di sini bukan syarat yang mana yang menahannya, melainkan
		-- bahwa SELALU ADA yang menahan: biaya, cooldown, atau keduanya.
		local afterOne = MoveRules.MAX_STAMINA - MoveRules.DASH_COST
		assert(
			not MoveRules.canDash(afterOne, 0, 0),
			"dash kedua pada saat yang sama harus tertahan"
		)
	end,
})

return cases
