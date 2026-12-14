-- Audio.spec.luau — daftar isyarat suara.
--
-- Tidak ada tes yang bisa menilai apakah sebuah suara terdengar enak. Yang
-- dijaga di sini angka-angka yang kalau salah menghasilkan bunyi rusak atau
-- error di tengah match, dan kelengkapan isyarat yang sudah dipanggil kode.

local Audio = require("../src/shared/Modules/Audio")

local cases = {}

table.insert(cases, {
	name = "validate() lolos dengan daftar yang di-ship",
	run = function()
		local ok, err = Audio.validate()
		assert(ok, tostring(err))
	end,
})

-- Isyarat yang dipanggil kode tapi tidak ada di daftar akan diam selamanya
-- tanpa satu pun error: `AudioPlayer.play` memang sengaja melewati nama yang
-- tidak dikenal, supaya satu salah ketik tidak menghentikan pertempuran. Harga
-- dari keputusan itu dibayar di sini.
table.insert(cases, {
	name = "tiap isyarat yang dipanggil kode ada di daftar",
	run = function()
		local used = {
			"ui_click",
			"ui_confirm",
			"attack_light",
			"attack_heavy",
			"enemy_hit",
			"enemy_down",
			"core_hit",
			"wave_start",
			"boss_spawn",
			"match_win",
			"match_lose",
		}
		for _, name in used do
			assert(Audio.sfx(name) ~= nil, string.format("isyarat %s tidak ada", name))
		end
	end,
})

table.insert(cases, {
	name = "isyarat yang tidak dikenal mengembalikan nil",
	run = function()
		assert(Audio.sfx("tidak_ada") == nil)
		assert(Audio.music("tidak_ada") == nil)
	end,
})

-- Suara pertempuran berbunyi puluhan kali per wave. Yang tanpa cooldown akan
-- menumpuk jadi satu derau saat empat puluh musuh kena di frame yang sama.
table.insert(cases, {
	name = "isyarat pertempuran punya cooldown",
	run = function()
		for _, name in { "enemy_hit", "enemy_down", "attack_light", "attack_heavy" } do
			local cue = Audio.sfx(name) :: any
			assert(cue.cooldown > 0, string.format("%s: tanpa cooldown", name))
		end
	end,
})

-- Pengumuman tidak boleh mengecil karena jarak: pemain di ujung lane harus
-- tetap mendengar Core-nya kena.
table.insert(cases, {
	name = "pengumuman dan suara antarmuka tidak berposisi",
	run = function()
		for _, name in
			{
				"ui_click",
				"ui_confirm",
				"core_hit",
				"wave_start",
				"boss_spawn",
				"match_win",
				"match_lose",
			}
		do
			local cue = Audio.sfx(name) :: any
			assert(cue.spatial == false, string.format("%s: seharusnya tidak berposisi", name))
		end
	end,
})

-- Dua slot musik memang boleh kosong (klien Roblox tidak membawa musik
-- bawaan), tapi strukturnya harus tetap utuh supaya mengisi ID-nya nanti cukup
-- satu baris.
table.insert(cases, {
	name = "slot musik ada untuk menu dan battle",
	run = function()
		for _, name in { "menu", "battle" } do
			local cue = Audio.music(name)
			assert(cue ~= nil, string.format("slot musik %s hilang", name))
			assert((cue :: any).volume > 0, string.format("slot musik %s volumenya nol", name))
		end
	end,
})

return cases
