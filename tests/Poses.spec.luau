-- Poses.spec.luau — gerakan serangan, satu per kemampuan.
--
-- Kenapa modul pose layak dites sama sekali, padahal hasilnya "cuma" angka
-- yang jadi gerakan: tidak ada satu pun kegagalan di sini yang muncul sebagai
-- error. Gerakan yang membeku di tengah, lengan yang tertinggal terentang
-- setelah klip habis, atau kemampuan yang tidak punya gerakan sendiri semuanya
-- berakhir sebagai "animasinya kok aneh" yang tidak bisa dilacak siapa pun ke
-- satu baris.
--
-- Yang TIDAK bisa dites di sini: apakah gerakannya enak dilihat. Itu mata
-- manusia, dan tempatnya harness pratinjau atau game. Yang dites di sini
-- struktur: setiap kemampuan punya gerakan, setiap gerakan punya durasi,
-- angkanya terbatas, dan sendinya dikenal.

local Abilities = require("../src/shared/Modules/Abilities")
local Families = require("../src/shared/Modules/Families")
local FormRules = require("../src/shared/Modules/FormRules")
local Poses = require("../src/shared/Modules/Poses")

local cases = {}

-- Setiap bentuk yang benar-benar bisa dipegang pemain: pangkal tiap keluarga
-- plus satu bentuk per stat. Dibangun dari `Families`, bukan diketik, supaya
-- keluarga keempat yang ditambahkan nanti ikut tertangkap tanpa ada yang perlu
-- ingat memperbarui berkas ini.
--
-- Dulu daftar ini dibangun dari `FormRules.FORM_OF` saja, dan itu cuma
-- keluarga Wrench. Akibatnya delapan senjata keluarga Pistol dan Granat tidak
-- pernah diperiksa satu kali pun -- termasuk Bruteforce Repeater, yang
-- cooldown-nya 0.11 detik sementara gerakan tembak yang dipakainya 0.20.
-- Invariant yang paling penting di berkas ini sudah bocor di sana tanpa ada
-- yang tahu.
local function shippedWeapons(): { string }
	local ids = {}
	for _, familyId in Families.ORDER do
		table.insert(ids, Families.starterOf(familyId))
		for _, weaponId in Families.formsOf(familyId) do
			table.insert(ids, weaponId)
		end
	end
	return ids
end

local function jointSet(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, name in Poses.JOINTS do
		set[name] = true
	end
	return set
end

-- --------------------------------------------------------------------------
-- Kelengkapan
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "tiap gerakan punya durasi yang masuk akal",
	run = function()
		for _, move in Poses.MOVES do
			local seconds = Poses.ATTACK_DURATION[move]
			assert(seconds ~= nil, string.format("gerakan '%s' tanpa durasi", move))
			assert(
				seconds > 0.05 and seconds < 2,
				string.format("durasi '%s' di luar akal: %s", move, tostring(seconds))
			)
		end
	end,
})

table.insert(cases, {
	name = "tiap kemampuan yang di-ship punya gerakan sendiri",
	run = function()
		for _, weaponId in shippedWeapons() do
			for _, slot in Abilities.SLOTS do
				local ability = Abilities.get(weaponId, slot)
				assert(ability ~= nil, string.format("%s tidak punya slot %s", weaponId, slot))
				local move = Poses.moveFor(
					(ability :: any).kind,
					slot,
					weaponId,
					(ability :: any).tickSeconds ~= nil
				)
				assert(
					Poses.ATTACK_DURATION[move] ~= nil,
					string.format("%s/%s jatuh ke gerakan tak dikenal '%s'", weaponId, slot, move)
				)
			end
		end
	end,
})

