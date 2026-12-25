-- Menumpahkan gerakan serangan yang SEBENARNYA ke moves.js untuk gerakan.html.
--
-- Tidak ada satu sudut pun yang dikarang di sini: nama gerakan dari
-- `Poses.moveFor`, sudutnya dari `Poses.solve` + `Poses.attack`, dan
-- peredamannya `Poses.blend`, urutan yang sama dengan
-- CharacterAnimatorController, disimulasikan 60 fps.
--
--   lune run tools/weapon-preview/dump_moves
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local Abilities: any = require("../../src/shared/Modules/Abilities")
local Families: any = require("../../src/shared/Modules/Families")
local Poses: any = require("../../src/shared/Modules/Poses")

local env = {
	Vector3 = {
		new = function(x: number?, y: number?, z: number?)
			return { X = x or 0, Y = y or 0, Z = z or 0 }
		end,
	},
	Color3 = {
		fromRGB = function(r: number, g: number, b: number)
			return { R = r, G = g, B = b }
		end,
	},
	string = string,
	table = table,
	math = math,
	type = type,
	pairs = pairs,
	ipairs = ipairs,
	assert = assert,
	error = error,
}
local Visuals: any = luau.load(
	fs.readFile("src/shared/Modules/WeaponVisuals.luau"),
	{ environment = env, injectGlobals = false }
)()

local FPS = 60
local LEAD, TAIL = 12, 24

local function simulate(move: string, hold: number, shots: number, interval: number)
	local current = {}
	for _, name in Poses.JOINTS do
		current[name] = table.clone(Poses.solve("idle", 0, 0)[name])
	end
	local duration = Poses.attackDuration(move)
	local active = if hold > 0 then hold else duration
	local gap = math.ceil(interval * FPS)
	local linger = if Poses.aimRest(move) then math.ceil(Poses.AIM_LINGER * FPS) else 0
	local total = LEAD + (shots - 1) * gap + math.ceil(active * FPS) + linger + TAIL
	local aimLeft = 0
	local frames, marks = {}, {}
	local t, left = 1, 0
	local dt = 1 / FPS
	for frame = 1, total do
		local target = Poses.solve("idle", 0, 0)
		local since = frame - LEAD
		if since == 0 or (shots > 1 and since > 0 and since % gap == 0 and since / gap < shots) then
			t, left = 0, hold
		end
		local attacking = {}
		local mark = -1
		if t < 1 then
			aimLeft = Poses.AIM_LINGER
			t += dt / duration
			if left > 0 then
				left -= dt
				t = if left > 0 then t % 1 else 1
			end
			mark = math.min(t, 1)
			for name, value in Poses.attack(move, t) do
				target[name] = value
				attacking[name] = true
			end
		elseif aimLeft > 0 then
			aimLeft -= dt
			local rest = Poses.aimRest(move)
			if rest then
				for name, value in rest do
					target[name] = value
					attacking[name] = true
				end
			end
		end
		local out = {}
		for _, name in Poses.JOINTS do
			local rate = if attacking[name] then Poses.ATTACK_BLEND_RATE else Poses.BLEND_RATE
			Poses.blend(name, current[name], target[name], dt, rate)
			local v = current[name]
			local row = {}
			for i, n in { v[1], v[2], v[3], v[5] } do
				row[i] = math.round(n * 1000) / 1000
			end
			table.insert(out, row)
		end
		table.insert(frames, out)
		table.insert(marks, mark)
	end
	return frames, marks
end

local weapons = {}
for _, familyId in Families.ORDER do
	local ids = { Families.starterOf(familyId) }
	for _, id in Families.formsOf(familyId) do
		table.insert(ids, id)
	end
	for _, id in ids do
		local visual: any = Visuals.get(id)
		local pieces = {}
		for _, p in visual.pieces do
			local r = p.rotation
			table.insert(pieces, {
				shape = p.shape,
				size = { p.size.X, p.size.Y, p.size.Z },
				offset = { p.offset.X, p.offset.Y, p.offset.Z },
				rotation = if r then { r.X, r.Y, r.Z } else { 0, 0, 0 },
				color = { p.color.R, p.color.G, p.color.B },
				neon = p.material == "Neon",
			})
		end
		local skills = {}
		for _, slot in Abilities.SLOTS do
			local a: any = Abilities.get(id, slot)
			local hold = if a.tickSeconds and a.channelSeconds
				then (a.windup or 0) + a.channelSeconds
				else 0
			local move = Poses.moveFor(a.kind, slot, id, hold > 0)
			-- Serangan ringan jarak jauh diperlihatkan seperti tombolnya ditekan
			-- terus: beberapa tembakan berjeda cooldown.
			local shots = if slot == "light" and visual.kind == "ranged" and a.cooldown <= 1.2 then 4 else 1
			local interval = math.max(a.cooldown, Poses.attackDuration(move))
			local frames, marks = simulate(move, hold, shots, interval)
			table.insert(skills, {
				slot = slot,
				name = a.name,
				hint = a.hint,
				move = move,
				hold = hold,
				seconds = Poses.attackDuration(move),
				frames = frames,
				marks = marks,
			})
		end
		table.insert(weapons, {
			id = id,
			name = visual.name,
			family = familyId,
			kind = visual.kind,
			muzzle = { visual.muzzle.X, visual.muzzle.Y, visual.muzzle.Z },
			pieces = pieces,
			skills = skills,
		})
	end
end

fs.writeFile(
	"tools/weapon-preview/moves.js",
	"window.MOVES=" .. serde.encode("json", { joints = Poses.JOINTS, weapons = weapons }) .. ";\n"
)
print(`{#weapons} senjata -> tools/weapon-preview/moves.js`)
