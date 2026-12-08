--!strict
-- WeaponLore.luau — arti IT di balik tiap senjata.
--
-- CONCEPT.md menyebut game ini punya sisi edukasi, dan sejauh ini sisi itu
-- cuma muncul sekali: kartu info setelah boss kalah. Senjata tidak pernah
-- menjelaskan dirinya, padahal nama-namanya BUKAN hiasan -- Patch, Hotfix,
-- Debug, Firewall semuanya istilah yang dipakai tim IT setiap hari.
--
-- Yang ditulis di sini bukan deskripsi senjata. Statistiknya sudah ada di
-- `Abilities.luau` dan pemain melihatnya di bar kemampuan. Yang di sini
-- jawaban untuk pertanyaan lain: benda ini sebenarnya apa di dunia nyata, dan
-- kenapa dia dihitung sebagai SOLUSI, bukan sekadar alat.
--
-- Teksnya data statis yang identik di server dan client, jadi dia tinggal di
-- Shared dan dibaca langsung client. Tidak ada remote: mengirim paragraf yang
-- sudah ada di kedua sisi cuma menambah trafik tanpa menambah informasi.
-- Alasan yang sama dipakai kartu info boss.

local WeaponLore = {}

export type Entry = {
	-- Kutipan yang dipakai layar Evolusi untuk bentuk yang belum pernah
	-- dipegang. Bukan petunjuk langkah demi langkah: dia menyebut WATAK stat
	-- yang membukanya, bukan berapa kali harus dipilih.
	--
	-- Sengaja tanpa angka. Petunjuk berangka harus dihitung dari `FormRules`
	-- supaya tidak basi, dan yang dihitung selalu berbunyi seperti instruksi
	-- -- yang justru menghapus seluruh rasa penasarannya.
	quote: string,
	-- Istilah IT-nya, bukan nama senjatanya. Nama senjata datang dari
	-- `Abilities.nameOf`, dan menulisnya dua kali berarti suatu hari keduanya
	-- berbeda.
	term: string,
	real: string,
	solution: string,
	fact: string,
}

