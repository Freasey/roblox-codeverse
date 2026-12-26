--!strict
-- MoveRules.luau: aturan gerak pemain: sikap badan, stamina, dan dash.
--
-- Modul murni: tanpa game:GetService, tanpa Instance. Dipakai DUA SISI,
-- server memakainya untuk menegakkan aturan, client memakainya untuk
-- menggambar bar stamina. Satu sumber angka, jadi bar di layar tidak pernah
-- bercerita berbeda dari apa yang sebenarnya diizinkan server.
--
-- KENAPA LARI TIDAK PUNYA HARGA LAGI
--
-- Versi pertama memberi tiga sikap yang saling tukar lewat stamina: sprint
-- cepat tapi menguras, jalan netral, jongkok lambat tapi memulihkan. Di atas
-- kertas itu membuat gerak jadi keputusan.
--
-- Di dalam permainan tidak. Pemain menahan Shift sepanjang match, karena
-- berjalan tidak pernah punya alasan selain menunggu stamina pulih, dan
-- "menunggu" bukan keputusan, itu jeda. Yang tersisa cuma satu tombol yang
-- harus ditahan terus-menerus supaya kecepatannya normal, dan satu bar yang
-- menghukum pemain karena melakukan satu-satunya hal yang masuk akal.
--
-- Jadi pada 26 Desember 2026 sikap `walk` dicabut: pemain selalu berlari,
-- gratis. Yang tersisa dua sikap, lari dan jongkok, dan stamina tinggal punya
-- satu pembeli, yaitu dash.
--
-- Nama `sprint` sengaja dipertahankan untuk sikap bawaan, bukan diganti jadi
-- `walk`. Nama itu sudah dipakai pose badan, FOV kamera, dan atribut yang
-- direplikasi ke client lain; mengganti nama hanya untuk kerapian berarti
-- menyentuh lima file demi string yang tidak dilihat pemain.

local MoveRules = {}

export type Stance = string

-- Kecepatan tiap sikap, dalam stud/detik. `sprint` 25 adalah kecepatan
-- bawaan pemain sekarang -- bukan 16 milik Roblox, karena arena ini lebar dan
-- musuhnya datang dari empat lane sekaligus.
MoveRules.SPEEDS = {
	sprint = 25,
	crouch = 7,
} :: { [string]: number }

-- Sikap yang dipakai kalau yang diminta tidak dikenal. Satu-satunya sikap
-- bawaan yang ada, dan ditulis sebagai konstanta supaya tidak ada file yang
-- perlu menebak namanya.
MoveRules.DEFAULT_STANCE = "sprint"

-- Tinggi lompat per sikap. Jongkok tidak bisa melompat sama sekali, nol,
-- bukan angka kecil. Lompatan kecil saat jongkok akan terbaca sebagai lompatan
-- yang gagal, dan pemain akan terus mencobanya.
MoveRules.JUMP_HEIGHTS = {
	sprint = 8.4,
	crouch = 0,
} :: { [string]: number }

MoveRules.MAX_STAMINA = 100

-- Stamina sekarang hanya punya satu pembeli: dash. Lari tidak menguras apa
-- pun, jongkok memulihkan lebih cepat daripada berlari -- itu satu-satunya
-- alasan jongkok masih ada selain mengecilkan badan.
MoveRules.RUN_REGEN = 14
MoveRules.CROUCH_REGEN = 26

-- Dash. Angkanya dinaikkan 26 Desember 2026: 64 stud/detik selama 0,22 detik
-- terasa seperti tersandung, bukan meluncur, apalagi sekarang kecepatan
-- berlari sendiri sudah 25. Selisih antara berlari dan dash yang cuma dua
-- setengah kali, selama seperlima detik, tidak terbaca sebagai gerakan
-- menghindar.
--
-- 92 selama 0,32 detik adalah sekitar 29 stud, jauhnya kira-kira dua lane.
-- Biayanya ikut naik supaya dash tidak jadi cara berjalan yang lebih cepat:
-- dari stamina penuh dapat tiga dash, dan pulih penuh butuh sekitar tujuh
-- detik berlari.
MoveRules.DASH_COST = 30
MoveRules.DASH_COOLDOWN = 1.1
MoveRules.DASH_SPEED = 92
MoveRules.DASH_DURATION = 0.32

function MoveRules.isStance(name: unknown): boolean
	return type(name) == "string" and MoveRules.SPEEDS[name] ~= nil
end

