--!strict
-- CombatService.luau — empat kemampuan pemain, divalidasi dan dijalankan di
-- server.
--
-- Client cuma mengirim NIAT: slot mana yang ditekan, ke mana dia membidik, dan
-- berapa lama tombolnya ditahan. Semua sisanya diputuskan di sini: bentuk
-- senjata apa yang berlaku, kemampuan apa yang ada di slot itu, cooldown-nya
-- sudah lewat atau belum, berapa damage-nya, dan siapa yang kena. Tidak satu
-- pun angka dari client dipakai apa adanya -- arah dinormalisasi, lama tahan
-- dijepit ke jendela isian yang sah.
--
-- EMPAT SLOT, SATU PINTU
--
-- Keempat tombol masuk lewat satu remote dan satu fungsi. Empat remote
-- terpisah berarti empat tempat yang mengulang pemeriksaan yang sama persis --
-- gerbang match, rate limit, cooldown, arah yang waras -- dan yang satu lupa
-- adalah lubang yang tidak terlihat dari tiga lainnya.
--
-- Soal uji kena yang longgar: alasannya panjang dan ditulis di HitTest.luau.
-- Ringkasnya, musuh digerakkan server jadi posisi di layar pemain selalu
-- tertinggal sebesar latensi, dan raycast setebal nol akan sering bilang tidak
-- kena padahal pemain membidik tepat.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Modules.Abilities)
local Balance = require(Shared.Modules.Balance)
local CombatEffects = require(Shared.Modules.CombatEffects)
local HitTest = require(Shared.Modules.HitTest)
local Poses = require(Shared.Modules.Poses)
local RateLimit = require(Shared.Modules.RateLimit)
local Remotes = require(Shared.Remotes)

local BuffService = require(script.Parent.BuffService)
local EnemyService = require(script.Parent.EnemyService)

local CombatService = {}

export type Modifiers = {
	damageMult: number,
	cooldownMult: number,
}

local NEUTRAL: Modifiers = { damageMult = 1, cooldownMult = 1 }

-- Gerbang "boleh menyerang sekarang". Disuntik dari luar, bukan di-require dari
-- MatchService, supaya tidak ada lingkaran require.
local gate: (Player) -> boolean = function(_player: Player)
	return false
end

-- Pengali tim dari Toko Match. Disuntik dengan alasan yang sama.
local modifiers: () -> Modifiers = function()
	return NEUTRAL
end

-- Bentuk senjata dan pengali damage pemain, dua-duanya milik FormService.
-- Disuntik, bukan di-require: CombatService tidak boleh bergantung ke layanan
-- yang bergantung ke MatchService.
local weaponSource: (number) -> string = function(_userId: number)
	return "weapon_starter"
end
local damageMultSource: (number) -> number = function(_userId: number)
	return 1
end

function CombatService.setGate(fn: (Player) -> boolean)
	gate = fn
end

function CombatService.setModifiers(fn: () -> Modifiers)
	modifiers = fn
end

function CombatService.setWeaponSource(fn: (number) -> string)
	weaponSource = fn
end

function CombatService.setDamageMultSource(fn: (number) -> number)
	damageMultSource = fn
end

-- 25 panggilan per detik. Kemampuan tercepat (`rod_light`) punya cooldown 0.3
-- detik, jadi batas ini longgar untuk pemain normal dan tetap menutup spam
-- dari client yang dimodifikasi.
local limiter = RateLimit.newRegistry({ UseAbility = 25 }, 25)

-- Kapan tiap slot boleh dipakai lagi, per pemain. Dua tingkat tabel, bukan
-- kunci gabungan "userId:slot": yang kedua membuat pembersihan saat pemain
-- keluar jadi penelusuran seluruh tabel.
local readyAt: { [number]: { [string]: number } } = {}

-- Sampai kapan pemain terpaku di tempat. Dibaca MovementService lewat
-- suntikan: serangan besar yang membuat pemain berhenti sejenak adalah harga
-- yang dibayar untuk damage-nya, dan harga itu harus benar-benar ditagih di
-- server -- client yang mengabaikannya tidak boleh tetap bisa berlari.
local rootedUntil: { [number]: number } = {}

