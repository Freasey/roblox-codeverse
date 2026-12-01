-- Menumpahkan WEAPONS dari WeaponVisuals.luau dan kemampuan dari
-- Abilities.luau ke weapons.js, supaya harness pratinjau (index.html di
-- folder ini) membaca data yang SAMA dengan yang dirakit server, bukan
-- salinan yang bisa melenceng.
--
-- Hasilnya SENGAJA tidak di-commit (lihat .gitignore): file hasil dump yang
-- ikut masuk repo persis jadi sumber kebenaran kedua yang mau dihindari
-- seluruh alat ini.
--
-- Jalankan dari akar repo:
--   lune run tools/weapon-preview/dump_weapons
--
-- Modulnya tidak di-require biasa: Vector3/Color3 adalah global Roblox yang
-- tidak ada di Lune, dan global yang dipasang di script ini tidak terlihat
-- oleh modul yang di-require. Jadi sumbernya dimuat lewat @lune/luau dengan
-- environment yang sudah berisi shim kedua datatype itu.
local serde = require("@lune/serde")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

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
	tostring = tostring,
	pairs = pairs,
	ipairs = ipairs,
	assert = assert,
	error = error,
	select = select,
	next = next,
}

local source = fs.readFile("src/shared/Modules/WeaponVisuals.luau")
local chunk = luau.load(source, { environment = env, injectGlobals = false })
local WeaponVisuals: any = chunk()

-- Hanya empat bentuk keluarga Wrench: itu yang punya kemampuan di
-- Abilities.luau, dan itu yang sedang dirancang.
local ids = {
	"weapon_starter",
	"weapon_hammer",
	"weapon_rod",
	"weapon_shield",
}

-- Abilities.luau juga modul murni tanpa require, jadi bisa dimuat dengan
-- environment yang sama. Nama dan timing gerakan diambil dari sini supaya
-- pratinjau tidak mengarang kemampuan yang tidak ada di game.
local abilitySource = fs.readFile("src/shared/Modules/Abilities.luau")
local Abilities: any = luau.load(abilitySource, { environment = env, injectGlobals = false })()
local SLOTS = { "light", "heavy", "ranged", "support" }

local out = {}
for _, id in ids do
	local w: any = WeaponVisuals.get(id)
	if w == nil then
		continue
	end
	local pieces = {}
	for _, p in w.pieces do
		local rot = p.rotation
		table.insert(pieces, {
			name = p.name,
			shape = p.shape,
			size = { p.size.X, p.size.Y, p.size.Z },
			offset = { p.offset.X, p.offset.Y, p.offset.Z },
			rotation = if rot ~= nil then { rot.X, rot.Y, rot.Z } else { 0, 0, 0 },
			color = { p.color.R, p.color.G, p.color.B },
			material = p.material,
			transparency = p.transparency or 0,
		})
	end
	local abilities = {}
	for _, slot in SLOTS do
		local a: any = Abilities.get(w.id, slot)
		if a ~= nil then
			-- Bentuk area serangan ikut diangkut, bukan dikarang ulang di
			-- halaman: `arcCos` kosinus SETENGAH sudut kerucut (makin kecil
			-- makin lebar), `range` panjang kerucut untuk arc/push dan
			-- jari-jari untuk spin, `slamRadius` lingkaran hantaman lompat.
			table.insert(abilities, {
				slot = slot,
				id = a.id,
				name = a.name,
				kind = a.kind,
				hint = a.hint,
				cooldown = a.cooldown,
				windup = a.windup or 0,
				range = a.range,
				maxTargets = a.maxTargets,
				damageMult = a.damageMult,
				arcCos = a.arcCos,
				slamRadius = a.slamRadius,
				pushStuds = a.pushStuds,
				leapSeconds = a.leapSeconds,
				channelSeconds = a.channelSeconds,
			})
		end
	end

	table.insert(out, {
		abilities = abilities,
		id = w.id,
		name = w.name,
		kind = w.kind,
		muzzle = { w.muzzle.X, w.muzzle.Y, w.muzzle.Z },
		pieces = pieces,
	})
end

local ok, err = WeaponVisuals.validate({})
local payload = { weapons = out, validate = { ok = ok, err = err or "" } }
local dir = process.args[1] or "tools/weapon-preview"
local json = serde.encode("json", payload, true)

-- Dua berkas dari satu dump. JSON-nya untuk dibaca manusia waktu angkanya
-- dicurigai; .js-nya karena halaman yang dibuka dari file:// tidak boleh
-- fetch() tetangganya sendiri, jadi datanya harus masuk lewat <script>.
fs.writeFile(dir .. "/weapons.json", json)
fs.writeFile(dir .. "/weapons.js", "window.WEAPON_DATA=" .. json .. ";\n")
print(string.format("%d senjata -> %s/weapons.js (validate ok=%s %s)", #out, dir, tostring(ok), tostring(err)))