function MoveRules.speedFor(stance: Stance): number
	return MoveRules.SPEEDS[stance] or MoveRules.SPEEDS[MoveRules.DEFAULT_STANCE]
end

function MoveRules.jumpHeightFor(stance: Stance): number
	local height = MoveRules.JUMP_HEIGHTS[stance]
	if height == nil then
		return MoveRules.JUMP_HEIGHTS[MoveRules.DEFAULT_STANCE]
	end
	return height
end

-- Satu langkah waktu untuk stamina. Murni: terima nilai sekarang, kembalikan
-- nilai berikutnya. Tidak menyimpan apa pun, jadi server bisa memanggilnya
-- untuk empat pemain sekaligus dan client bisa memanggilnya untuk dirinya
-- sendiri, dari fungsi yang sama persis.
function MoveRules.stepStamina(current: number, stance: Stance, dt: number): number
	local regen = if stance == "crouch" then MoveRules.CROUCH_REGEN else MoveRules.RUN_REGEN
	return math.clamp(current + regen * dt, 0, MoveRules.MAX_STAMINA)
end

-- Sikap yang BOLEH dipakai. Tinggal satu pekerjaan sejak lari jadi gratis:
-- menolak nama yang tidak dikenal. Tetap ada sebagai fungsi, dan tetap
-- dipanggil server tiap frame, karena niat datang dari client dan client bisa
-- mengirim string apa saja.
function MoveRules.resolveStance(requested: Stance): Stance
	if not MoveRules.isStance(requested) then
		return MoveRules.DEFAULT_STANCE
	end
	return requested
end

-- Dash diizinkan kalau tenaganya cukup DAN cooldown-nya sudah lewat. Dua
-- syarat, bukan satu: cooldown saja membuat dash jadi tombol gratis yang
-- ditekan terus-menerus, dan biaya saja membuat pemain bisa menghabiskan
-- seluruh stamina dalam satu frame dengan menekan tombolnya berkali-kali.
function MoveRules.canDash(stamina: number, now: number, lastDashAt: number): boolean
	if stamina < MoveRules.DASH_COST then
		return false
	end
	return now - lastDashAt >= MoveRules.DASH_COOLDOWN
end

function MoveRules.validate(): (boolean, string?)
	for name, speed in MoveRules.SPEEDS do
		if MoveRules.JUMP_HEIGHTS[name] == nil then
			return false, string.format("sikap %s tidak punya tinggi lompat", name)
		end
		if speed <= 0 then
			return false, string.format("sikap %s berkecepatan %d", name, speed)
		end
	end

	if MoveRules.SPEEDS[MoveRules.DEFAULT_STANCE] == nil then
		return false, "sikap bawaan tidak punya kecepatan"
	end
	if MoveRules.SPEEDS.crouch >= MoveRules.SPEEDS[MoveRules.DEFAULT_STANCE] then
		return false, "jongkok harus lebih lambat daripada berlari"
	end

	-- Jongkok harus benar-benar memulihkan lebih cepat daripada berlari, kalau
	-- tidak tidak ada satu pun alasan untuk menekan tombolnya.
	if MoveRules.CROUCH_REGEN <= MoveRules.RUN_REGEN then
		return false, "jongkok harus memulihkan stamina lebih cepat daripada berlari"
	end

	-- Dash yang lebih mahal daripada stamina penuh bukan angka yang salah
	-- sedikit: dia tombol yang MUSTAHIL ditekan, dan yang dicari orang pertama
	-- kali kalau itu terjadi adalah input-nya, bukan angkanya.
	if MoveRules.DASH_COST > MoveRules.MAX_STAMINA then
		return false,
			string.format(
				"dash berharga %d dari stamina penuh %d, dash tidak akan pernah bisa dibayar",
				MoveRules.DASH_COST,
				MoveRules.MAX_STAMINA
			)
	end

	-- Dash harus benar-benar memindahkan badan lebih jauh daripada sekadar
	-- berlari selama waktu yang sama, kalau tidak dia cuma animasi.
	local dashDistance = MoveRules.DASH_SPEED * MoveRules.DASH_DURATION
	local runDistance = MoveRules.SPEEDS[MoveRules.DEFAULT_STANCE] * MoveRules.DASH_DURATION
	if dashDistance < runDistance * 2 then
		return false,
			string.format("dash cuma %.1f stud, berlari saja sudah %.1f", dashDistance, runDistance)
	end

	return true, nil
end

return MoveRules
