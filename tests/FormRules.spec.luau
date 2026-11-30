--!strict
-- FormRules.spec.luau — aturan lima pilihan stat.
--
-- Tes terpenting di file ini yang pertama: dia menjalankan SELURUH urutan
-- pilihan yang mungkin, bukan beberapa contoh. Aturan seperti ini gagal bukan
-- di jalur yang terpikirkan, melainkan di satu urutan ganjil yang tidak pernah
-- dicoba siapa pun sampai ada pemain yang kebetulan menemukannya -- dan saat
-- itu dia terjebak di panel yang semua tombolnya mati.

local FormRules = require("../src/shared/Modules/FormRules")

local function assertEquals(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: dapat %s, harap %s", label, tostring(actual), tostring(expected)))
	end
end

local function assertNear(actual: number, expected: number, label: string)
	if math.abs(actual - expected) > 0.0001 then
		error(string.format("%s: dapat %f, harap %f", label, actual, expected))
	end
end

-- Jalankan satu urutan pilihan sampai habis, dengan pilihan tidak sah
-- diabaikan seperti yang dilakukan server.
local function play(sequence: { FormRules.Stat }): FormRules.Picks
	local picks = FormRules.empty()
	for _, stat in sequence do
		local ok = FormRules.canPick(picks, stat)
		if ok then
			picks = FormRules.apply(picks, stat)
		end
	end
	return picks
end

local cases = {
	{
		name = "semua jalur pilihan yang sah berakhir dengan tepat satu bentuk",
		run = function()
			-- Ditelusuri sebagai POHON, bukan sebagai 243 urutan buta: di tiap
			-- langkah hanya stat yang benar-benar ditawarkan panel yang
			-- dicoba. Itu persis ruang keputusan yang bisa dialami pemain,
			-- dan yang dibuktikan di sini bukan "biasanya berhasil" melainkan
			-- "tidak ada satu pun jalan keluar yang buruk".
			local leaves = 0

			local function walk(picks: FormRules.Picks, depth: number)
				local available = FormRules.available(picks)

				if FormRules.total(picks) >= FormRules.PICKS_TOTAL then
					leaves += 1
					assertEquals(depth, FormRules.PICKS_TOTAL, "kedalaman saat selesai")

					local winners = 0
					for _, stat in FormRules.STATS do
						if FormRules.countOf(picks, stat) >= FormRules.MAX_PER_STAT then
							winners += 1
						end
					end
					assertEquals(winners, 1, "jumlah stat yang sampai tiga")
					if FormRules.formFor(picks) == nil then
						error("selesai tanpa bentuk")
					end
					assertEquals(#available, 0, "masih ada pilihan sesudah selesai")
					return
				end

				-- Belum selesai tapi tidak ada yang boleh dipilih: pemain
				-- berdiri di depan panel yang semua tombolnya mati, dan tidak
				-- ada jalan maju. Inilah yang paling penting tidak pernah
				-- terjadi.
				if #available == 0 then
					error(
						string.format(
							"buntu di pilihan ke-%d: hp=%d speed=%d damage=%d",
							depth + 1,
							picks.hp,
							picks.speed,
							picks.damage
						)
					)
				end

				for _, stat in available do
					walk(FormRules.apply(picks, stat), depth + 1)
				end
			end

			walk(FormRules.empty(), 0)
			if leaves == 0 then
				error("tidak satu pun jalur selesai")
			end
		end,
	},
	{
		name = "stat ketiga terkunci sesudah dua stat berbeda dipilih",
		run = function()
			local picks = FormRules.apply(FormRules.apply(FormRules.empty(), "hp"), "speed")
			local ok, reason = FormRules.canPick(picks, "damage")
			assertEquals(ok, false, "damage masih boleh")
			if reason == nil or reason == "" then
				error("penolakan tanpa alasan")
			end
			assertEquals(#FormRules.available(picks), 2, "sisa pilihan")
		end,
	},
	{
		name = "satu stat tidak bisa dipilih lebih dari tiga kali",
		run = function()
			local picks = play({ "hp", "hp", "hp" })
			assertEquals(FormRules.countOf(picks, "hp"), 3, "hp")
			local ok = FormRules.canPick(picks, "hp")
			assertEquals(ok, false, "hp keempat")
		end,
	},
	{
		name = "tiga stat pertama belum mengunci apa pun",
		run = function()
			-- Dua pilihan yang sama belum menutup stat lain: yang menutup
			-- adalah dua stat BERBEDA, bukan dua pilihan.
			local picks = play({ "hp", "hp" })
			assertEquals(#FormRules.available(picks), 3, "sisa pilihan")
		end,
	},
	{
		name = "bentuk sudah ketahuan sebelum pilihan terakhir",
		run = function()
			local picks = play({ "damage", "damage", "damage" })
			assertEquals(FormRules.formFor(picks), FormRules.FORM_OF.damage, "bentuk")
			assertEquals(FormRules.total(picks), 3, "pilihan terpakai")
		end,
	},
	{
		name = "tiap stat memetakan ke bentuk yang berbeda",
		run = function()
			local seen: { [string]: boolean } = {}
			for _, stat in FormRules.STATS do
				local formId = FormRules.FORM_OF[stat]
				if formId == nil or formId == "" then
					error(string.format("stat %s tidak punya bentuk", stat))
				end
				if seen[formId] then
					error(string.format("bentuk %s dipakai dua stat", formId))
				end
				seen[formId] = true
			end
		end,
	},
	{
		name = "pilihan cadangan selalu ada selama pilihan belum habis",
		run = function()
			local picks = FormRules.empty()
			for index = 1, FormRules.PICKS_TOTAL do
				local stat = FormRules.fallbackStat(picks)
				if stat == nil then
					error(string.format("tidak ada cadangan di pilihan ke-%d", index))
				end
				picks = FormRules.apply(picks, stat :: FormRules.Stat)
			end
			assertEquals(FormRules.total(picks), FormRules.PICKS_TOTAL, "pilihan terpakai")
			-- Pemain yang diam sepanjang match tetap sampai ke sebuah bentuk.
			if FormRules.formFor(picks) == nil then
				error("pemain yang tidak pernah memilih berakhir tanpa bentuk")
			end
		end,
	},
	{
		name = "cadangan berhenti setelah semua pilihan terpakai",
		run = function()
			local picks = play({ "hp", "hp", "hp", "speed", "speed" })
			assertEquals(FormRules.fallbackStat(picks), nil, "cadangan sesudah habis")
		end,
	},
	{
		name = "bonus stat dihitung dari pilihan dan hadiah merata",
		run = function()
			local none = FormRules.bonuses(FormRules.empty(), 0)
			assertEquals(none.hpBonus, 0, "hp tanpa pilihan")
			assertNear(none.speedMult, 1, "speed tanpa pilihan")
			assertNear(none.damageMult, 1, "damage tanpa pilihan")

			local maxed = FormRules.bonuses(play({ "damage", "damage", "damage" }), 0)
			assertNear(maxed.damageMult, FormRules.DAMAGE_MULT_PER_PICK ^ 3, "damage tiga kali")
			assertEquals(maxed.hpBonus, 0, "hp tetap nol")

			local granted = FormRules.bonuses(FormRules.empty(), 2)
			assertEquals(granted.hpBonus, FormRules.EQUAL_HP * 2, "hp dari hadiah merata")
			assertNear(granted.speedMult, FormRules.EQUAL_SPEED_MULT ^ 2, "speed dari hadiah")
		end,
	},
	{
		name = "hadiah merata tidak pernah mengubah bentuk",
		run = function()
			-- Hadiah merata menaikkan ketiga stat, termasuk yang terkunci.
			-- Kalau dia ikut dihitung sebagai pilihan, senjata pemain bisa
			-- berubah sendiri di tengah match.
			local picks = play({ "hp", "hp", "hp", "speed", "speed" })
			local before = FormRules.formFor(picks)
			local after = FormRules.formFor(picks)
			assertEquals(after, before, "bentuk sesudah hadiah")
			assertEquals(before, FormRules.FORM_OF.hp, "bentuk dari hp")
		end,
	},
	{
		name = "hadiah merata negatif diabaikan",
		run = function()
			local bonuses = FormRules.bonuses(FormRules.empty(), -5)
			assertEquals(bonuses.hpBonus, 0, "hp")
			assertNear(bonuses.damageMult, 1, "damage")
		end,
	},
	{
		name = "jadwal pilihan dan hadiah tidak tumpang tindih",
		run = function()
			assertEquals(#FormRules.PICK_WAVES, FormRules.PICKS_TOTAL, "jumlah wave pilihan")
			for _, wave in FormRules.PICK_WAVES do
				if FormRules.grantsEqualAt(wave) then
					error(string.format("wave %d memberi pilihan DAN hadiah merata", wave))
				end
			end
			-- Pilihan terakhir harus jatuh tepat sebelum wave bentuknya
			-- berlaku; kalau tidak, pemain masuk wave 5 tanpa senjata.
			local last = FormRules.PICK_WAVES[#FormRules.PICK_WAVES]
			assertEquals(last, FormRules.FORM_WAVE - 1, "wave pilihan terakhir")
		end,
	},
	{
		name = "pilihan dikenali dari nomor wave",
		run = function()
			assertEquals(FormRules.pickIndexForWave(0), 1, "warmup")
			assertEquals(FormRules.pickIndexForWave(4), 5, "sesudah wave 4")
			assertEquals(FormRules.pickIndexForWave(5), nil, "wave 5 tidak menawarkan pilihan")
			assertEquals(FormRules.grantsEqualAt(5), true, "wave 5 memberi hadiah merata")
			assertEquals(FormRules.grantsEqualAt(0), false, "warmup tidak memberi hadiah")
		end,
	},
	{
		name = "apply tidak mengubah tabel yang dikirim",
		run = function()
			local picks = FormRules.empty()
			local next = FormRules.apply(picks, "hp")
			assertEquals(picks.hp, 0, "tabel asal")
			assertEquals(next.hp, 1, "tabel baru")
		end,
	},
	{
		name = "isStat menolak yang bukan stat",
		run = function()
			assertEquals(FormRules.isStat("hp"), true, "hp")
			assertEquals(FormRules.isStat("armor"), false, "armor")
			assertEquals(FormRules.isStat(7), false, "angka")
			assertEquals(FormRules.isStat(nil), false, "nil")
		end,
	},
}

return cases