type Projectile = {
	ownerId: number,
	position: Vector3,
	direction: Vector3,
	speed: number,
	remaining: number,
	radius: number,
	damage: number,
	-- Sisa musuh yang masih boleh dikenai lemparan ini.
	budget: number,
	hit: { [number]: boolean },
	-- Hanya untuk `bounce`.
	bouncesLeft: number,
	bounceRadius: number,
}

local projectiles: { Projectile } = {}
local started = false
local stepConnection: RBXScriptConnection? = nil

-- --------------------------------------------------------------------------
-- Pembantu
-- --------------------------------------------------------------------------

local function toVec(v: Vector3): HitTest.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

local function characterParts(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil, nil
	end
	local root = character.PrimaryPart or character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return humanoid, nil
	end
	return humanoid, root
end

-- Damage satu pukulan: damage dasar keluarga, dikali kemampuan, dikali pilihan
-- stat pemain, dikali buff tim, dikali pengali Toko.
--
-- Dihitung di SATU tempat dan bukan di tiap cabang kemampuan: empat cabang
-- yang masing-masing mengalikan empat hal adalah empat kesempatan untuk
-- melewatkan satu pengali, dan yang terlewat tidak akan terlihat sampai ada
-- yang membandingkan angka damage dengan stopwatch.
local function damageOf(player: Player, ability: Abilities.Ability): number
	local mods = modifiers()
	local buffs = BuffService.multipliers()
	local damage = Abilities.BASE_DAMAGE
		* ability.damageMult
		* damageMultSource(player.UserId)
		* buffs.damageMult
		* math.max(0, mods.damageMult)
	if damage ~= damage or damage <= 0 then
		return 0
	end
	return damage
end

local function strike(player: Player, ids: { number }, damage: number)
	for _, id in ids do
		EnemyService.damage(id, damage, player)
	end
end

-- Musuh di dalam kerucut di depan pemain, terdekat dulu.
local function collectArc(
	origin: Vector3,
	aim: Vector3,
	range: number,
	arcCos: number,
	maxTargets: number
): { number }
	local originVec = toVec(origin)
	local aimVec = toVec(aim)
	local found: { { id: number, distance: number } } = {}

	for id, enemy in EnemyService.getAll() do
		if enemy.dead then
			continue
		end
		local targetVec = toVec(enemy.position)
		if HitTest.inCone(originVec, aimVec, targetVec, range, arcCos) then
			table.insert(found, {
				id = id,
				distance = HitTest.horizontalDistance(originVec, targetVec),
			})
		end
	end

	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)

	local ids: { number } = {}
	for index, candidate in found do
		if index > maxTargets then
			break
		end
		table.insert(ids, candidate.id)
	end
	return ids
end

-- Musuh di dalam lingkaran, terdekat dulu. Dipakai putaran dan hantaman.
local function collectRadius(center: Vector3, radius: number, maxTargets: number): { number }
	local all = CombatEffects.withinRadius(toVec(center), EnemyService.liveTargets(), radius)
	if #all <= maxTargets then
		return all
	end
	local trimmed: { number } = {}
	for index = 1, maxTargets do
		table.insert(trimmed, all[index])
	end
	return trimmed
end

local function root(userId: number, seconds: number)
	if seconds <= 0 then
		return
	end
	rootedUntil[userId] = os.clock() + seconds
end

-- Dibaca MovementService tiap frame.
function CombatService.isRooted(userId: number): boolean
	local until_ = rootedUntil[userId]
	return until_ ~= nil and os.clock() < until_
end

