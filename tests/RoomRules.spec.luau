-- RoomRules.spec.luau — aturan room, kode, dan muatan teleport.
--
-- Yang paling banyak diuji di sini bukan logika room melainkan `normalizeCode`
-- dan `readTeleportPayload`, dan itu disengaja: keduanya satu-satunya pintu
-- tempat data dari LUAR masuk. Kode datang dari keyboard pemain, payload datang
-- dari server lain lewat teleport. Sisanya cuma menghitung tabel yang kita
-- bentuk sendiri.

local RoomRules = require("../src/shared/Modules/RoomRules")

type Case = { name: string, run: () -> () }

-- Pembuat room untuk test. Default-nya room sehat berisi satu host yang siap,
-- jadi tiap test cuma perlu menyebut apa yang BEDA dari keadaan sehat.
local function makeRoom(overrides: { [string]: any }?): RoomRules.Room
	local room: RoomRules.Room = {
		code = "AB2CD",
		hostUserId = 1,
		difficultyId = "normal",
		status = "waiting",
		members = {
			{ userId = 1, name = "Host", ready = true, weaponId = "weapon_starter" },
		},
	}
	if overrides ~= nil then
		for key, value in overrides do
			(room :: any)[key] = value
		end
	end
	return room
end

local function member(
	userId: number,
	name: string,
	ready: boolean,
	weaponId: string?
): RoomRules.RoomMember
	return {
		userId = userId,
		name = name,
		ready = ready,
		weaponId = weaponId or "weapon_starter",
	}
end