-- Gerakan yang sama untuk dua slot yang terasa berbeda adalah kegagalan yang
-- tidak pernah muncul sebagai error: kedua kemampuan jalan, cuma pemainnya
-- tidak bisa membedakan mana yang baru saja dia pakai.
--
-- Yang diuji di sini kontras DI DALAM satu senjata, bukan antar senjata. Dua
-- senjata boleh berbagi gerakan kalau kemampuannya memang mirip -- Spawn dan
-- Trap dua-duanya lemparan pendek -- tapi slot pertama dan kedua senjata yang
-- SAMA dipakai bergantian terus-menerus, dan di situ kemiripan langsung
-- terasa sebagai tombol yang tidak melakukan apa-apa.
table.insert(cases, {
	name = "slot ringan dan berat tiap senjata tidak berbagi gerakan",
	run = function()
		for _, weaponId in shippedWeapons() do
			local light = Abilities.get(weaponId, "light") :: any
			local heavy = Abilities.get(weaponId, "heavy") :: any
			local moveLight = Poses.moveFor(light.kind, "light", weaponId, light.tickSeconds ~= nil)
			local moveHeavy = Poses.moveFor(heavy.kind, "heavy", weaponId, heavy.tickSeconds ~= nil)
			assert(
				moveLight ~= moveHeavy,
				string.format("%s memutar '%s' di kedua slot", weaponId, moveLight)
			)
		end
	end,
})

-- Senjata api tidak boleh memutar gerakan jarak dekat. Ini test yang paling
-- dekat dengan apa yang benar-benar dilihat pemain, dan dia ada karena
-- kesalahannya pernah tayang: Broadcast memutar `arc_heavy` -- ayunan palu
-- 180 derajat -- padahal kemampuannya "sekali tembak ke semua musuh di
-- depanmu", dan Rainbow Table memutar ayunan memutar jarak dekat.
--
-- Sebabnya satu: `kind` menyatakan BENTUK SASARAN ("arc" = kerucut di depan,
-- "spin" = melingkari pemain), bukan gerakan, dan dulu gerakan dipilih dari
-- `kind` saja.
table.insert(cases, {
	name = "senjata api tidak memutar gerakan jarak dekat",
	run = function()
		local MELEE = {
			arc_light = true,
			arc_heavy = true,
			leap = true,
			spin = true,
			push = true,
			strike = true,
			chop = true,
			thrust = true,
			bash = true,
		}
		for weaponId in Poses.FIREARMS do
			for _, slot in Abilities.SLOTS do
				local ability = Abilities.get(weaponId, slot) :: any
				local move = Poses.moveFor(ability.kind, slot, weaponId, ability.tickSeconds ~= nil)
				assert(
					not MELEE[move],
					string.format("%s/%s memutar gerakan melee '%s'", weaponId, slot, move)
				)
			end
		end
	end,
})

-- Daftar senjata api diketik tangan di Poses.luau supaya modul itu tetap tanpa
-- dependensi. Harga dari pilihan itu: daftarnya bisa ketinggalan. Test ini
-- yang membayarnya -- keluarga keempat yang ditambahkan tanpa didaftarkan
-- gagal di sini, bukan di layar pemain.
table.insert(cases, {
	name = "daftar senjata api cocok dengan keluarga jarak jauh",
	run = function()
		local expected: { [string]: boolean } = {}
		for _, familyId in Families.ORDER do
			if familyId == "wrench" then
				continue
			end
			expected[Families.starterOf(familyId)] = true
			for _, weaponId in Families.formsOf(familyId) do
				expected[weaponId] = true
			end
		end
		for weaponId in expected do
			assert(
				Poses.FIREARMS[weaponId],
				string.format("%s tidak terdaftar di Poses.FIREARMS", weaponId)
			)
		end
		for weaponId in Poses.FIREARMS do
			assert(
				expected[weaponId],
				string.format("%s terdaftar sebagai senjata api tapi bukan", weaponId)
			)
		end
	end,
})