-- Pengali damage yang MASUK ke pemain. Sekarang satu-satunya sumbernya buff
-- tim (tombol F perisai dan wrench); dulu alur senjata permanen.
--
-- Tetap di sini dan bukan di EnemyService karena EnemyService yang memanggil,
-- dan membalik arahnya berarti dia ikut bergantung ke sistem buff -- urutan
-- require-nya berhenti satu arah. `init.server.luau` yang menyambungkannya.
function CombatService.getPlayerDamageTakenMult(_userId: number): number
	local mult = BuffService.multipliers().damageTakenMult
	-- Nol berarti pemain tidak bisa mati sama sekali, dan di atas 1 berarti
	-- buff bertahan yang justru menaikkan damage masuk. Dua-duanya cuma bisa
	-- datang dari data yang rusak, dan dua-duanya tidak akan pernah dilaporkan
	-- sebagai bug oleh pemain yang diuntungkan.
	if mult ~= mult or mult <= 0 or mult > 1 then
		return 1
	end
	return mult
end

-- --------------------------------------------------------------------------
-- Proyektil
-- --------------------------------------------------------------------------

local function spawnProjectile(
	player: Player,
	ability: Abilities.Ability,
	origin: Vector3,
	direction: Vector3,
	distance: number,
	damage: number
)
	local projectile: Projectile = {
		ownerId = player.UserId,
		position = origin,
		direction = direction,
		speed = ability.projectileSpeed or 60,
		remaining = distance,
		radius = ability.projectileRadius or 3,
		damage = damage,
		budget = if ability.kind == "bounce" then 1 else ability.maxTargets,
		hit = {},
		bouncesLeft = if ability.kind == "bounce" then (ability.maxBounces or 0) else 0,
		bounceRadius = ability.bounceRadius or 0,
	}
	table.insert(projectiles, projectile)

	Remotes.Events.ProjectileFired:FireAllClients({
		abilityId = ability.id,
		origin = origin,
		direction = direction,
		distance = distance,
		speed = projectile.speed,
	})
end

-- Satu langkah seluruh proyektil yang sedang terbang.
--
-- Disimulasikan di SERVER, bukan di client yang melempar. Kalau client yang
-- memutuskan apa yang kena, lemparan jadi jalur termudah untuk mengarang
-- damage: tidak ada bedanya antara "proyektilku mengenai tujuh musuh" yang
-- jujur dan yang dikarang.
local function stepProjectiles(dt: number)
	local index = #projectiles
	while index >= 1 do
		local projectile = projectiles[index]
		local owner = Players:GetPlayerByUserId(projectile.ownerId)
		local travel = projectile.speed * dt
		projectile.position += projectile.direction * travel
		projectile.remaining -= travel

		local victims = CombatEffects.withinRadius(
			toVec(projectile.position),
			EnemyService.liveTargets(),
			projectile.radius,
			projectile.hit
		)

		for _, id in victims do
			if projectile.budget <= 0 then
				break
			end
			projectile.hit[id] = true
			projectile.budget -= 1
			EnemyService.damage(id, projectile.damage, owner)

			-- Pantulan: sasaran berikutnya dicari dari TITIK KENA, bukan dari
			-- pemain, dan yang sudah kena dikecualikan. Jadi tujuh pantulan
			-- itu batas atas, bukan janji -- perisai yang tidak menemukan
			-- siapa-siapa lagi berhenti di situ.
			if projectile.bouncesLeft > 0 then
				local from = EnemyService.getPosition(id) or projectile.position
				local nextIds = CombatEffects.nearest(
					toVec(from),
					EnemyService.liveTargets(),
					1,
					projectile.hit
				)
				local nextId = nextIds[1]
				local nextPosition = if nextId ~= nil then EnemyService.getPosition(nextId) else nil
				if nextId ~= nil and nextPosition ~= nil then
					local toNext = nextPosition - from
					if toNext.Magnitude <= projectile.bounceRadius and toNext.Magnitude > 1e-3 then
						projectile.bouncesLeft -= 1
						projectile.budget = 1
						projectile.position = from
						projectile.direction = toNext.Unit
						projectile.remaining = toNext.Magnitude + projectile.radius

						Remotes.Events.ProjectileFired:FireAllClients({
							abilityId = "bounce",
							origin = from,
							direction = projectile.direction,
							distance = projectile.remaining,
							speed = projectile.speed,
						})
					else
						projectile.bouncesLeft = 0
					end
				else
					projectile.bouncesLeft = 0
				end
			end
		end

		if projectile.remaining <= 0 or projectile.budget <= 0 then
			table.remove(projectiles, index)
		end
		index -= 1
	end
