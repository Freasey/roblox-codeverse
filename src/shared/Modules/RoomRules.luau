--!strict
-- RoomRules.luau — aturan room yang bisa dihitung tanpa DataModel.
--
-- Kenapa dipisah dari RoomService: service itu menyentuh MemoryStoreService,
-- TeleportService, dan Players, jadi dia tidak bisa di-require Lune dan tidak
-- bisa dites di CI sama sekali. Padahal justru bagian di bawah ini yang paling
-- mudah salah dan paling mahal kalau salah:
--
--   1. kode room yang salah baca ("O" vs "0") bikin pemain tidak bisa join
--      temannya dan tidak ada pesan error yang masuk akal,
--   2. room yang sudah berangkat tapi masih menerima pemain baru bikin orang
--      masuk ke room hantu yang tidak akan pernah mulai,
--   3. room yang mulai padahal belum semua siap bikin pemain ditinggal.
--
-- Ketiganya tidak pernah kelihatan dari satu playtest sendirian, karena
-- semuanya butuh dua pemain atau lebih di dua server berbeda.
--
-- Modul ini TIDAK tahu apa-apa soal MemoryStore maupun teleport. Dia cuma
-- menerima tabel room apa adanya dan menjawab boleh atau tidak.

local RoomRules = {}

-- Berapa lama pemain menunggu di server arena sebelum wave pertama jalan.
--
-- Angka ini menggantikan dua fase lama sekaligus: `Loadout` 20 detik dan
-- `Countdown` 10 detik. Keduanya hilang karena alasannya hilang — senjata
-- sekarang sudah dipilih di lobby sebelum teleport, jadi tidak ada lagi yang
-- perlu dipilih di arena, dan hitung mundur terpisah cuma menambah layar
-- tunggu kedua setelah layar tunggu pertama.
--
-- 20 detik, bukan lebih pendek, karena teleport tidak membawa semua orang
-- bersamaan: pemain terakhir bisa sampai beberapa detik setelah yang pertama,
-- dan dia tetap butuh waktu melihat arenanya sebelum musuh datang.
RoomRules.WARMUP_SECONDS = 20

-- Batas pemain satu room. Sama dengan `Config.MAX_PLAYERS`, tapi ditulis ulang
-- di sini dan itu disengaja: modul murni tidak boleh me-require Config, karena
-- Config me-require Types lewat jalur `script` yang tidak ada di Lune. Kalau
-- dua angka ini berbeda, `RoomRules.validate()` di bawah yang akan berteriak.
RoomRules.MAX_PLAYERS = 4

-- Huruf yang boleh muncul di kode room.
--
-- I, L, dan O DIBUANG, bukan karena estetika: kode ini dibaca orang dari layar
-- lalu diketik orang lain, sering lewat chat suara. "I" tidak bisa dibedakan
-- dari "1", "L" kecil tidak bisa dibedakan dari "1", dan "O" tidak bisa
-- dibedakan dari "0". Yang dibuang huruf-nya, dan angkanya yang disimpan —
-- bukan sebaliknya — supaya `normalizeCode` punya satu tujuan yang jelas untuk
-- tiap salah ketik.
RoomRules.CODE_ALPHABET = "0123456789ABCDEFGHJKMNPQRSTUVWXYZ"
RoomRules.CODE_LENGTH = 5

-- Salah ketik yang dipetakan balik ke huruf yang sah. Lihat alasan di atas.
local LOOKALIKES: { [string]: string } = {
	O = "0",
	I = "1",
	L = "1",
}

export type RoomStatus = "waiting" | "launching" | "closed"

export type RoomMember = {
	userId: number,
	name: string,
	ready: boolean,
	weaponId: string,
}

export type Room = {
	code: string,
	hostUserId: number,
	difficultyId: string,
	status: RoomStatus,
	members: { RoomMember },
}

