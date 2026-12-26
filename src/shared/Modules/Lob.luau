--!strict
-- Lob.luau — rencana satu lemparan melambung.
--
-- Dipakai server (yang memutuskan) dan client (garis bidik). Satu rumus untuk
-- keduanya, supaya garisnya tidak bisa menunjuk tempat yang berbeda dari
-- tempat bomnya benar-benar jatuh.

local ArenaLayout = require("./ArenaLayout")
local Balance = require("./Balance")
local HitTest = require("./HitTest")

local Lob = {}

-- Dinding arena setebal 2 stud, jadi permukaan dalamnya 1 stud dari sumbunya.
Lob.WALL_INSIDE = ArenaLayout.WALL_EXTENT - 1

export type Plan = {
	total: number, -- jauh lintasan seandainya tidak ada dinding
	reach: number, -- jauh yang benar-benar ditempuh
	apex: number,
}

-- (x, z) titik berangkat, (lookX, lookY, lookZ) arah bidik yang sudah
-- dinormalisasi. Sudut tengadah mengatur jarak, dinding memotongnya, dan apa
-- pun yang kena di tengah jalan diurus server, bukan rencana ini.
function Lob.plan(x: number, z: number, lookX: number, lookY: number, lookZ: number): Plan
	local total = HitTest.lobDistance(
		lookY,
		Balance.LOB_MIN_DISTANCE,
		Balance.LOB_MAX_DISTANCE,
		Balance.LOB_LOW_PITCH,
		Balance.LOB_HIGH_PITCH
	)
	return {
		total = total,
		reach = math.min(total, HitTest.distanceToBounds(x, z, lookX, lookZ, Lob.WALL_INSIDE)),
		apex = math.min(total * Balance.LOB_APEX_RATIO, Balance.LOB_APEX_MAX),
	}
end

-- Tinggi benda relatif terhadap titik berangkatnya setelah menempuh `along`.
function Lob.rise(plan: Plan, along: number): number
	return HitTest.lobHeight(along, plan.total, Balance.LOB_START_HEIGHT, plan.apex)
		- Balance.LOB_START_HEIGHT
end

return Lob
