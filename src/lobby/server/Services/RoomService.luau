--!strict
-- RoomService.luau — room, kode, dan keberangkatan ke server arena.
--
-- Letak file ini di `src/lobby/server/Services/`, bukan di `src/servercommon/`,
-- dan itu disengaja: dia CUMA ada di place lobby. Service yang dipakai kedua
-- place tinggal di folder `Common` di sebelahnya, jadi yang dituju di bawah
-- `script.Parent.Parent.Common`.
--
-- --------------------------------------------------------------------------
-- Kenapa MemoryStore, dan apa yang sebenarnya disimpan
-- --------------------------------------------------------------------------
--
-- Masalah dasarnya begini: pemain yang membuat room dan pemain yang ingin ikut
-- room itu BELUM TENTU berada di server lobby yang sama. Roblox menyebar
-- pemain ke server mana pun yang ada tempatnya, dan dua server Roblox tidak
-- berbagi memori apa pun. Jadi tabel Lua di server A tidak akan pernah bisa
-- dilihat server B.
--
-- Yang dipakai di sini: room TIDAK dimiliki server mana pun. Dia cuma catatan
-- di MemoryStore, dan setiap server lobby boleh membacanya dan mengubahnya.
-- Server tempat pemain duduk jadi tidak penting sama sekali -- yang penting
-- cuma kode room yang dia pegang. Itu juga yang membuat host boleh keluar:
-- room-nya tidak ikut mati bersama server-nya.
--
-- Setiap perubahan lewat `UpdateAsync`, bukan `SetAsync`, dan itu syarat
-- keselamatan bukan gaya: dua pemain di dua server bisa menekan Ready pada
-- detik yang sama, dan `SetAsync` akan membuat yang belakangan menimpa yang
-- duluan -- satu orang terlihat belum siap padahal sudah. `UpdateAsync`
-- membaca-ubah-tulis secara atomik dan mengulang sendiri kalau bentrok.
--
-- --------------------------------------------------------------------------
-- Kenapa ada loop polling
-- --------------------------------------------------------------------------
--
-- MemoryStore tidak bisa memberi tahu kita kalau isinya berubah. Jadi server
-- ini membaca ulang room yang sedang ditempati pemainnya sekali per detik,
-- lalu mengirim snapshot-nya ke mereka. Satu detik cukup untuk layar menunggu
-- dan jauh di bawah kuota baca MemoryStore, karena yang dibaca cuma room yang
-- benar-benar ada penghuninya di server INI -- paling banyak beberapa kunci,
-- bukan seluruh daftar room.
--
-- Loop yang sama juga yang MEMBERANGKATKAN. Begitu dia melihat status room
-- berubah jadi `launching`, dia menteleport anggota room itu yang ada di
-- server ini. Jadi siapa pun yang menekan tombol berangkat, semua orang ikut
-- berangkat -- termasuk yang duduk di server lobby yang lain.

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Difficulties = require(Shared.Modules.Difficulties)
local ProgressionRules = require(Shared.Modules.ProgressionRules)
local RateLimit = require(Shared.Modules.RateLimit)
local Remotes = require(Shared.Remotes)
local RoomRules = require(Shared.Modules.RoomRules)
local Weapons = require(Shared.Modules.Weapons)

local PlayerDataService = require(script.Parent.Parent.Common.PlayerDataService)

local RoomService = {}

-- Bentuk yang BENAR-BENAR disimpan: room apa adanya plus kode akses server
-- yang sudah dipesan. `accessCode` sengaja tidak ada di `RoomRules.Room`,
-- karena modul murni itu tidak boleh tahu apa pun soal teleport.
type StoredRoom = RoomRules.Room & { accessCode: string?, createdAt: number }

-- SortedMap, bukan HashMap, dan itu syarat bukan selera: HashMap tidak bisa
-- DIDAFTAR. Dia cuma menjawab "apa isi kunci ini", yang cukup selama room
-- dicari lewat kode yang diketik pemain -- dan tidak cukup sama sekali begitu
-- room harus muncul sebagai daftar yang bisa dipilih.
--
-- SortedMap punya `GetRangeAsync`, yang mengembalikan sekumpulan entri
-- sekaligus. Itu satu-satunya cara membaca room milik SERVER LAIN tanpa lebih
-- dulu tahu kuncinya.
local map = MemoryStoreService:GetSortedMap(Config.ROOM_STORE_NAME)

