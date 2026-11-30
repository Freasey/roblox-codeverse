--!strict
-- ProgressionService.luau — upgrade, beli, dan craft senjata (lobby).
--
-- Semua syaratnya ada di ProgressionRules.luau (modul murni, ada unit
-- test-nya). Yang tinggal di sini cuma menerima remote, membaca data dari
-- server, dan menerapkan perubahannya lewat PlayerDataService.update.
--
-- Tiga aturan yang berlaku untuk ketiga aksi:
--   * Hanya saat state `Lobby` (bagian 3.6). Upgrade di tengah wave berarti
--     damage berubah di tengah pertarungan; beli senjata di tengah match
--     berarti pemain bisa mengganti loadout setelah melihat musuh apa yang
--     datang.
--   * Harga dan syaratnya dibaca dari modul shared di server, bukan dari apa
--     pun yang dikirim client. Client cuma mengirim id.
--   * Setiap penolakan dibalas `ActionResult` dengan alasannya. Tanpa jalur
--     balasan, penolakan server terlihat sama seperti tombol yang rusak.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local DataSchema = require(Shared.Modules.DataSchema)
local ProgressionRules = require(Shared.Modules.ProgressionRules)
local RateLimit = require(Shared.Modules.RateLimit)
local Remotes = require(Shared.Remotes)
local Weapons = require(Shared.Modules.Weapons)

local PlayerDataService = require(script.Parent.PlayerDataService)

-- State yang dilaporkan ke `ProgressionRules`.
--
-- Dulu baris ini menanyakannya ke service match. Sejak alurnya dipecah jadi
-- dua place, service ini CUMA hidup di place lobby -- dan di sana tidak ada
-- match sama sekali, jadi tidak ada state yang bisa ditanyakan dan tidak ada
-- service match untuk di-require.
--
-- Gerbangnya TIDAK dihapus, cuma dipenuhi secara tetap. Alasannya: aturan
-- "upgrade hanya di lobby" tetap hidup di satu tempat (`ProgressionRules`,
-- yang ada unit test-nya), dan kalau suatu saat progres dibuka lagi di tengah
-- match, yang perlu diubah cuma baris ini -- bukan tiga pemanggil di bawah.
local PROGRESSION_STATE = "Lobby"

local ProgressionService = {}

local limiter = RateLimit.newRegistry({
	BuyWeapon = 2,
	CraftWeapon = 2,
}, 2)

local started = false

local function respond(player: Player, action: string, ok: boolean, reason: string?)
	Remotes.Events.ActionResult:FireClient(player, {
		action = action,
		ok = ok,
		reason = reason,
	})
end

-- Pemeriksaan yang sama untuk ketiga aksi: rate limit, tipe argumen, dan data
-- player yang sudah siap. Mengembalikan nil kalau salah satu gagal.
local function prepare(player: Player, action: string, rawId: unknown): (string?, any)
	if not RateLimit.check(limiter, player.UserId, action, os.clock()) then
		return nil, nil
	end
	if type(rawId) ~= "string" then
		return nil, nil
	end

	local data = PlayerDataService.get(player)
	if data == nil then
		respond(player, action, false, "Data kamu belum siap. Coba sebentar lagi.")
		return nil, nil
	end

	return rawId :: string, data
end

local function onBuy(player: Player, rawId: unknown)
	local weaponId, data = prepare(player, "BuyWeapon", rawId)
	if weaponId == nil or data == nil then
		return
	end

	local def = Weapons[weaponId]
	local ok, reason = ProgressionRules.canBuy(def, {
		state = PROGRESSION_STATE,
		data = data,
	})

	if not ok or def == nil then
		respond(player, "BuyWeapon", false, reason)
		return
	end

	local cost = def.acquire.coinCost or 0
	PlayerDataService.update(player, function(d)
		d.coins -= cost
		-- Senjata baru selalu mulai dari level 1. Tabel baru dibuat di sini,
		-- bukan disalin dari mana pun, supaya tidak ada dua pemain yang
		-- berbagi satu tabel level (bug deep copy bagian 3.2).
		d.weapons[def.id] = { level = 1, path = DataSchema.NO_PATH }
	end)

	respond(player, "BuyWeapon", true, nil)
	print(string.format("[ProgressionService] %s beli %s (%d koin)", player.Name, def.id, cost))
end

local function onCraft(player: Player, rawId: unknown)
	local weaponId, data = prepare(player, "CraftWeapon", rawId)
	if weaponId == nil or data == nil then
		return
	end

	local def = Weapons[weaponId]
	local ok, reason = ProgressionRules.canCraft(def, {
		state = PROGRESSION_STATE,
		data = data,
	})

	if not ok or def == nil then
		respond(player, "CraftWeapon", false, reason)
		return
	end

	local needed: { [string]: number } = def.acquire.materials or {}
	PlayerDataService.update(player, function(d)
		for materialId, amount in needed do
			d.materials[materialId] = math.max(0, (d.materials[materialId] or 0) - amount)
		end
		d.weapons[def.id] = { level = 1, path = DataSchema.NO_PATH }
	end)

	respond(player, "CraftWeapon", true, nil)
	print(string.format("[ProgressionService] %s craft %s", player.Name, def.id))
end

function ProgressionService.start()
	if started then
		return
	end
	started = true

	-- Tidak ada remote upgrade di sini, dan sekarang memang tidak ada upgrade
	-- permanen sama sekali.
	--
	-- Senjata berkembang HANYA di dalam match, lewat lima pilihan stat yang
	-- dimulai ulang tiap match (`FormRules`). Handler upgrade lobby yang dulu
	-- diparkir di file ini sudah dihapus bersama sistem levelnya: kode mati
	-- yang "siap dinyalakan lagi" cuma menunda keputusan, dan yang membacanya
	-- enam bulan lagi tidak akan tahu mana dari dua sistem itu yang berlaku.
	Remotes.Events.BuyWeapon.OnServerEvent:Connect(onBuy)
	Remotes.Events.CraftWeapon.OnServerEvent:Connect(onCraft)

	Players.PlayerRemoving:Connect(function(player)
		RateLimit.forget(limiter, player.UserId)
	end)

	print("[ProgressionService] siap")
end

return ProgressionService