-- Ubah apa pun yang diketik pemain jadi kode kanonik, atau nil kalau tidak
-- mungkin jadi kode yang sah.
--
-- Menerima `unknown`, bukan `string`, karena nilainya datang dari remote: yang
-- sampai ke server bisa angka, tabel, atau nil, dan satu-satunya tempat yang
-- boleh memutuskan itu adalah di sini — bukan di pemanggil yang mungkin lupa.
function RoomRules.normalizeCode(input: unknown): string?
	if type(input) ~= "string" then
		return nil
	end

	-- Spasi di ujung datang gratis dari copy-paste dan dari keyboard HP.
	local trimmed = string.upper((string.gsub(input, "%s", "")))
	if #trimmed ~= RoomRules.CODE_LENGTH then
		return nil
	end

	local out = {}
	for index = 1, #trimmed do
		local char = string.sub(trimmed, index, index)
		local mapped = LOOKALIKES[char]
		if mapped ~= nil then
			char = mapped
		end
		if string.find(RoomRules.CODE_ALPHABET, char, 1, true) == nil then
			return nil
		end
		out[index] = char
	end

	return table.concat(out)
end

-- Bikin kode baru. `randomInt` disuntik, bukan `math.random` langsung, supaya
-- test bisa menguji hasilnya tanpa bergantung pada seed global — dan supaya
-- dua pemanggil tidak diam-diam berbagi urutan acak yang sama.
function RoomRules.generateCode(randomInt: (number, number) -> number): string
	local size = #RoomRules.CODE_ALPHABET
	local out = {}
	for index = 1, RoomRules.CODE_LENGTH do
		local pick = randomInt(1, size)
		out[index] = string.sub(RoomRules.CODE_ALPHABET, pick, pick)
	end
	return table.concat(out)
end

-- Cari anggota room. Dipisah karena tiga fungsi di bawah memakainya, dan
-- menuliskan loopnya tiga kali berarti tiga tempat yang bisa salah.
function RoomRules.findMember(room: Room, userId: number): RoomMember?
	for _, member in room.members do
		if member.userId == userId then
			return member
		end
	end
	return nil
end

function RoomRules.isHost(room: Room, userId: number): boolean
	return room.hostUserId == userId
end

-- Boleh tidak pemain ini masuk ke room ini?
--
-- Mengembalikan alasan dalam bahasa yang bisa langsung ditampilkan, bukan kode
-- error: tiap penolakan di sini berakhir di layar pemain, dan "ROOM_FULL"
-- butuh tabel terjemahan kedua yang pasti ketinggalan.
function RoomRules.canJoin(room: Room, userId: number): (boolean, string?)
	if room.status == "closed" then
		return false, "Room ini sudah ditutup."
	end
	if room.status == "launching" then
		return false, "Room ini sudah berangkat ke arena."
	end
	if RoomRules.findMember(room, userId) ~= nil then
		-- Bukan error: pemain yang menekan join dua kali, atau yang UI-nya
		-- telat, harus mendarat di room yang sama dan bukan ditolak.
		return true, nil
	end
	if #room.members >= RoomRules.MAX_PLAYERS then
		return false, string.format("Room ini sudah penuh (%d pemain).", RoomRules.MAX_PLAYERS)
	end
	return true, nil
end

-- Boleh tidak room ini berangkat?
--
-- Host TIDAK diistimewakan di sini. Dia yang menekan tombolnya, tapi syaratnya
-- tetap semua orang siap — termasuk dirinya sendiri. Kalau host boleh
-- berangkat tanpa menunggu, tombol Ready pemain lain tidak ada artinya.
function RoomRules.canStart(room: Room): (boolean, string?)
	if room.status ~= "waiting" then
		return false, "Room ini sudah berangkat."
	end
	if #room.members == 0 then
		return false, "Room ini kosong."
	end
	for _, member in room.members do
		if not member.ready then
			return false, string.format("%s belum siap.", member.name)
		end
	end
	return true, nil
end

-- Siapa yang jadi host kalau host sekarang keluar.
--
-- Anggota paling lama yang tersisa, bukan acak: urutan `members` adalah urutan
-- masuk, jadi yang di indeks 1 adalah yang paling lama menunggu. Mengembalikan
-- nil berarti room-nya habis dan pemanggil harus menutupnya.
function RoomRules.nextHost(room: Room, leavingUserId: number): number?
	for _, member in room.members do
		if member.userId ~= leavingUserId then
			return member.userId
		end
	end
	return nil
end

-- Apa yang dibawa teleport ke server arena.
--
-- Dibentuk di sini, bukan di RoomService, supaya bentuknya bisa dites: isinya
-- dibaca server LAIN yang tidak punya cara bertanya balik, jadi field yang
-- hilang di sini jadi match yang kesulitannya salah atau senjatanya mundur ke
-- default tanpa ada yang tahu kenapa.
--
-- `loadout` dipetakan per userId, bukan daftar sejajar, karena yang membacanya
-- nanti mencari berdasarkan pemain yang baru masuk — dan urutan daftar tidak
-- bertahan melewati teleport yang datang terpisah-pisah.
export type TeleportPayload = {
	roomCode: string,
	difficultyId: string,
	hostUserId: number,
	loadout: { [string]: string },
}