-- Berapa banyak room yang dibaca sekali ambil untuk ditampilkan.
--
-- 60, bukan semuanya: daftar yang lebih panjang dari ini tidak akan dibaca
-- siapa pun sampai bawah, sementara tiap entri tambahan adalah muatan yang
-- dikirim ke tiap client yang membuka daftar.
local LIST_LIMIT = 60

-- Room yang sedang ditempati pemain di server INI. Kunci UserId, isi kode.
local membership: { [number]: string } = {}

-- Snapshot terakhir yang sudah dikirim ke tiap pemain, dipakai supaya kita
-- tidak mengirim ulang payload yang sama 60 kali semenit.
local lastSent: { [number]: string } = {}

local started = false
local poller: thread? = nil

local limiter = RateLimit.newRegistry({
	CreateRoom = 2,
	JoinRoom = 2,
	-- Lebih ketat dari yang lain: tiap panggilan jadi satu `GetRangeAsync` ke
	-- MemoryStore, dan tombol Refresh adalah tombol yang paling mudah ditekan
	-- berkali-kali tanpa sadar.
	ListRooms = 1,
	LeaveRoom = 2,
	SetRoomReady = 2,
	SetRoomLoadout = 2,
	StartRoom = 2,
}, 2)

local random = Random.new()

local function reject(player: Player, action: string, reason: string)
	Remotes.Events.ActionResult:FireClient(player, {
		action = action,
		ok = false,
		reason = reason,
	})
end

-- --------------------------------------------------------------------------
-- MemoryStore
-- --------------------------------------------------------------------------

-- Semua akses MemoryStore lewat dua fungsi ini, dan dua-duanya dibungkus
-- pcall. Alasannya bukan kerapian: MemoryStore adalah panggilan jaringan, dan
-- panggilan jaringan yang gagal di dalam handler remote akan melempar error
-- yang memutus handler itu di tengah jalan -- pemain melihat tombol yang tidak
-- melakukan apa pun, dan Output server penuh stack trace yang tidak menolong.
local function readRoom(code: string): StoredRoom?
	local ok, value = pcall(function()
		return map:GetAsync(code)
	end)
	if not ok then
		warn(string.format("[RoomService] gagal membaca room %s: %s", code, tostring(value)))
		return nil
	end
	if type(value) ~= "table" then
		return nil
	end
	return value :: StoredRoom
end

-- `transform` menerima room lama (atau nil) dan mengembalikan room baru, atau
-- nil untuk MEMBATALKAN tulisan.
--
-- Perhatikan: `transform` bisa dipanggil LEBIH DARI SEKALI kalau ada bentrok,
-- jadi dia tidak boleh punya efek samping apa pun -- tidak boleh mengirim
-- remote, tidak boleh print, tidak boleh mengubah variabel di luar dirinya.
local function updateRoom(code: string, transform: (StoredRoom?) -> StoredRoom?): StoredRoom?
	local ok, value = pcall(function()
		-- Transform SortedMap menerima DUA nilai (isi dan kunci urut) dan
		-- mengembalikan dua juga. Kunci urutnya `createdAt`, dikembalikan apa
		-- adanya supaya urutan daftar tidak berubah tiap kali ada orang
		-- menekan Siap -- daftar yang barisnya melompat-lompat sendiri jauh
		-- lebih sulit dipakai daripada daftar yang diam.
		-- Tipe baliknya dianotasi eksplisit. Tanpa itu Luau menyimpulkannya dari
		-- cabang `return nil` yang pertama, lalu menolak cabang kedua yang
		-- mengembalikan room.
		return map:UpdateAsync(code, function(old: any, oldSortKey: any): (any, any)
			local updated = transform(if type(old) == "table" then old :: StoredRoom else nil)
			if updated == nil then
				return nil, nil
			end
			return updated, updated.createdAt or oldSortKey
		end, Config.ROOM_TTL_SECONDS)
	end)
	if not ok then
		warn(string.format("[RoomService] gagal menulis room %s: %s", code, tostring(value)))
		return nil
	end
	if type(value) ~= "table" then
		return nil
	end
	return value :: StoredRoom