end

-- --------------------------------------------------------------------------
-- Pelaksanaan tiap jenis kemampuan
-- --------------------------------------------------------------------------

local function runArc(player: Player, ability: Abilities.Ability, direction: Vector3)
	local windup = ability.windup or 0
	root(player.UserId, windup)

	task.delay(windup, function()
		local _humanoid, rootPart = characterParts(player)
		if rootPart == nil then
			return
		end
		local damage = damageOf(player, ability)
		if damage <= 0 then
			return
		end
		local ids = collectArc(
			rootPart.Position,
			direction,
			ability.range + Balance.MELEE_RADIUS_BONUS,
			ability.arcCos or Balance.MELEE_MIN_COS,
			ability.maxTargets
		)
		strike(player, ids, damage)

		if ability.kind == "push" then
			local studs = ability.pushStuds or 0
			for _, id in ids do
				local position = EnemyService.getPosition(id)
				if position ~= nil then
					local away = position - rootPart.Position
					EnemyService.shove(id, away, studs)
				end
			end
		end
	end)
end

local function runSpin(player: Player, ability: Abilities.Ability)
	local windup = ability.windup or 0
	local channel = ability.channelSeconds or 0
	root(player.UserId, windup + channel)

	task.spawn(function()
		if windup > 0 then
			task.wait(windup)
		end

		local tick = ability.tickSeconds
		if tick == nil then
			-- Putaran sekali tebas: satu hantaman di akhir putarannya.
			task.wait(channel)
			local _humanoid, rootPart = characterParts(player)
			if rootPart == nil then
				return
			end
			local damage = damageOf(player, ability)
			if damage > 0 then
				strike(
					player,
					collectRadius(rootPart.Position, ability.range, ability.maxTargets),
					damage
				)
			end
			return
		end

		-- Putaran berdetak: mengenai berkali-kali selama berputar. Posisi
		-- dibaca ulang tiap detak, jadi musuh yang baru masuk lingkaran ikut
		-- kena -- itulah yang membuat putaran terasa seperti berputar, bukan
		-- seperti satu ledakan yang tertunda.
		local elapsed = 0
		while elapsed < channel do
			local _humanoid, rootPart = characterParts(player)
			if rootPart == nil then
				return
			end
			local damage = damageOf(player, ability)
			if damage > 0 then
				strike(
					player,
					collectRadius(rootPart.Position, ability.range, ability.maxTargets),
					damage
				)
			end
			task.wait(tick)
			elapsed += tick
		end
	end)
end

local function runLeap(player: Player, ability: Abilities.Ability, direction: Vector3)
	local _humanoid, rootPart = characterParts(player)
	if rootPart == nil then
		return
	end

	local seconds = ability.leapSeconds or 0.4
	local start = rootPart.Position
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		flat = rootPart.CFrame.LookVector
	end
	-- Ketinggian mendarat disamakan dengan ketinggian berangkat. Arena ini
	-- datar, dan lompatan yang mengikuti komponen Y arah bidik akan menanam
	-- pemain ke dalam lantai kalau dia membidik ke bawah.
	local target = start + flat.Unit * ability.range

	root(player.UserId, seconds)

	task.spawn(function()
		local elapsed = 0
		while elapsed < seconds do
			local delta = RunService.Heartbeat:Wait()
			elapsed += delta
			local _h, part = characterParts(player)
			if part == nil then
				return
			end
			local ratio = math.clamp(elapsed / seconds, 0, 1)
			-- Lengkungan, bukan garis lurus: setengah gelombang sinus memberi
			-- naik-turun yang terbaca sebagai lompatan tanpa perlu menyentuh
			-- fisika sama sekali.
			local arc = math.sin(ratio * math.pi) * 6
			local position = start:Lerp(target, ratio) + Vector3.new(0, arc, 0)
			part.CFrame = CFrame.new(position, position + flat.Unit)
		end

		local _h, part = characterParts(player)
		if part == nil then
			return
		end
		local damage = damageOf(player, ability)
		if damage <= 0 then
			return
		end
		strike(
			player,
			collectRadius(part.Position, ability.slamRadius or 10, ability.maxTargets),
			damage
		)
	end)
