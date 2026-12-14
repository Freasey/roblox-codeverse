--!strict
-- Audio.luau — daftar seluruh suara game, satu tempat.
--
-- Modul murni: isinya data dan satu fungsi pemeriksa, tanpa menyentuh
-- SoundService maupun Instance apa pun, jadi Lune bisa me-require-nya di CI.
-- Yang memutar suaranya `clientcommon/AudioPlayer.luau`.
--
-- KENAPA SATU DAFTAR, BUKAN `Instance.new("Sound")` DI TEMPAT MASING-MASING
--
-- Suara punya sifat yang tidak dimiliki efek visual: dia menumpuk. Empat puluh
-- musuh yang kena pukul di frame yang sama menghasilkan empat puluh suara yang
-- berbunyi bersamaan, dan hasilnya bukan "keras" melainkan pecah. Jadi tiap
-- isyarat di bawah punya `cooldown` sendiri, dan jedanya dihormati di satu
-- tempat alih-alih diingat oleh tiap pemanggil.
--
-- TENTANG JALUR `rbxasset://sounds/`
--
-- Jalur itu bukan aset cloud yang perlu diunggah: berkasnya ikut terpasang
-- bersama klien Roblox, jadi selalu ada, tidak bisa kena aturan privasi audio,
-- dan tidak perlu izin siapa pun. Itu yang membuatnya dipilih sebagai isi
-- awal: game-nya berbunyi hari ini juga, bukan nanti setelah seseorang
-- mengunggah sesuatu.
--
-- Tukar `id` mana pun dengan "rbxassetid://<angka>" dari Creator Store kalau
-- ada yang karakternya kurang pas. Yang perlu diubah cuma baris di tabel ini;
-- tidak ada pemanggil yang ikut berubah.

local Audio = {}

export type Cue = {
	-- Jalur aset. Kosong berarti "belum dipilih": AudioPlayer melewatinya
	-- tanpa error, jadi slot yang belum diisi tidak merusak apa pun.
	id: string,
	volume: number,
	-- Rentang nada. Dua angka yang berbeda membuat suara yang sama tidak
	-- terdengar persis sama dua kali berturut-turut -- cara termurah membuat
	-- pukulan yang berulang ratusan kali tidak terasa seperti rekaman.
	pitchMin: number,
	pitchMax: number,
	-- Jeda minimal sebelum isyarat yang SAMA boleh berbunyi lagi, dalam detik.
	cooldown: number,
	-- true = diputar di posisi dunia (mengecil seiring jarak), false = langsung
	-- di telinga pemain. Isyarat antarmuka dan pengumuman selalu false.
	spatial: boolean,
}

local function cue(
	id: string,
	volume: number,
	pitchMin: number,
	pitchMax: number,
	cooldown: number,
	spatial: boolean
): Cue
	return {
		id = id,
		volume = volume,
		pitchMin = pitchMin,
		pitchMax = pitchMax,
		cooldown = cooldown,
		spatial = spatial,
	}
end