end

-- Baca sekumpulan room yang sedang menunggu, untuk ditampilkan sebagai daftar.
--
-- Yang dikirim balik `RoomSummary`, bukan room utuh: password dan susunan
-- anggota tidak pernah boleh sampai ke orang yang belum jadi anggotanya.
-- Pemisahannya ditegakkan `RoomRules.summarize`, dan ada unit test yang
-- menjaga fungsi itu tidak pernah menyalin seluruh room.
local function listRooms(): { RoomRules.RoomSummary }
	local ok, entries = pcall(function()
		return map:GetRangeAsync(Enum.SortDirection.Ascending, LIST_LIMIT)
	end)
	if not ok then
		warn(string.format("[RoomService] gagal membaca daftar room: %s", tostring(entries)))
		return {}
	end
	if type(entries) ~= "table" then
		return {}
	end

	local out: { RoomRules.RoomSummary } = {}
	for _, entry in entries :: { any } do
		local value = entry.value
		if type(value) == "table" then
			local room = value :: StoredRoom
			-- Room yang sudah penuh atau sudah berangkat disaring DI SINI,
			-- bukan di client: baris yang bisa diklik tapi pasti ditolak
			-- terbaca sebagai tombol rusak.
			if RoomRules.isListable(room) then
				table.insert(out, RoomRules.summarize(room))
			end
		end
	end
	return out
end

-- --------------------------------------------------------------------------
-- Pengiriman snapshot ke client
-- --------------------------------------------------------------------------

-- Sidik jari murah dari apa yang client akan lihat.
--
-- Bukan serialisasi, dan tidak perlu jadi serialisasi: tujuannya cuma menjawab
-- "apakah ini sama dengan yang barusan saya kirim". Field yang ikut adalah
-- field yang kelihatan di layar room -- kalau nanti ada yang ditambahkan ke
-- payload, dia harus ikut ke sini juga, kalau tidak perubahannya tidak akan
-- pernah terkirim.
local function fingerprint(room: StoredRoom): string
	local parts = {
		room.code,
		room.status,
		tostring(room.hostUserId),
		room.difficultyId,
	}
	for _, m in room.members do
		table.insert(parts, string.format("%d:%s:%s", m.userId, tostring(m.ready), m.weaponId))
	end
	return table.concat(parts, "|")
end

local function sendRoom(player: Player, room: StoredRoom?)
	-- `accessCode` TIDAK IKUT dikirim ke client, dan ini penting: siapa pun
	-- yang memegangnya bisa masuk ke server privat itu lewat
	-- `TeleportToPrivateServer` tanpa pernah ikut room-nya. Dia dibuang di
	-- sini, di satu-satunya pintu keluar menuju client.
	local payload: any = nil
	if room ~= nil then
		payload = {
			code = room.code,
			hostUserId = room.hostUserId,
			difficultyId = room.difficultyId,
			status = room.status,
			members = room.members,
			-- `locked`, bukan `password`. Anggota room pun tidak perlu tahu
			-- isinya -- yang dia perlu tahu cuma bahwa orang lain butuh
			-- password untuk ikut, supaya dia tahu harus membagikannya.
			locked = room.password ~= nil,
			warmupSeconds = RoomRules.WARMUP_SECONDS,
		}
	end

	-- Sidik jari murah supaya payload yang sama tidak dikirim berulang kali
	-- tiap detik. Bukan optimasi prematur: tanpa ini tiap pemain menerima satu
	-- paket per detik selama dia duduk di layar room, dan room yang ditunggu
	-- lima menit berarti 300 paket yang isinya persis sama.
	local stamp = if room == nil then "" else fingerprint(room)
	if lastSent[player.UserId] == stamp then
		return
	end
	lastSent[player.UserId] = stamp

	Remotes.Events.RoomState:FireClient(player, payload)
end

local function forget(userId: number)
	membership[userId] = nil
	lastSent[userId] = nil
end