-- Pelontar bertabung tidak boleh memutar lemparan tangan. Ini satu-satunya
-- test di berkas ini yang menguji ARTI gerakannya, bukan strukturnya, dan dia
-- ada karena kesalahannya pernah terjadi: keempat pelontar memakai `throw`
-- sampai 20 Desember 2026.
-- Ini yang lolos ke game: lengan ke belakang, moncong ke lantai, semua test
-- hijau. Arah laras = jumlah sudut X dari pinggang sampai pergelangan.
table.insert(cases, {
	name = "moncong senjata api menunjuk ke depan dan lengannya di depan",
	run = function()
		for _, move in Poses.MOVES do
			if not (move:find("shoot") or move:find("launch")) then
				continue
			end
			for step = 0, 40 do
				local pose = Poses.attack(move, step / 40)
				local shoulder = pose.RightShoulder[1]
				local lift = pose.Waist[1] + shoulder + pose.RightElbow[1] + pose.RightWrist[1]
				assert(shoulder > 0.9, string.format("'%s' lengannya tidak ke depan", move))
				assert(
					lift > -0.2 and lift < 1.1,
					string.format("'%s' moncongnya %.2f rad dari datar", move, lift)
				)
			end
		end
	end,
})

table.insert(cases, {
	name = "gerakan tahan tersambung mulus saat diulang",
	run = function()
		for _, move in { "hold_shoot", "hold_launch", "hold_spin" } do
			local first, last = Poses.attack(move, 0), Poses.attack(move, 1)
			for name, value in first do
				for index = 1, 6 do
					local gap = (last[name][index] - value[index] + math.pi) % (math.pi * 2)
						- math.pi
					assert(math.abs(gap) < 0.01, string.format("'%s' tersentak di %s", move, name))
				end
			end
		end
	end,
})

table.insert(cases, {
	name = "pelontar menembak, bukan melempar dengan tangan",
	run = function()
		for _, weaponId in { "weapon_boss_a", "weapon_panic", "weapon_botnet", "weapon_sandbox" } do
			for _, slot in Abilities.SLOTS do
				local ability = Abilities.get(weaponId, slot) :: any
				if ability.kind == "lob" then
					local move =
						Poses.moveFor(ability.kind, slot, weaponId, ability.tickSeconds ~= nil)
					assert(
						move == "launch" or move == "launch_heavy" or move == "hold_launch",
						string.format("%s/%s memutar '%s'", weaponId, slot, move)
					)
				end
			end
		end
	end,
})

-- Ini invariant yang ditulis sebagai komentar di Poses.luau, dan komentar
-- tidak menjaga apa pun. Gerakan yang lebih panjang dari cooldown akan
-- dipotong oleh serangan berikutnya setiap kali pemain menekan secepat yang
-- diizinkan -- dan yang terlihat bukan "terpotong", melainkan gerakan yang
-- tidak pernah sampai ke pukulannya.
table.insert(cases, {
	name = "durasi gerakan tidak pernah melebihi cooldown kemampuannya",
	run = function()
		for _, weaponId in shippedWeapons() do
			for _, slot in Abilities.SLOTS do
				local ability = Abilities.get(weaponId, slot) :: any
				local move = Poses.moveFor(ability.kind, slot, weaponId, ability.tickSeconds ~= nil)
				local seconds = Poses.attackDuration(move)
				assert(
					seconds <= ability.cooldown,
					string.format(
						"%s/%s: gerakan %.2f dtk lebih panjang dari cooldown %.2f dtk",
						weaponId,
						slot,
						seconds,
						ability.cooldown
					)
				)
			end
		end
	end,
})

-- --------------------------------------------------------------------------
-- Bentuk keluaran
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "tiap gerakan menghasilkan angka terbatas di sendi yang dikenal",
	run = function()
		local known = jointSet()
		for _, move in Poses.MOVES do
			for step = 0, 40 do
				local t = step / 40
				local pose = Poses.attack(move, t)
				local count = 0
				for name, value in pose do
					count += 1
					assert(known[name], string.format("'%s' memakai sendi asing: %s", move, name))
					assert(#value == 6, string.format("'%s' sendi %s bukan 6 angka", move, name))
					for index, number in value do
						assert(
							number == number and number ~= math.huge and number ~= -math.huge,
							string.format(
								"'%s' sendi %s angka %d tidak terbatas",
								move,
								name,
								index
							)
						)
						local limit = if index <= 3 then 7 else 4
						assert(
							math.abs(number) <= limit,
							string.format(
								"'%s' sendi %s angka %d di luar batas: %.2f",
								move,
								name,
								index,
								number
							)
						)
					end
				end
				assert(count > 0, string.format("'%s' tidak menggerakkan apa pun", move))
			end
		end
	end,
})