local ENTRIES: { [string]: Entry } = {
	weapon_starter = {
		quote = '"Yang paling sering menyelamatkan bukan yang paling hebat. Cuma yang paling rajin."',
		term = "Patch — tambalan kode",
		real = "Patch adalah potongan kode yang ditempelkan ke perangkat lunak "
			.. "yang sudah berjalan, untuk menutup celah keamanan atau memperbaiki "
			.. "bug, tanpa menulis ulang seluruh programnya. Mengurusnya adalah "
			.. "pekerjaan rutin bernama patch management: memantau pengumuman "
			.. "kerentanan, menguji tambalannya, lalu memasangnya ke semua mesin.",
		solution = "Malware hampir selalu masuk lewat lubang yang SUDAH diketahui "
			.. "dan SUDAH ada tambalannya. Menambal menutup pintunya sebelum ada "
			.. "yang mengetuk — jauh lebih murah daripada membersihkan mesin yang "
			.. "sudah terinfeksi. Itu sebabnya ini senjata pertamamu: bukan yang "
			.. "paling kuat, tapi yang paling sering menyelamatkan.",
		fact = "WannaCry melumpuhkan ratusan ribu komputer pada Mei 2017 lewat "
			.. "celah bernama EternalBlue. Microsoft sudah merilis tambalannya dua "
			.. "bulan sebelumnya. Yang kena adalah mesin yang belum menambal.",
	},

	weapon_hammer = {
		quote = '"Tidak semua hal perlu dimengerti dulu. Sebagian cuma perlu dipukul lebih keras, sekarang juga."',
		term = "Hotfix — perbaikan darurat",
		real = "Hotfix adalah perbaikan yang dikirim DI LUAR jadwal rilis, "
			.. "biasanya untuk satu masalah yang sedang merusak sesuatu saat itu "
			.. "juga. Namanya dari kata 'hot': sistemnya masih panas, masih "
			.. "melayani pengguna, dan tidak boleh dimatikan dulu.",
		solution = "Dia menghentikan kerusakan yang SEDANG berlangsung, bukan "
			.. "mencegahnya. Harganya nyata: waktu pengujiannya pendek, jadi hotfix "
			.. "bisa membawa masalah baru yang belum sempat ketahuan. Itu sebabnya "
			.. "di sini dia memukul paling keras tapi paling jarang.",
		fact = "Banyak tim punya aturan tak tertulis: jangan rilis hotfix hari "
			.. "Jumat. Kalau dia ternyata membawa masalah baru, yang menanggungnya "
			.. "adalah akhir pekan seluruh tim.",
	},

	weapon_rod = {
		quote = '"Bug tidak pernah lari. Yang lari waktunya — jadi aku yang harus lebih cepat dari dia."',
		term = "Debugging — menelusuri cacat",
		real = "Debugging adalah mencari SEBAB sebuah program berperilaku salah, "
			.. "bukan menutupi gejalanya. Alatnya tiga: breakpoint untuk membekukan "
			.. "program tepat di satu baris, step untuk menjalankannya satu langkah "
			.. "demi satu langkah, dan log untuk membaca jejaknya setelah kejadian "
			.. "lewat.",
		solution = "Serangan yang tidak dipahami akan kembali dengan wajah lain. "
			.. "Menemukan akarnya membuat satu perbaikan menutup banyak gejala "
			.. "sekaligus. Caranya cepat, kecil, dan berulang — persis seperti "
			.. "serangan senjata ini.",
		fact = "Kata 'bug' sudah dipakai jauh sebelum ada komputer, tapi yang "
			.. "membuatnya terkenal catatan tahun 1947 di tim Grace Hopper: seekor "
			.. "ngengat tersangkut di relay Harvard Mark II, ditempel di buku log "
			.. "dengan tulisan 'first actual case of bug being found'.",
	},

	weapon_shield = {
		quote = '"Aku tidak perlu menang. Aku cuma perlu masih berdiri waktu mereka kehabisan cara."',
		term = "Firewall — penyaring lalu lintas",
		real = "Firewall memeriksa tiap paket data yang masuk dan keluar jaringan, "
			.. "lalu memutuskan lolos atau ditolak berdasarkan aturan: datang dari "
			.. "alamat mana, menuju port berapa, memakai protokol apa. Namanya dari "
			.. "dinding tahan api di gedung — dia tidak memadamkan api, dia menahannya "
			.. "supaya tidak menyeberang.",
		solution = "Dia menahan ancaman SEBELUM sampai ke mesin, bukan menyembuhkan "
			.. "setelah masuk. Murah, otomatis, dan bekerja terus tanpa diminta. "
			.. "Batasnya juga jelas: dia tidak berguna untuk ancaman yang sudah "
			.. "berada di dalam jaringan.",
		fact = "Aturan firewall yang paling aman dimulai dari 'tolak semuanya', "
			.. "lalu membuka satu per satu yang memang dibutuhkan. Yang dimulai dari "
			.. "'izinkan semuanya' hampir selalu lupa menutup sesuatu.",
	},
}

function WeaponLore.get(weaponId: string): Entry?
	return ENTRIES[weaponId]
end

function WeaponLore.has(weaponId: string): boolean
	return ENTRIES[weaponId] ~= nil
end

-- Dipanggil test. Panjang teks ikut diperiksa karena panel yang menampungnya
-- berukuran tetap: paragraf yang tumbuh dua kali lipat tidak memunculkan error
-- apa pun, dia cuma terpotong di tepi bawah tanpa ada yang tahu.
WeaponLore.MAX_PARAGRAPH = 460

function WeaponLore.validate(): (boolean, string?)
	for id, entry in ENTRIES do
		if entry.term == "" then
			return false, string.format("%s: istilah kosong", id)
		end
		if #entry.quote < 30 or #entry.quote > 180 then
			return false, string.format("%s: kutipan %d karakter", id, #entry.quote)
		end
		for field, text in
			{ real = entry.real, solution = entry.solution, fact = entry.fact } :: { [string]: string }
		do
			if #text < 40 then
				return false, string.format("%s.%s terlalu pendek", id, field)
			end
			if #text > WeaponLore.MAX_PARAGRAPH then
				return false,
					string.format(
						"%s.%s %d karakter, batas %d",
						id,
						field,
						#text,
						WeaponLore.MAX_PARAGRAPH
					)
			end
		end
	end
	return true, nil
end

return WeaponLore