-- Pesan yang dipakai dua tempat: saat host menekan Buat room, dan saat server
-- lobby menguji dirinya sendiri waktu boot.
--
-- Teksnya menyebut SEBABNYA, bukan cuma "gagal". `ReserveServer` praktis cuma
-- punya dua cara gagal di proyek ini, dan dua-duanya salah konfigurasi yang
-- tidak akan hilang dengan dicoba lagi:
--
--   1. ID arenanya salah -- tidak ada place dengan nomor itu;
--   2. place arenanya ADA tapi BUKAN bagian dari experience yang sama dengan
--      place lobby ini. `ReserveServer` cuma boleh memesan server untuk place
--      di universe-nya sendiri.
--
-- Yang kedua yang paling sering, dan paling tidak kelihatan: dua place yang
-- dibuat lewat "Create new game" dua kali terlihat sama rapi di Creator
-- Dashboard, tapi mereka dua experience yang berbeda dan tidak bisa saling
-- teleport.
local RESERVE_HINT = "Pastikan place arena berada di EXPERIENCE YANG SAMA dengan lobby "
	.. "(satu universe, bukan dua game terpisah), dan Config.ARENA_PLACE_ID benar."

-- Pesan satu baris untuk pemain. Dia tidak bisa memperbaiki apa pun, jadi yang
-- dia butuhkan cuma tahu ini bukan salahnya dan mencoba lagi tidak menolong.
local RESERVE_PLAYER_MESSAGE = "Server arena tidak bisa dipesan. Ini salah konfigurasi game, "
	.. "bukan koneksi kamu -- laporkan ke pembuatnya."

-- Pesan satu-satunya tempat `ReserveServer` dipanggil.
--
-- Mengembalikan kode akses, atau nil beserta pesan error mentahnya.
local function reserveArenaServer(): (string?, string)
	if Config.ARENA_PLACE_ID <= 0 then
		return nil, "Config.ARENA_PLACE_ID masih 0"
	end

	-- `ReserveServer` mengembalikan DUA nilai (kode akses dan id server
	-- privat); yang dipakai cuma yang pertama. Dibungkus pcall karena ini
	-- panggilan jaringan yang bisa gagal, dan gagalnya tidak boleh memutus
	-- pemanggilnya di tengah jalan.
	local ok, result = pcall(function()
		return TeleportService:ReserveServer(Config.ARENA_PLACE_ID)
	end)
	if not ok then
		return nil, tostring(result)
	end
	if type(result) ~= "string" or result == "" then
		return nil, "ReserveServer tidak mengembalikan kode akses"
	end
	return result, ""
end

-- --------------------------------------------------------------------------
-- Keberangkatan
-- --------------------------------------------------------------------------

local function launch(room: StoredRoom, players: { Player })
	if #players == 0 then
		return
	end

	local accessCode = room.accessCode
	if accessCode == nil or accessCode == "" then
		return
	end

	if Config.ARENA_PLACE_ID <= 0 then
		for _, player in players do
			reject(
				player,
				"StartRoom",
				"ID place arena belum diisi di Config. Hubungi pembuat game."
			)
		end
		return
	end

	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = accessCode
	options:SetTeleportData(RoomRules.buildTeleportPayload(room))

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.ARENA_PLACE_ID, players, options)
	end)
	if not ok then
		warn(string.format("[RoomService] teleport room %s gagal: %s", room.code, tostring(err)))
		for _, player in players do
			reject(player, "StartRoom", "Gagal masuk ke arena. Coba berangkat lagi.")
		end
		return
	end

	for _, player in players do
		print(
			string.format("[RoomService] %s berangkat ke arena (room %s)", player.Name, room.code)
		)
	end
end

-- --------------------------------------------------------------------------
-- Loop polling
-- --------------------------------------------------------------------------