end

local function runThrow(
	player: Player,
	ability: Abilities.Ability,
	direction: Vector3,
	charge: number
)
	local _humanoid, rootPart = characterParts(player)
	if rootPart == nil then
		return
	end
	local damage = damageOf(player, ability)
	if damage <= 0 then
		return
	end
	local distance = Abilities.throwDistance(ability, charge)
	-- Dilempar mendatar dari dada, bukan dari kaki: proyektil yang berangkat
	-- dari titik tengah karakter akan melewati musuh di bawah radiusnya.
	local origin = rootPart.Position + Vector3.new(0, 1, 0)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		flat = rootPart.CFrame.LookVector
	end
	spawnProjectile(player, ability, origin, flat.Unit, distance, damage)
end

local function runSupport(ability: Abilities.Ability)
	local buff = ability.buff
	if buff == nil then
		return
	end
	BuffService.apply(buff)
	-- Dikirim ke semua, bukan cuma ke yang menekan: tiga orang lain baru saja
	-- mendapat buff tanpa melakukan apa pun, dan buff yang tidak terlihat
	-- sama saja dengan buff yang tidak ada.
	Remotes.Events.ActionResult:FireAllClients({
		action = "Support",
		ok = true,
		reason = ability.name,
	})
end

-- --------------------------------------------------------------------------
-- Pintu masuk
-- --------------------------------------------------------------------------