-- RNG palsu yang mengembalikan urutan angka yang sudah ditentukan. Dipakai
-- supaya hasil `generateCode` bisa diperiksa persis, bukan cuma "panjangnya 5".
local function fixedRandom(sequence: { number }): (number, number) -> number
	local position = 0
	return function(_min: number, _max: number): number
		position += 1
		return sequence[((position - 1) % #sequence) + 1]
	end
end

local cases: { Case } = {
	-- ---------------------------------------------------------------- kode
	{
		name = "kode yang sudah benar lewat apa adanya",
		run = function()
			local result = RoomRules.normalizeCode("AB2CD")
			assert(result == "AB2CD", "kode sah berubah jadi " .. tostring(result))
		end,
	},
	{
		name = "huruf kecil dinaikkan jadi kapital",
		run = function()
			assert(RoomRules.normalizeCode("ab2cd") == "AB2CD", "huruf kecil tidak dinaikkan")
		end,
	},
	{
		name = "O dibaca sebagai nol, I dan L dibaca sebagai satu",
		run = function()
			-- Inti dari seluruh alfabet pilihan itu ada di baris ini: tiga
			-- salah baca yang paling sering terjadi saat kode dibacakan lewat
			-- suara harus mendarat di kode yang sama.
			assert(RoomRules.normalizeCode("O234O") == "02340", "O tidak dipetakan ke 0")
			assert(RoomRules.normalizeCode("I234I") == "12341", "I tidak dipetakan ke 1")
			assert(RoomRules.normalizeCode("l234l") == "12341", "l tidak dipetakan ke 1")
		end,
	},
	{
		name = "spasi di mana pun dibuang",
		run = function()
			assert(RoomRules.normalizeCode("  AB2CD  ") == "AB2CD", "spasi ujung tidak dibuang")
			assert(RoomRules.normalizeCode("AB 2C D") == "AB2CD", "spasi tengah tidak dibuang")
			assert(RoomRules.normalizeCode("\tAB2CD\n") == "AB2CD", "tab dan newline tidak dibuang")
		end,
	},
	{
		name = "panjang yang salah ditolak",
		run = function()
			assert(RoomRules.normalizeCode("AB2C") == nil, "kode kependekan diterima")
			assert(RoomRules.normalizeCode("AB2CDE") == nil, "kode kepanjangan diterima")
			assert(RoomRules.normalizeCode("") == nil, "string kosong diterima")
		end,
	},
	{
		name = "bukan string ditolak tanpa error",
		run = function()
			-- Nilainya datang dari remote, jadi yang sampai ke sini bisa apa
			-- saja. Yang penting bukan hasilnya nil, melainkan tidak melempar.
			assert(RoomRules.normalizeCode(nil) == nil, "nil diterima")
			assert(RoomRules.normalizeCode(12345) == nil, "angka diterima")
			assert(RoomRules.normalizeCode(true) == nil, "boolean diterima")
			assert(RoomRules.normalizeCode({}) == nil, "tabel diterima")
		end,
	},
	{
		name = "huruf di luar alfabet ditolak",
		run = function()
			assert(RoomRules.normalizeCode("AB-CD") == nil, "tanda hubung diterima")
			assert(RoomRules.normalizeCode("AB@CD") == nil, "simbol diterima")
		end,
	},
	{
		name = "menormalkan dua kali hasilnya sama",
		run = function()
			-- Kalau ini gagal, kode yang disimpan di MemoryStore bisa berbeda
			-- dari kode yang dicari saat join, dan room-nya jadi tidak pernah
			-- ketemu walaupun ada.
			local once = RoomRules.normalizeCode("oI2lO")
			assert(once ~= nil, "kode gagal dinormalkan")
			local twice = RoomRules.normalizeCode(once :: string)
			assert(
				twice == once,
				string.format("tidak stabil: %s lalu %s", tostring(once), tostring(twice))
			)
		end,
	},

	-- ------------------------------------------------------- pembuatan kode
	{
		name = "kode baru panjangnya benar dan hurufnya sah",
		run = function()
			local code = RoomRules.generateCode(function(min: number, max: number)
				return math.random(min, max)
			end)
			assert(#code == RoomRules.CODE_LENGTH, "panjang kode " .. #code)
			for index = 1, #code do
				local char = string.sub(code, index, index)
				assert(
					string.find(RoomRules.CODE_ALPHABET, char, 1, true) ~= nil,
					"huruf di luar alfabet: " .. char
				)
			end
		end,
	},
	{
		name = "kode baru deterministik untuk rng yang sama",
		run = function()
			local first = RoomRules.generateCode(fixedRandom({ 1, 2, 3, 4, 5 }))
			local second = RoomRules.generateCode(fixedRandom({ 1, 2, 3, 4, 5 }))
			assert(first == second, string.format("%s vs %s", first, second))
			assert(
				first == string.sub(RoomRules.CODE_ALPHABET, 1, 5),
				"indeks rng tidak dipakai apa adanya"
			)
		end,
	},
	{
		name = "kode buatan sendiri selalu lolos normalisasi tanpa berubah",
		run = function()
			-- Invarian yang mengikat dua fungsi itu: kalau alfabetnya suatu
			-- saat memuat huruf yang juga ada di tabel salah ketik, kode yang
			-- kita buat sendiri akan berubah saat dibaca balik, dan room-nya
			-- hilang. `validate()` menjaga hal yang sama dari sisi konstanta;
			-- ini menjaganya dari sisi hasil.
			local rng = fixedRandom({ 1, 7, 11, 20, 33 })
			for _ = 1, 50 do
				local code = RoomRules.generateCode(rng)
				assert(
					RoomRules.normalizeCode(code) == code,
					string.format("kode %s berubah saat dinormalkan", code)
				)
			end
		end,
	},

	-- ------------------------------------------------------------- anggota
	{
		name = "anggota ditemukan dan yang bukan anggota tidak",
		run = function()
			local room = makeRoom()
			local found = RoomRules.findMember(room, 1)
			assert(found ~= nil and found.name == "Host", "host tidak ditemukan")
			assert(RoomRules.findMember(room, 99) == nil, "orang asing ditemukan")
		end,
	},
	{
		name = "host dikenali",
		run = function()
			local room = makeRoom()
			assert(RoomRules.isHost(room, 1), "host tidak dikenali")
			assert(not RoomRules.isHost(room, 2), "bukan host dianggap host")
		end,
	},

	-- ---------------------------------------------------------------- join
	{
		name = "room kosong dan room setengah penuh boleh dimasuki",
		run = function()
			local ok = RoomRules.canJoin(makeRoom(), 2)
			assert(ok, "room dengan satu orang menolak pemain kedua")
		end,
	},
	{
		name = "room penuh menolak orang baru",
		run = function()
			local members = {}
			for index = 1, RoomRules.MAX_PLAYERS do
				table.insert(members, member(index, "P" .. index, true))
			end
			local ok, reason = RoomRules.canJoin(makeRoom({ members = members }), 999)
			assert(not ok, "room penuh menerima pemain tambahan")
			assert(
				reason ~= nil and string.find(reason :: string, "penuh") ~= nil,
				"alasan tidak menyebut penuh"
			)
		end,
	},
	{
		name = "anggota lama tetap boleh masuk walaupun room penuh",
		run = function()
			-- Kasus nyatanya: pemain menekan Join dua kali, atau UI-nya telat
			-- dan mengirim ulang. Menolaknya berarti dia terlempar keluar dari
			-- room yang sudah dia masuki.
			local members = {}
			for index = 1, RoomRules.MAX_PLAYERS do
				table.insert(members, member(index, "P" .. index, true))
			end
			local ok = RoomRules.canJoin(makeRoom({ members = members }), 2)
			assert(ok, "anggota yang sudah di dalam ditolak karena room penuh")
		end,
	},
	{
		name = "room yang sudah berangkat atau ditutup menolak",
		run = function()
			local launching, launchReason = RoomRules.canJoin(makeRoom({ status = "launching" }), 2)
			assert(not launching, "room yang sudah berangkat menerima pemain")
			assert(launchReason ~= nil, "penolakan tanpa alasan")

			local closed = RoomRules.canJoin(makeRoom({ status = "closed" }), 2)
			assert(not closed, "room tertutup menerima pemain")
		end,
	},

	-- --------------------------------------------------------------- mulai
	{
		name = "semua siap boleh berangkat",
		run = function()
			local room = makeRoom({
				members = { member(1, "Host", true), member(2, "Teman", true) },
			})
			local ok, reason = RoomRules.canStart(room)
			assert(ok, "room yang semuanya siap ditolak: " .. tostring(reason))
		end,
	},
	{
		name = "satu orang belum siap menahan keberangkatan, dan namanya disebut",
		run = function()
			local room = makeRoom({
				members = { member(1, "Host", true), member(2, "Lambat", false) },
			})
			local ok, reason = RoomRules.canStart(room)
			assert(not ok, "room berangkat padahal ada yang belum siap")
			assert(
				reason ~= nil and string.find(reason :: string, "Lambat") ~= nil,
				"alasan tidak menyebut siapa: " .. tostring(reason)
			)
		end,
	},
	{
		name = "host yang belum siap juga menahan",
		run = function()
			-- Host menekan tombol berangkat, tapi dia tetap harus Ready. Kalau
			-- tidak, tombol Ready pemain lain tidak ada artinya.
			local room = makeRoom({
				members = { member(1, "Host", false), member(2, "Teman", true) },
			})
			local ok = RoomRules.canStart(room)
			assert(not ok, "host berangkat tanpa menyiapkan dirinya sendiri")
		end,
	},
	{
		name = "room kosong tidak berangkat",
		run = function()
			local ok = RoomRules.canStart(makeRoom({ members = {} }))
			assert(not ok, "room kosong berangkat")
		end,
	},
	{
		name = "room yang sudah berangkat tidak berangkat dua kali",
		run = function()
			local ok = RoomRules.canStart(makeRoom({ status = "launching" }))
			assert(not ok, "room berangkat dua kali")
		end,
	},

	-- ----------------------------------------------------------- host baru
	{
		name = "host berikutnya adalah anggota yang paling lama menunggu",
		run = function()
			local room = makeRoom({
				members = {
					member(1, "Host", true),
					member(2, "Kedua", true),
					member(3, "Ketiga", true),
				},
			})
			assert(RoomRules.nextHost(room, 1) == 2, "host baru bukan anggota terlama")
		end,
	},
	{
		name = "tidak ada host berikutnya kalau tinggal dia sendiri",
		run = function()
			assert(RoomRules.nextHost(makeRoom(), 1) == nil, "room kosong masih punya host")
		end,
	},

	-- -------------------------------------------------------- muatan teleport
	{
		name = "muatan teleport memakai kunci string",
		run = function()
			-- Ini bukan selera penulisan. Teleport data melewati JSON, dan di
			-- sana kunci angka berubah jadi string sendirinya. Kalau kita
			-- menulisnya sebagai angka, sisi penerima mencari kunci yang tidak
			-- pernah ada dan semua orang mendapat senjata default.
			local room = makeRoom({
				members = { member(1, "Host", true, "weapon_ranged") },
			})
			local payload = RoomRules.buildTeleportPayload(room)
			assert(payload.loadout["1"] == "weapon_ranged", "kunci string tidak ada")
			assert((payload.loadout :: any)[1] == nil, "kunci angka ikut tertulis")
		end,
	},
	{
		name = "muatan teleport bolak-balik tanpa kehilangan apa pun",
		run = function()
			local room = makeRoom({
				code = "XY9ZW",
				difficultyId = "hard",
				hostUserId = 7,
				members = {
					member(7, "Host", true, "weapon_boss_a"),
					member(8, "Teman", true, "weapon_ranged"),
				},
			})
			local payload = RoomRules.buildTeleportPayload(room)
			local back = RoomRules.readTeleportPayload(payload)
			assert(back ~= nil, "muatan sendiri ditolak saat dibaca balik")
			local read = back :: RoomRules.TeleportPayload
			assert(read.roomCode == "XY9ZW", "kode berubah")
			assert(read.difficultyId == "hard", "kesulitan berubah")
			assert(read.hostUserId == 7, "host berubah")
			assert(read.loadout["7"] == "weapon_boss_a", "senjata host berubah")
			assert(read.loadout["8"] == "weapon_ranged", "senjata teman berubah")
		end,
	},
	{
		name = "muatan dengan kunci angka tetap terbaca",
		run = function()
			-- Jalur yang ini bukan karangan: bentuk tabel yang sampai setelah
			-- teleport tidak dijamin sama persis dengan yang dikirim.
			local back = RoomRules.readTeleportPayload({
				roomCode = "AB2CD",
				difficultyId = "normal",
				hostUserId = 1,
				loadout = { [1] = "weapon_ranged" },
			})
			assert(back ~= nil, "muatan dengan kunci angka ditolak")
			assert(
				(back :: RoomRules.TeleportPayload).loadout["1"] == "weapon_ranged",
				"kunci angka tidak dipetakan"
			)
		end,
	},
	{
		name = "muatan yang tidak masuk akal ditolak, bukan dibiarkan separuh",
		run = function()
			assert(RoomRules.readTeleportPayload(nil) == nil, "nil diterima")
			assert(RoomRules.readTeleportPayload("AB2CD") == nil, "string diterima")
			assert(RoomRules.readTeleportPayload(42) == nil, "angka diterima")
			assert(RoomRules.readTeleportPayload({}) == nil, "tabel kosong diterima")
			assert(RoomRules.readTeleportPayload({
				roomCode = "AB2CD",
				difficultyId = "normal",
				hostUserId = 1,
			}) == nil, "muatan tanpa loadout diterima")
			assert(RoomRules.readTeleportPayload({
				roomCode = "bukan kode",
				difficultyId = "normal",
				hostUserId = 1,
				loadout = {},
			}) == nil, "muatan dengan kode rusak diterima")
		end,
	},
	{
		name = "isi loadout yang bukan string dibuang, sisanya tetap terbaca",
		run = function()
			local back = RoomRules.readTeleportPayload({
				roomCode = "AB2CD",
				difficultyId = "normal",
				hostUserId = 1,
				loadout = { ["1"] = "weapon_ranged", ["2"] = 123, ["3"] = {} },
			})
			assert(back ~= nil, "muatan ditolak padahal sebagian isinya sah")
			local read = back :: RoomRules.TeleportPayload
			assert(read.loadout["1"] == "weapon_ranged", "entri sah ikut terbuang")
			assert(read.loadout["2"] == nil, "angka diterima sebagai senjata")
			assert(read.loadout["3"] == nil, "tabel diterima sebagai senjata")
		end,
	},

	-- ------------------------------------------------------------ konstanta
	{
		name = "konstanta modul ini konsisten",
		run = function()
			local ok, err = RoomRules.validate()
			assert(ok, tostring(err))
		end,
	},
	{
		name = "warmup cukup panjang untuk pemain teleport terakhir",
		run = function()
			assert(
				RoomRules.WARMUP_SECONDS >= 10,
				string.format("warmup cuma %d detik", RoomRules.WARMUP_SECONDS)
			)
		end,
	},
}

return cases