local function pollOnce()
	-- Dikelompokkan dulu per kode supaya satu room yang berisi empat pemain di
	-- server ini cuma dibaca SEKALI, bukan empat kali.
	local byCode: { [string]: { Player } } = {}
	for _, player in Players:GetPlayers() do
		local code = membership[player.UserId]
		if code ~= nil then
			local bucket = byCode[code]
			if bucket == nil then
				bucket = {}
				byCode[code] = bucket
			end
			table.insert(bucket, player)
		end
	end

	for code, players in byCode do
		local room = readRoom(code)

		if room == nil then
			-- Room hilang: kadaluarsa, atau host menutupnya. Pemainnya
			-- dikembalikan ke layar awal dengan jujur, bukan dibiarkan
			-- menunggu room yang sudah tidak ada.
			for _, player in players do
				forget(player.UserId)
				sendRoom(player, nil)
				reject(player, "JoinRoom", "Room itu sudah tidak ada.")
			end
			continue
		end

		for _, player in players do
			sendRoom(player, room)
		end

		if room.status == "launching" then
			-- Anggota room yang ada di SERVER INI. Pemain yang kebetulan ada
			-- di sini tapi bukan anggota room itu tidak ikut -- tidak mungkin
			-- terjadi lewat `membership`, tapi memeriksanya gratis dan
			-- kesalahannya mahal.
			local going: { Player } = {}
			for _, player in players do
				if RoomRules.findMember(room, player.UserId) ~= nil then
					table.insert(going, player)
				end
				forget(player.UserId)
			end
			launch(room, going)
		end
	end
end

-- --------------------------------------------------------------------------
-- Aksi dari client
-- --------------------------------------------------------------------------

-- Senjata yang boleh dibawa pemain ini. Dibaca dari data SERVER, tidak pernah
-- dari apa pun yang dikirim client -- pintu yang sama dengan yang dipakai
-- CombatService saat menghitung damage nanti di arena.
local function allowedWeapon(player: Player, weaponId: string): boolean
	local data = PlayerDataService.get(player)
	if data == nil then
		return false
	end
	if Weapons[weaponId] == nil then
		return false
	end
	local owned = ProgressionRules.ownedWeapons(data, Weapons, Config.DEV_ALL_WEAPONS)
	return owned[weaponId] ~= nil
end

local function currentWeapon(player: Player): string
	local data = PlayerDataService.get(player)
	if data == nil then
		return "weapon_starter"
	end
	return data.equippedWeapon
end

local function newMember(player: Player): RoomRules.RoomMember
	return {
		userId = player.UserId,
		name = player.Name,
		ready = false,
		weaponId = currentWeapon(player),
	}
end

local function onCreateRoom(player: Player, rawDifficulty: unknown, rawPassword: unknown)
	if not RateLimit.check(limiter, player.UserId, "CreateRoom", os.clock()) then
		return
	end
	if membership[player.UserId] ~= nil then
		reject(player, "CreateRoom", "Kamu masih ada di room lain.")
		return
	end
	if type(rawDifficulty) ~= "string" or Difficulties[rawDifficulty] == nil then
		reject(player, "CreateRoom", "Tingkat kesulitan itu tidak dikenal.")
		return
	end

	local data = PlayerDataService.get(player)
	if data == nil then
		reject(player, "CreateRoom", "Data kamu belum selesai dimuat. Coba lagi sebentar.")
		return
	end
	if data.unlockedDifficulties[rawDifficulty] ~= true then
		reject(player, "CreateRoom", "Tingkat kesulitan itu belum terbuka.")
		return
	end

	-- Reservasi DULU, catatan room belakangan.
	--
	-- Urutannya mengikat. Kalau room ditulis lebih dulu lalu reservasinya
	-- gagal, yang tersisa adalah room yang terlihat sehat di layar semua orang
	-- tapi tidak akan pernah bisa berangkat -- dan tidak ada apa pun di layar
	-- yang menjelaskannya. Gagal di sini gagal sebelum ada yang melihatnya.
	if Config.ARENA_PLACE_ID <= 0 then
		reject(player, "CreateRoom", "ID place arena belum diisi di Config. Hubungi pembuat game.")
		return
	end

	local reservedCode, reserveErr = reserveArenaServer()
	if reservedCode == nil then
		warn(
			string.format(
				"[RoomService] gagal memesan server arena (place %d): %s. %s",
				Config.ARENA_PLACE_ID,
				reserveErr,
				RESERVE_HINT
			)
		)
		reject(player, "CreateRoom", RESERVE_PLAYER_MESSAGE)
		return
	end
	local accessCode: string = reservedCode

	-- Kode yang sudah dipakai room lain ditolak oleh `transform` yang
	-- mengembalikan nil, dan kita coba kode lain. Lima percobaan sudah jauh
	-- lebih dari cukup: alfabetnya 33 huruf dan panjangnya 5, jadi ruang
	-- kodenya puluhan juta sementara room yang hidup bersamaan paling banyak
	-- ribuan.
	for _ = 1, 5 do
		local code = RoomRules.generateCode(function(min, max)
			return random:NextInteger(min, max)
		end)

		local room: StoredRoom = {
			code = code,
			hostUserId = player.UserId,
			difficultyId = rawDifficulty,
			-- nil kalau host mengosongkan kotaknya, ATAU kalau yang dia ketik
			-- tidak mungkin jadi password sah. Keduanya berarti room terbuka,
			-- dan `normalizePassword` sengaja tidak membedakannya.
			password = RoomRules.normalizePassword(rawPassword),
			createdAt = os.time(),
			-- Anotasi eksplisit: tanpa dia Luau melebarkan literal ini jadi
			-- `string`, dan tabelnya tidak lagi cocok dengan `RoomStatus`.
			status = "waiting" :: RoomRules.RoomStatus,
			members = { newMember(player) },
			accessCode = accessCode,
		}

		local written = updateRoom(code, function(old: StoredRoom?): StoredRoom?
			if old ~= nil then
				return nil
			end
			return room
		end)

		if written ~= nil then
			membership[player.UserId] = code
			sendRoom(player, written)
			print(
				string.format(
					"[RoomService] %s membuat room %s (%s)",
					player.Name,
					code,
					rawDifficulty
				)
			)
			return
		end
	end

	reject(player, "CreateRoom", "Gagal membuat room. Coba lagi.")