-- Pose parsial itu syarat, bukan kebetulan: controller menimpakan serangan DI
-- ATAS pose jalan/lari, dan gerakan yang menyebut ketiga belas sendi akan
-- menghentikan langkah kaki setiap kali pemain menyerang.
table.insert(cases, {
	name = "gerakan tangan tidak ikut mengunci kaki",
	run = function()
		for _, move in { "arc_light", "arc_heavy", "throw", "support", "shoot", "spin" } do
			local pose = Poses.attack(move, 0.5)
			assert(
				pose.LeftKnee == nil and pose.RightKnee == nil,
				string.format("'%s' ikut menulis lutut", move)
			)
		end
	end,
})

-- Lompat dan dorong justru HARUS memakai kaki: tenaganya memang dari sana.
table.insert(cases, {
	name = "lompat dan dorong memakai kaki",
	run = function()
		for _, move in { "leap", "push" } do
			local pose = Poses.attack(move, 0.3)
			assert(pose.LeftKnee ~= nil, string.format("'%s' tidak memakai lutut", move))
			assert(pose.Root ~= nil, string.format("'%s' tidak memakai Root", move))
		end
	end,
})

-- --------------------------------------------------------------------------
-- Awal dan akhir
-- --------------------------------------------------------------------------

table.insert(cases, {
	name = "tiap gerakan mulai dari diam",
	run = function()
		for _, move in Poses.MOVES do
			local pose = Poses.attack(move, 0)
			for name, value in pose do
				for index = 1, 3 do
					assert(
						math.abs(value[index]) < 1.6,
						string.format(
							"'%s' sudah bersudut besar di t=0: %s %d = %.2f",
							move,
							name,
							index,
							value[index]
						)
					)
				end
			end
		end
	end,
})

-- Gerakan yang memakai Root WAJIB mengembalikannya: Root menggerakkan seluruh
-- badan, dan sisa sudut di sana membuat karakter berdiri menyerong atau
-- tertanam di lantai sampai peredam di controller menariknya balik.
table.insert(cases, {
	name = "gerakan yang memutar atau menaikkan badan mengembalikannya",
	run = function()
		-- Daftarnya dulu lima gerakan yang diketik tangan, dan tiga gerakan
		-- baru yang memakai Root tidak masuk karena tidak ada yang ingat
		-- menambahkannya. Sekarang seluruh Poses.MOVES diperiksa: gerakan yang
		-- tidak memakai Root dilewati sendiri oleh pemeriksaan nil di bawah.
		for _, move in Poses.MOVES do
			local pose = Poses.attack(move, 1)
			local root = pose.Root
			if root ~= nil then
				-- Putaran penuh boleh berakhir di kelipatan 2*pi: itu sudut
				-- yang sama dengan nol.
				local turn = math.abs(root[2] % (math.pi * 2))
				local full = math.min(turn, math.pi * 2 - turn)
				assert(full < 0.2, string.format("'%s' berakhir terputar %.2f rad", move, full))
				assert(
					math.abs(root[5]) < 0.12,
					string.format("'%s' berakhir %.2f stud dari lantai", move, root[5])
				)
			end
		end
	end,
})

table.insert(cases, {
	name = "t di luar 0..1 dijepit, bukan diteruskan",
	run = function()
		for _, move in Poses.MOVES do
			local before = Poses.attack(move, -5)
			local atZero = Poses.attack(move, 0)
			for name, value in atZero do
				for index = 1, 6 do
					assert(
						math.abs(before[name][index] - value[index]) < 1e-9,
						string.format("'%s' tidak menjepit t negatif", move)
					)
				end
			end
		end
	end,
})

table.insert(cases, {
	name = "nama lama masih diterima",
	run = function()
		assert(Poses.attackDuration("ranged") == Poses.ATTACK_DURATION.shoot)
		assert(Poses.attackDuration("melee") == Poses.ATTACK_DURATION.arc_light)
		assert(Poses.attackDuration("entah apa") == Poses.ATTACK_DURATION.arc_light)
		assert(next(Poses.attack("melee", 0.5)) ~= nil)
	end,
})

return cases
