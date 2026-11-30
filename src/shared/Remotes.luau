--!strict
-- Remotes.luau — satu-satunya tempat deklarasi RemoteEvent / RemoteFunction.
-- Server bikin instance-nya, client nunggu sampai ada.
--
-- Pakai:
--   local Remotes = require(ReplicatedStorage.Shared.Remotes)
--   Remotes.Events.DataLoaded:FireClient(player, data)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

-- Daftarkan remote baru di dua tabel ini.
--
-- Nama dan payload remote gameplay mengikuti tabel docs/DEVELOPMENT_PLAN.md
-- bagian 3.6 persis. Jangan diubah namanya tanpa mengubah tabel itu juga.
local EVENT_NAMES = {
	-- Data player (M0)
	"DataLoaded", -- S -> C: data player siap dipakai
	"DataChanged", -- S -> C: ada field yang berubah
	"RequestAction", -- C -> S: player melakukan aksi

	-- Match (bagian 3.6)
	"MatchState", -- S -> C: { state, wave, timer, coreHp, coreMaxHp }
	-- S -> C, PER PEMAIN: saldo cash pemain itu sendiri. Nama remote tetap
	-- memakai kata "Coins" karena tabel bagian 3.6 memakunya; yang dibaca
	-- pemain di layar "cash". Dikirim FireClient, bukan FireAllClients --
	-- lihat ShopService.
	"MatchCoins",
	"MatchResult", -- S -> C: { won, waveReached, coins, xp, materials, unlocked }
	-- Room (place lobby)
	--
	-- Semuanya RemoteEvent, tidak satu pun RemoteFunction, dan itu disengaja.
	-- Membuat room memanggil `TeleportService:ReserveServer` yang YIELD lewat
	-- jaringan; dibungkus RemoteFunction, client menggantung tanpa batas waktu
	-- tiap kali Roblox lambat menjawab, dan pemain melihat tombol beku tanpa
	-- tahu apakah room-nya jadi atau tidak. Sebagai Event, balasan datang
	-- lewat `RoomState` (berhasil) atau `ActionResult` (ditolak) -- dua jalur
	-- yang sudah ada dan sudah ditangani client.
	--
	-- Remote ini dibuat di KEDUA place. Di place arena tidak ada yang
	-- memanggilnya dan tidak ada handler-nya, dan itu aman justru karena
	-- semuanya Event: event tanpa handler jatuh ke tanah tanpa akibat,
	-- sedangkan RemoteFunction tanpa handler membekukan pemanggilnya selamanya
	-- (lihat catatan `GetLeaderboard` di bawah).
	"CreateRoom", -- C -> S: difficultyId, password? (string kosong = terbuka)
	"JoinRoom", -- C -> S: id room, password?
	"ListRooms", -- C -> S: tanpa argumen, minta daftar room yang menunggu
	-- S -> C, PER PEMAIN: daftar `RoomRules.RoomSummary`.
	--
	-- Ringkasan, BUKAN room utuh, dan itu batas keamanan bukan penghematan:
	-- yang membukanya belum tentu anggota room mana pun, jadi dia tidak boleh
	-- melihat password maupun susunan anggotanya. Yang memisahkan
	-- `RoomRules.summarize`, dan ada unit test yang menjaganya.
	"RoomList",
	"LeaveRoom", -- C -> S: tanpa argumen
	"SetRoomReady", -- C -> S: boolean
	"SetRoomLoadout", -- C -> S: weaponId
	"StartRoom", -- C -> S: tanpa argumen, cuma host yang dilayani
	-- S -> C, PER PEMAIN: snapshot room yang sedang dia tempati, atau nil
	-- kalau dia sedang tidak di room mana pun. Dikirim utuh tiap kali ada
	-- perubahan, bukan sebagai selisih: room paling besar cuma empat anggota,
	-- dan snapshot utuh menghapus seluruh kelas bug "client dan server beda
	-- pendapat soal siapa yang sudah Ready".
	"RoomState",

	-- Pengaturan (place lobby)
	-- C -> S: tabel pengaturan utuh, bukan selisih. Empat slider dan dua
	-- sakelar tidak sebanding dengan protokol selisih, dan tabel utuh
	-- menghapus pertanyaan "apa artinya field yang tidak dikirim".
	"SetSettings",

	-- Gerak (Soal 4)
	--
	-- Payload-nya satu STRING niat ("walk"/"sprint"/"crouch"/"dash"), bukan
	-- kecepatan dan bukan vektor. Alasannya sama dengan `Attack`: client boleh
	-- mengatakan apa yang DIINGINKAN pemain, tidak pernah apa yang terjadi.
	-- Client yang dimodifikasi hanya bisa meminta sprint, dan server yang
	-- memutuskan apakah staminanya cukup. Arah dash pun dibaca server dari
	-- `Humanoid.MoveDirection`, bukan dikirim client, kalau dikirim, dash
	-- bisa dipakai menembus dinding dengan arah karangan.
	"MoveIntent", -- C -> S: string niat gerak

	-- Combat (bagian 3.7)
	--
	-- Satu remote untuk keempat slot kemampuan, bukan empat remote.
	-- Payload-nya { slot, direction, charge }: slot mana yang ditekan, ke mana
	-- pemain membidik, dan berapa lama tombolnya ditahan untuk lemparan yang
	-- jaraknya diisi. Server yang memutuskan sisanya -- kemampuan apa yang
	-- berlaku untuk bentuk senjatanya, cooldown-nya sudah lewat atau belum,
	-- dan siapa yang kena.
	--
	-- Empat remote terpisah akan berarti empat tempat yang harus mengulang
	-- pemeriksaan yang sama persis, dan yang satu lupa adalah lubang exploit
	-- yang tidak terlihat dari tiga lainnya.
	"UseAbility", -- C -> S: slot, Vector3 arah bidik, charge detik
	-- S -> C, PER PEMAIN: { [slot] = sisa detik } supaya HUD bisa menggambar
	-- jeda tiap tombol. Tanpa ini, empat tombol dengan empat cooldown terasa
	-- seperti tombol yang kadang tidak berfungsi.
	"AbilityState",
	-- S -> C: proyektil yang harus digambar client. Server yang
	-- mensimulasikannya; ini cuma pemberitahuan supaya ada yang terlihat
	-- terbang.
	"ProjectileFired",
	"EnemyHit", -- S -> C: { id, damage, position } — untuk efek saja

	-- Toko Match
	"BuyShopItem", -- C -> S: itemId
	"ShopState", -- S -> C: { open, locked, purchases } — lihat catatan di bawah

	-- Boss
	"BossState", -- S -> C: { bossId, hp, maxHp, alive } — lihat catatan di bawah
	"ShowInfoCard", -- S -> C: bossId

	-- Bentuk senjata dalam match (keluarga Wrench)
	--
	-- Lima pilihan stat menentukan bentuk senjata pemain di wave 5; lihat
	-- `FormRules`. Pilihannya dikirim satu per satu, bukan sekaligus di akhir:
	-- pemain memilih di jeda antar wave, dan tiap pilihan harus langsung
	-- berlaku di wave berikutnya.
	"ChooseStat", -- C -> S: "hp" | "speed" | "damage"
	-- S -> C, PER PEMAIN: keadaan pilihan miliknya sendiri -- sudah memilih
	-- apa saja, apa yang masih boleh, sisa waktu, dan bentuk yang sedang dia
	-- tuju. Per pemain karena pilihan ini milik masing-masing orang.
	"FormState",

	-- Progres permanen (lobby)
	"BuyWeapon", -- C -> S: weaponId
	"CraftWeapon", -- C -> S: weaponId
	"ActionResult", -- S -> C: { action, ok, reason } — lihat catatan di bawah
}