end

local function onJoinRoom(player: Player, rawCode: unknown, rawPassword: unknown)
	if not RateLimit.check(limiter, player.UserId, "JoinRoom", os.clock()) then
		return
	end
	if membership[player.UserId] ~= nil then
		reject(player, "JoinRoom", "Kamu masih ada di room lain.")
		return
	end

	local code = RoomRules.normalizeCode(rawCode)
	if code == nil then
		reject(
			player,
			"JoinRoom",
			string.format("Kode room terdiri dari %d huruf atau angka.", RoomRules.CODE_LENGTH)
		)
		return
	end

	if PlayerDataService.get(player) == nil then
		reject(player, "JoinRoom", "Data kamu belum selesai dimuat. Coba lagi sebentar.")
		return
	end

	local member = newMember(player)
	local password = RoomRules.normalizePassword(rawPassword)
	local failure: string? = nil

	local written = updateRoom(code, function(old: StoredRoom?): StoredRoom?
		if old == nil then
			failure = "Tidak ada room dengan kode itu."
			return nil
		end
		local ok, reason = RoomRules.canJoin(old, player.UserId, password)
		if not ok then
			failure = reason
			return nil
		end
		if RoomRules.findMember(old, player.UserId) == nil then
			table.insert(old.members, member)
		end
		return old
	end)

	if written == nil then
		-- `failure` diisi di dalam transform. Itu satu-satunya efek samping
		-- yang diizinkan di sana, dan aman justru karena dia cuma menulis
		-- alasan terakhir: kalau transform diulang karena bentrok, yang
		-- tertinggal adalah alasan dari percobaan terakhir, yang memang yang
		-- benar.
		reject(player, "JoinRoom", failure or "Gagal masuk room. Coba lagi.")
		return
	end

	membership[player.UserId] = code
	sendRoom(player, written)
	print(string.format("[RoomService] %s masuk room %s", player.Name, code))
end

-- Keluar dari room. Dipakai tombol Keluar DAN saat pemain meninggalkan server.
local function leave(player: Player)
	local code = membership[player.UserId]
	forget(player.UserId)
	if code == nil then
		return
	end

	updateRoom(code, function(old: StoredRoom?): StoredRoom?
		if old == nil then
			return nil
		end

		local kept: { RoomRules.RoomMember } = {}
		for _, m in old.members do
			if m.userId ~= player.UserId then
				table.insert(kept, m)
			end
		end
		old.members = kept

		if #kept == 0 then
			-- Room kosong ditandai tertutup, bukan dibiarkan apa adanya:
			-- kodenya masih hidup sampai TTL habis, dan tanpa tanda ini orang
			-- lain masih bisa masuk ke room yang tidak ada penghuninya.
			old.status = "closed"
			return old
		end

		if RoomRules.isHost(old, player.UserId) then
			-- Host pergi, room TIDAK ikut bubar. Pemain yang sudah menunggu
			-- lima menit tidak boleh kehilangan room-nya cuma karena orang
			-- yang membuatnya keluar duluan.
			local next = RoomRules.nextHost(old, player.UserId)
			if next ~= nil then
				old.hostUserId = next
			end
		end
		return old
	end)

	sendRoom(player, nil)