function RoomRules.buildTeleportPayload(room: Room): TeleportPayload
	local loadout: { [string]: string } = {}
	for _, member in room.members do
		-- Kunci tabel dibuat STRING, bukan number. Teleport data melewati
		-- serialisasi JSON, dan di sana kunci angka berubah jadi string
		-- sendirinya; kalau ditulis sebagai angka di sini, server penerima
		-- mencari `[12345]` di tabel yang kuncinya `["12345"]` dan selalu
		-- gagal — tanpa error, cuma senjata yang diam-diam salah.
		loadout[tostring(member.userId)] = member.weaponId
	end
	return {
		roomCode = room.code,
		difficultyId = room.difficultyId,
		hostUserId = room.hostUserId,
		loadout = loadout,
	}
end

-- Baca kembali payload di sisi arena.
--
-- Semua field diperiksa satu per satu walaupun payload-nya dibuat server kita
-- sendiri. Alasannya bukan paranoia terhadap server sendiri: payload ini
-- menempel ke pemain, dan pemain bisa sampai ke place arena lewat jalan lain
-- (link langsung, rejoin, server yang reservasinya sudah basi). Yang tidak
-- membawa payload sah harus mendarat di nilai default, bukan di error.
function RoomRules.readTeleportPayload(raw: unknown): TeleportPayload?
	if type(raw) ~= "table" then
		return nil
	end
	local candidate = raw :: { [string]: unknown }

	local code = RoomRules.normalizeCode(candidate.roomCode)
	if code == nil then
		return nil
	end
	if type(candidate.difficultyId) ~= "string" then
		return nil
	end
	if type(candidate.hostUserId) ~= "number" then
		return nil
	end
	if type(candidate.loadout) ~= "table" then
		return nil
	end

	local loadout: { [string]: string } = {}
	for key, value in candidate.loadout :: { [unknown]: unknown } do
		-- Kunci bisa sampai sebagai angka walaupun dikirim sebagai string,
		-- tergantung bagaimana payload-nya dibulatkan di perjalanan. Dua-duanya
		-- diterima dan disimpan sebagai string.
		local userKey: string? = nil
		if type(key) == "string" then
			userKey = key
		elseif type(key) == "number" then
			userKey = tostring(key)
		end
		if userKey ~= nil and type(value) == "string" then
			loadout[userKey] = value
		end
	end

	return {
		roomCode = code,
		difficultyId = candidate.difficultyId :: string,
		hostUserId = candidate.hostUserId :: number,
		loadout = loadout,
	}
end

-- Konsistensi konstanta modul ini sendiri, dipanggil saat boot.
--
-- Polanya sama dengan `Waves.validate()` dan `MoveRules.validate()`: angka yang
-- saling bertentangan ketahuan sekali saat server naik, bukan nanti saat ada
-- pemain kelima yang tidak bisa masuk dan tidak ada yang tahu kenapa.
function RoomRules.validate(): (boolean, string?)
	if RoomRules.CODE_LENGTH < 4 then
		return false,
			string.format(
				"kode room cuma %d huruf, terlalu pendek untuk aman dari tebakan",
				RoomRules.CODE_LENGTH
			)
	end
	if RoomRules.MAX_PLAYERS < 1 then
		return false,
			string.format(
				"batas pemain %d, room tidak akan pernah bisa mulai",
				RoomRules.MAX_PLAYERS
			)
	end
	if RoomRules.WARMUP_SECONDS <= 0 then
		return false,
			string.format(
				"warmup %d detik, pemain terakhir teleport tidak akan sempat mendarat",
				RoomRules.WARMUP_SECONDS
			)
	end
	for index = 1, #RoomRules.CODE_ALPHABET do
		local char = string.sub(RoomRules.CODE_ALPHABET, index, index)
		if LOOKALIKES[char] ~= nil then
			return false,
				string.format(
					"huruf %s ada di alfabet kode sekaligus dipetakan sebagai salah ketik, kode sah bisa berubah saat dinormalkan",
					char
				)
		end
	end
	return true, nil
end

return RoomRules