-- Efek suara. Nama isyarat dipakai apa adanya oleh pemanggil, jadi mengganti
-- nama di sini berarti mengganti nama di pemanggilnya juga.
Audio.SFX = {
	-- Antarmuka. Volumenya sengaja paling kecil: suara klik yang sekeras suara
	-- tembakan membuat menu terasa berteriak.
	ui_click = cue("rbxasset://sounds/button.wav", 0.3, 1, 1, 0.04, false),
	ui_confirm = cue("rbxasset://sounds/electronicpingshort.wav", 0.4, 1.1, 1.1, 0.08, false),

	-- Pertempuran.
	attack_light = cue("rbxasset://sounds/swoosh.wav", 0.35, 0.95, 1.12, 0.07, false),
	attack_heavy = cue("rbxasset://sounds/swordlunge.wav", 0.45, 0.85, 0.95, 0.15, false),
	-- Dering pendek bernada tinggi, dan itu pilihan tema bukan cuma selera:
	-- yang dipukul pemain adalah malware, jadi umpan baliknya pantas terdengar
	-- elektronik alih-alih seperti tulang patah.
	enemy_hit = cue("rbxasset://sounds/electronicpingshort.wav", 0.22, 1.35, 1.7, 0.05, true),
	enemy_down = cue("rbxasset://sounds/bass.wav", 0.3, 1.15, 1.3, 0.09, true),

	-- Kejadian besar. Cooldown-nya panjang: dua-duanya pengumuman, dan
	-- pengumuman yang berbunyi dua kali terdengar seperti bug.
	core_hit = cue("rbxasset://sounds/bass.wav", 0.5, 0.55, 0.65, 0.45, false),
	wave_start = cue("rbxasset://sounds/electronicpingshort.wav", 0.5, 0.8, 0.8, 1, false),
	boss_spawn = cue("rbxasset://sounds/bass.wav", 0.6, 0.4, 0.45, 2, false),
	match_win = cue("rbxasset://sounds/electronicpingshort.wav", 0.55, 1.5, 1.5, 2, false),
	match_lose = cue("rbxasset://sounds/bass.wav", 0.6, 0.32, 0.35, 2, false),
} :: { [string]: Cue }

-- Musik latar.
--
-- SENGAJA KOSONG, DAN INI BUKAN KELALAIAN. Klien Roblox tidak membawa satu
-- pun berkas musik bawaan -- yang ada cuma efek pendek -- jadi tidak ada
-- jalur `rbxasset://` yang bisa diisikan di sini. Musik harus dipilih orang:
-- dibuka di Creator Store, didengar, baru ID-nya ditempel.
--
-- Yang sudah siap: AudioPlayer memutar slot ini sebagai loop di SoundGroup
-- "Music", volumenya sudah mengikuti slider pengaturan pemain, dan pergantian
-- antar trek sudah dilakukan dengan fade. Jadi mengisi dua baris di bawah
-- dengan "rbxassetid://<angka>" sudah cukup; tidak ada kode yang perlu
-- ditulis.
Audio.MUSIC = {
	-- Diputar di lobby, dari menu utama sampai room.
	menu = cue("", 0.4, 1, 1, 0, false),
	-- Diputar di arena selama match berjalan.
	battle = cue("", 0.35, 1, 1, 0, false),
} :: { [string]: Cue }

-- Lama fade saat musik berganti atau berhenti.
Audio.MUSIC_FADE = 1.2

function Audio.sfx(name: string): Cue?
	return Audio.SFX[name]
end

function Audio.music(name: string): Cue?
	return Audio.MUSIC[name]
end

-- Dipanggil unit test. Yang dijaga bukan isi selera (tidak ada tes yang bisa
-- menilai apakah sebuah suara cocok), melainkan angka yang kalau salah
-- menghasilkan bunyi rusak: volume di luar 0..1 dipotong engine tanpa
-- pemberitahuan, nada nol membuat suara tidak pernah selesai, dan rentang nada
-- terbalik membuat `math.random` melempar error saat isyarat itu dipakai --
-- error yang baru muncul di tengah match, bukan saat boot.
function Audio.validate(): (boolean, string?)
	for _, group in { Audio.SFX, Audio.MUSIC } do
		for name, entry in group do
			if entry.volume <= 0 or entry.volume > 1 then
				return false, string.format("%s: volume %.2f di luar 0..1", name, entry.volume)
			end
			if entry.pitchMin <= 0 or entry.pitchMax <= 0 then
				return false, string.format("%s: nada harus lebih besar dari nol", name)
			end
			if entry.pitchMin > entry.pitchMax then
				return false, string.format("%s: rentang nada terbalik", name)
			end
			if entry.cooldown < 0 then
				return false, string.format("%s: cooldown negatif", name)
			end
		end
	end
	return true, nil
end

return Audio