end

local function onLeaveRoom(player: Player)
	if not RateLimit.check(limiter, player.UserId, "LeaveRoom", os.clock()) then
		return
	end
	leave(player)
end

-- Satu pola untuk dua aksi yang cuma mengubah satu field milik si pemain
-- sendiri. Ditulis sekali supaya aturan "cuma boleh mengubah dirinya sendiri"
-- juga hidup di satu tempat.
local function mutateSelf(player: Player, action: string, apply: (RoomRules.RoomMember) -> ())
	local code = membership[player.UserId]
	if code == nil then
		reject(player, action, "Kamu sedang tidak ada di room mana pun.")
		return
	end

	local written = updateRoom(code, function(old: StoredRoom?): StoredRoom?
		if old == nil or old.status ~= "waiting" then
			return nil
		end
		local me = RoomRules.findMember(old, player.UserId)
		if me == nil then
			return nil
		end
		apply(me)
		return old
	end)

	if written ~= nil then
		sendRoom(player, written)
	end
end

local function onSetReady(player: Player, value: unknown)
	if not RateLimit.check(limiter, player.UserId, "SetRoomReady", os.clock()) then
		return
	end
	if type(value) ~= "boolean" then
		return
	end
	mutateSelf(player, "SetRoomReady", function(me)
		me.ready = value
	end)
end

local function onSetLoadout(player: Player, rawWeapon: unknown)
	if not RateLimit.check(limiter, player.UserId, "SetRoomLoadout", os.clock()) then
		return
	end
	if type(rawWeapon) ~= "string" then
		return
	end
	if not allowedWeapon(player, rawWeapon) then
		reject(player, "SetRoomLoadout", "Senjata itu belum kamu miliki.")
		return
	end

	-- Ditulis ke data permanen JUGA, bukan cuma ke room. Dua alasan: pemain
	-- yang keluar lalu masuk lagi menemukan senjatanya masih terpilih, dan
	-- pemain yang entah bagaimana sampai ke arena tanpa muatan teleport yang
	-- sah tetap membawa senjata yang benar lewat `data.equippedWeapon`.
	PlayerDataService.update(player, function(d)
		d.equippedWeapon = rawWeapon
	end)

	-- Di dalam room, pilihannya ikut masuk ke catatan room supaya anggota lain
	-- melihatnya dan supaya muatan teleport membawanya. Di LUAR room, tulisan
	-- ke data permanen di atas sudah cukup -- dan itu bukan kegagalan, jadi
	-- tidak ada penolakan yang dikirim.
	--
	-- Dua keadaan ini sama-sama normal: panel senjata bisa dibuka dari layar
	-- awal (sebelum punya room) maupun dari dalam room sambil menunggu teman.
	if membership[player.UserId] == nil then
		Remotes.Events.ActionResult:FireClient(player, {
			action = "SetRoomLoadout",
			ok = true,
			reason = nil,
		})
		return
	end

	mutateSelf(player, "SetRoomLoadout", function(me)
		me.weaponId = rawWeapon
	end)
end

local function onListRooms(player: Player)
	if not RateLimit.check(limiter, player.UserId, "ListRooms", os.clock()) then
		return
	end
	Remotes.Events.RoomList:FireClient(player, listRooms())
end