-- Tiga remote di atas (`ShopState`, `BossState`, `ActionResult`) TIDAK ada di
-- tabel bagian 3.6. Ditambahkan karena milestone-nya memintanya tapi tabelnya
-- tidak menyediakan jalurnya:
--   * `BossState` — M4 minta "HP bar boss di HUD", dan payload `MatchState`
--     yang sudah dipatok tidak punya tempat untuk HP boss.
--   * `ShopState` — M3 minta toko hanya aktif saat Intermission dan punya
--     batas pembelian per item; client butuh tahu sisa jatahnya untuk
--     menonaktifkan tombol, dan itu bukan sesuatu yang boleh ditebak client.
--   * `ActionResult` — semua remote C -> S harus bisa ditolak server (koin
--     kurang, state salah). Tanpa jalur balasan, penolakan jadi tidak terlihat
--     dan pemain mengira tombolnya rusak.
-- Semuanya penambahan, bukan penggantian nama, jadi tidak ada yang bergeser
-- dari tabel 3.6.
--
-- `GetLeaderboard` baru didaftarkan di M6, BERSAMA `LeaderboardService` yang
-- memasang `OnServerInvoke`-nya. Urutan itu syarat, bukan kerapian:
-- RemoteFunction yang ada tapi tidak punya handler membuat client yang
-- memanggilnya menggantung selamanya -- tanpa error, tanpa timeout, dan tanpa
-- petunjuk apa pun di layar. Jadi jangan pernah menambah nama ke tabel di
-- bawah lebih dulu supaya client bisa mulai ditulis. Lihat LB-00.
local FUNCTION_NAMES = {
	"GetProfile", -- C -> S (yields): snapshot data sekarang
	"GetLeaderboard", -- C -> S: difficultyId -> { { userId, name, wave } } atau nil
}

local function getFolder(): Instance
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		return folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME, 30) :: Instance
end

local function resolve(folder: Instance, name: string, className: string): Instance
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(name)
		if existing then
			return existing
		end
		local remote = Instance.new(className)
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(name, 30) :: Instance
end

local folder = getFolder()

local Events: { [string]: RemoteEvent } = {}
for _, name in EVENT_NAMES do
	Events[name] = resolve(folder, name, "RemoteEvent") :: RemoteEvent
end

local Functions: { [string]: RemoteFunction } = {}
for _, name in FUNCTION_NAMES do
	Functions[name] = resolve(folder, name, "RemoteFunction") :: RemoteFunction
end

return {
	Events = Events,
	Functions = Functions,
}