local function onUse(player: Player, rawSlot: unknown, rawDirection: unknown, rawCharge: unknown)
	local now = os.clock()

	if not RateLimit.check(limiter, player.UserId, "UseAbility", now) then
		return
	end
	if not Abilities.isSlot(rawSlot) then
		return
	end
	-- Client bisa mengirim apa saja: nil, tabel, string 1MB.
	if typeof(rawDirection) ~= "Vector3" then
		return
	end
	local direction = rawDirection :: Vector3
	local magnitude = direction.Magnitude
	-- NaN dan inf lolos dari typeof tapi meracuni semua perbandingan
	-- sesudahnya, jadi dicek di sini sekali.
	if magnitude ~= magnitude or magnitude == math.huge or magnitude < 1e-3 then
		return
	end

	local charge = if type(rawCharge) == "number" then rawCharge else 0
	if charge ~= charge then
		charge = 0
	end

	if not gate(player) then
		return
	end

	local slot = rawSlot :: Abilities.Slot
	local weaponId = weaponSource(player.UserId)
	local ability = Abilities.get(weaponId, slot)
	if ability == nil then
		return
	end

	-- Pemain yang sedang terpaku tidak bisa memulai kemampuan lain. Tanpa ini,
	-- lompatan palu bisa dibatalkan di tengah udara dengan menekan tombol
	-- lain, dan karakternya berhenti di titik mana pun dia berada -- termasuk
	-- di dalam dinding.
	if CombatService.isRooted(player.UserId) then
		return
	end

	local slots = readyAt[player.UserId]
	if slots == nil then
		slots = {}
		readyAt[player.UserId] = slots
	end
	local ready = slots[slot]
	-- Toleransi 50 ms: client yang jujur pun bisa mengirim sedikit lebih cepat
	-- karena jitter jaringan, dan menolaknya terasa seperti serangan hilang.
	if ready ~= nil and now < ready - 0.05 then
		return
	end

	local mods = modifiers()
	local cooldown = ability.cooldown * math.max(0.1, mods.cooldownMult)
	slots[slot] = now + cooldown

	-- Penanda untuk animasi di client, dipasang SEBELUM target dicari: ayunan
	-- harus terlihat walaupun tidak kena siapa-siapa. Kalau dipasang sesudah,
	-- senjata pemain hanya bergerak saat serangannya berhasil, dan yang
	-- meleset akan mengira tombolnya tidak terbaca.
	local character = player.Character
	if character ~= nil then
		-- URUTANNYA PENTING, DAN `AttackSeq` HARUS TERAKHIR.
		--
		-- `AttackSeq` adalah PEMICUNYA: client menyambung
		-- `GetAttributeChangedSignal("AttackSeq")` dan, begitu sinyal itu
		-- menyala, langsung membaca `AttackMove` untuk tahu gerakan apa yang
		-- harus diputar. Atribut direplikasi satu per satu sesuai urutan
		-- penulisannya, jadi kalau pemicunya ditulis lebih dulu, client membaca
		-- `AttackMove` yang BELUM sampai -- nilai dari serangan sebelumnya, atau
		-- nil sama sekali pada serangan pertama.
		--
		-- Gejalanya tidak terlihat seperti kesalahan urutan. Yang terlihat
		-- adalah animasi yang "tidak berubah": tiap serangan memutar gerakan
		-- serangan sebelumnya, dan serangan pertama selalu jatuh ke cadangan.
		--
		-- Gerakan animasinya diputuskan di sini, bukan disimpulkan client dari
		-- slot dan senjata. Client yang menyimpulkan sendiri butuh salinan
		-- aturannya, dan salinan kedua itu yang suatu hari akan memutar ayunan
		-- ringan untuk lompat-hantam tanpa ada yang bisa menebak kenapa.
		character:SetAttribute("AttackSlot", slot)
		character:SetAttribute("AttackMove", Poses.moveFor(ability.kind, slot))

		local sequence = character:GetAttribute("AttackSeq")
		character:SetAttribute("AttackSeq", if type(sequence) == "number" then sequence + 1 else 1)
	end

	Remotes.Events.AbilityState:FireClient(player, {
		slot = slot,
		cooldown = cooldown,
	})

	local unit = direction.Unit
	if ability.kind == "arc" or ability.kind == "push" then
		runArc(player, ability, unit)
	elseif ability.kind == "spin" then
		runSpin(player, ability)
	elseif ability.kind == "leap" then
		runLeap(player, ability, unit)
	elseif ability.kind == "throw" or ability.kind == "bounce" then
		runThrow(player, ability, unit, charge)
	elseif ability.kind == "support" then
		runSupport(ability)
	end
end

function CombatService.start()
	if started then
		return
	end
	started = true

	local ok, reason = Abilities.validate()
	if not ok then
		-- Dilaporkan keras saat boot, bukan dibiarkan jadi kemampuan yang
		-- diam-diam tidak melakukan apa-apa di tengah match.
		warn(string.format("[CombatService] definisi kemampuan rusak: %s", tostring(reason)))
	end

	Remotes.Events.UseAbility.OnServerEvent:Connect(
		function(player: Player, slot: unknown, direction: unknown, charge: unknown)
			onUse(player, slot, direction, charge)
		end
	)

	stepConnection = RunService.Heartbeat:Connect(function(dt: number)
		if #projectiles > 0 then
			stepProjectiles(dt)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		readyAt[player.UserId] = nil
		rootedUntil[player.UserId] = nil
		RateLimit.forget(limiter, player.UserId)

		local index = #projectiles
		while index >= 1 do
			if projectiles[index].ownerId == player.UserId then
				table.remove(projectiles, index)
			end
			index -= 1
		end
	end)
end

function CombatService.stop()
	local connection = stepConnection
	if connection ~= nil then
		connection:Disconnect()
		stepConnection = nil
	end
	started = false
end

-- Dipanggil saat match baru dimulai: cooldown dan proyektil dari match
-- sebelumnya tidak boleh terbawa.
function CombatService.resetCooldowns()
	table.clear(readyAt)
	table.clear(rootedUntil)
	table.clear(projectiles)
end

return CombatService