local function onStartRoom(player: Player)
	if not RateLimit.check(limiter, player.UserId, "StartRoom", os.clock()) then
		return
	end
	local code = membership[player.UserId]
	if code == nil then
		reject(player, "StartRoom", "Kamu sedang tidak ada di room mana pun.")
		return
	end

	local failure: string? = nil
	local written = updateRoom(code, function(old: StoredRoom?): StoredRoom?
		if old == nil then
			failure = "Room itu sudah tidak ada."
			return nil
		end
		if not RoomRules.isHost(old, player.UserId) then
			failure = "Cuma host yang bisa memberangkatkan room."
			return nil
		end
		local ok, reason = RoomRules.canStart(old)
		if not ok then
			failure = reason
			return nil
		end
		if old.accessCode == nil or old.accessCode == "" then
			failure = "Server arena untuk room ini tidak tersedia. Buat room baru."
			return nil
		end
		-- Statusnya yang berangkat, bukan pemainnya: loop polling di SETIAP
		-- server lobby yang punya anggota room ini akan melihatnya dan
		-- menteleport bagiannya masing-masing.
		old.status = "launching"
		return old
	end)

	if written == nil then
		reject(player, "StartRoom", failure or "Gagal memberangkatkan room.")
		return
	end

	print(string.format("[RoomService] room %s berangkat", code))
end

-- --------------------------------------------------------------------------
-- Siklus hidup
-- --------------------------------------------------------------------------

function RoomService.start()
	if started then
		return
	end
	started = true

	local ok, err = RoomRules.validate()
	if not ok then
		warn(string.format("[RoomService] aturan room tidak valid: %s", tostring(err)))
	end

	Remotes.Events.CreateRoom.OnServerEvent:Connect(onCreateRoom)
	Remotes.Events.JoinRoom.OnServerEvent:Connect(onJoinRoom)
	Remotes.Events.ListRooms.OnServerEvent:Connect(onListRooms)
	Remotes.Events.LeaveRoom.OnServerEvent:Connect(onLeaveRoom)
	Remotes.Events.SetRoomReady.OnServerEvent:Connect(onSetReady)
	Remotes.Events.SetRoomLoadout.OnServerEvent:Connect(onSetLoadout)
	Remotes.Events.StartRoom.OnServerEvent:Connect(onStartRoom)

	Players.PlayerRemoving:Connect(function(player)
		RateLimit.forget(limiter, player.UserId)
		-- `leave` memanggil MemoryStore yang yield. Di dalam handler
		-- PlayerRemoving itu diizinkan, dan harus dilakukan di sini: kalau
		-- anggota yang pergi tidak dibuang dari catatan room, `canStart` akan
		-- menunggu orang yang tidak akan pernah menekan siap lagi.
		leave(player)
	end)

	poller = task.spawn(function()
		while true do
			task.wait(1)
			-- Dibungkus fungsi yang mengembalikan satu nilai, bukan `pcall(pollOnce)`
			-- langsung: `pollOnce` tidak mengembalikan apa pun, jadi pcall atasnya
			-- cuma bertipe satu nilai dan `pollErr` tidak akan pernah ada.
			local pollOk, pollErr = pcall(function(): string?
				pollOnce()
				return nil
			end)
			if not pollOk then
				warn(string.format("[RoomService] polling gagal: %s", tostring(pollErr)))
			end
		end
	end)

	-- Uji reservasi SEKALI saat boot, bukan menunggu pemain pertama menekan
	-- tombolnya.
	--
	-- Kegagalan `ReserveServer` di proyek ini selalu salah konfigurasi, dan
	-- salah konfigurasi yang baru ketahuan di depan teman yang sudah menunggu
	-- adalah tempat terburuk untuk menemukannya. Reservasi yang dipesan di
	-- sini tidak dipakai siapa pun dan kedaluwarsa sendiri -- server
	-- privatnya memang tidak pernah dibuat sampai ada yang di-teleport ke
	-- sana, jadi ini tidak memakan apa pun.
	task.spawn(function()
		local code, reserveErr = reserveArenaServer()
		if code == nil then
			warn(
				string.format(
					"[RoomService] TIDAK BISA memesan server arena (place %d): %s. %s",
					Config.ARENA_PLACE_ID,
					reserveErr,
					RESERVE_HINT
				)
			)
		else
			print(
				string.format("[RoomService] reservasi arena OK (place %d)", Config.ARENA_PLACE_ID)
			)
		end
	end)

	print(
		string.format(
			"[RoomService] siap, kode %d huruf, maks %d pemain per room",
			RoomRules.CODE_LENGTH,
			RoomRules.MAX_PLAYERS
		)
	)
end

function RoomService.stop()
	local thread = poller
	if thread ~= nil then
		task.cancel(thread)
		poller = nil
	end
	started = false
end

return RoomService
