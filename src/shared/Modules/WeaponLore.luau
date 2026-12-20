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

	-- KELUARGA PISTOL

	weapon_ranged = {
		quote = '"Aku tidak menembak musuhnya. Aku menembak satu paket, lalu menunggu jawabannya."',
		term = "Packet — satuan kiriman data",
		real = "Data tidak pernah dikirim sebagai satu benda utuh. Dia dipotong jadi "
			.. "paket-paket kecil, masing-masing membawa alamat tujuan dan nomor "
			.. "urut, lalu dirakit kembali di ujung sana. Ping, perkakas paling "
			.. "sederhana di dunia jaringan, cuma mengirim satu paket kecil dan "
			.. "menunggu jawabannya: kamu hidup, dan berapa lama perjalanannya.",
		solution = "Memotong kiriman jadi paket berarti satu potongan yang hilang "
			.. "cukup dikirim ulang sendirian, bukan seluruh berkasnya. Itu yang "
			.. "membuat jaringan tetap bekerja di atas sambungan yang buruk. Dan "
			.. "karena tiap paket bisa diperiksa satu per satu, dia juga yang "
			.. "membuat firewall mungkin ada.",
		fact = "Nama 'ping' diambil dari bunyi sonar kapal selam. Mike Muuss "
			.. "menulisnya dalam satu malam pada 1983 untuk menelusuri satu masalah "
			.. "jaringan, dan sampai hari ini dia masih perkakas pertama yang "
			.. "dibuka orang saat ada yang mati.",
	},

	weapon_magnum = {
		quote = '"Yang paling berbahaya bukan serangan paling kuat. Yang belum punya nama."',
		term = "Zero-day — celah tanpa tambalan",
		real = "Zero-day adalah kerentanan yang belum diketahui pembuat perangkat "
			.. "lunaknya sendiri, jadi belum ada tambalan untuknya dan tidak ada "
			.. "pembaruan yang bisa menutupnya. Namanya dari jumlah hari yang "
			.. "dimiliki pembela untuk bersiap: nol. Pertahanan berlapis tidak "
			.. "menutupnya, cuma membuat akibatnya lebih kecil.",
		solution = "Justru karena dia tidak bisa ditambal, dia yang membenarkan "
			.. "semua pertahanan lain yang terlihat berlebihan: hak akses sekecil "
			.. "mungkin, jaringan yang dipisah-pisah, cadangan yang terputus dari "
			.. "jaringan. Semuanya dirancang untuk hari ketika satu lubang yang "
			.. "tidak kamu ketahui memang terbuka.",
		fact = "Stuxnet, yang merusak mesin pengaya uranium di Iran pada 2010, "
			.. "memakai empat zero-day Windows sekaligus. Satu saja sudah langka dan "
			.. "mahal; empat dalam satu perangkat lunak belum pernah terlihat "
			.. "sebelum atau sesudahnya.",
	},

	weapon_repeater = {
		quote = '"Aku tidak perlu pintar. Aku cuma perlu tidak pernah berhenti."',
		term = "Brute force — mencoba semua kemungkinan",
		real = "Serangan brute force tidak menebak dengan cerdik. Dia mencoba setiap "
			.. "kombinasi satu per satu sampai ada yang cocok, ribuan percobaan per "
			.. "detik. Variannya, dictionary attack, mencoba daftar sandi yang "
			.. "paling sering dipakai orang lebih dulu, karena manusia jauh lebih "
			.. "mudah ditebak daripada acak.",
		solution = "Sebagai alat uji, dia satu-satunya cara membuktikan sebuah sandi "
			.. "memang lemah. Dan pertahanan yang lahir darinya ada di hampir semua "
			.. "aplikasi hari ini: batas percobaan, penguncian sementara, jeda yang "
			.. "makin panjang tiap gagal, dan syarat panjang minimum.",
		fact = "Menambah satu karakter pada sandi mengalikan waktu penebakan "
			.. "puluhan kali lipat, sementara mengganti huruf jadi simbol cuma "
			.. "menambah sedikit. Itu sebabnya saran modern berbunyi panjang, bukan "
			.. "rumit.",
	},

	weapon_honeypot = {
		quote = '"Pertahanan terbaik bukan yang tidak bisa ditembus. Yang membuat mereka menembus tempat yang salah."',
		term = "Honeypot — mesin umpan",
		real = "Honeypot adalah server yang sengaja dipasang tanpa isi bernilai, "
			.. "dibuat terlihat menarik dan sedikit lemah, supaya penyerang "
			.. "menemukannya lebih dulu. Semua yang dia lakukan di dalam sana dicatat. "
			.. "Versi yang lebih besar, honeynet, adalah satu jaringan palsu utuh.",
		solution = "Dua guna sekaligus. Pertama, dia membeli waktu: jam yang dipakai "
			.. "penyerang di mesin palsu adalah jam yang tidak dipakai di mesin asli. "
			.. "Kedua, dan ini yang lebih berharga, tidak ada satu pun alasan sah "
			.. "untuk menyentuhnya, jadi setiap gerakan di dalamnya pasti serangan. "
			.. "Tidak ada alarm palsu.",
		fact = "Banyak sampel malware baru pertama kali dilihat peneliti bukan dari "
			.. "korban, melainkan dari honeypot yang memang dipasang untuk ditulari. "
			.. "Pertahanan hari ini sering dibangun dari serangan yang sengaja "
			.. "dibiarkan berhasil.",
	},

	-- KELUARGA GRANAT

	weapon_boss_a = {
		quote = '"Tidak perlu merusak apa pun. Cukup minta terlalu banyak, terlalu cepat."',
		term = "Fork bomb — proses yang menggandakan diri",
		real = "Di sistem mirip Unix, 'fork' berarti sebuah proses membuat salinan "
			.. "dirinya. Fork bomb adalah satu baris yang memanggil dirinya dua kali "
			.. "tanpa henti, sehingga jumlah prosesnya berlipat terus sampai tabel "
			.. "proses penuh dan mesin tidak sanggup menjalankan apa pun lagi, "
			.. "termasuk perintah untuk menghentikannya.",
		solution = "Yang jadi solusi bukan bom-nya, melainkan batas yang lahir "
			.. "karenanya: kuota jumlah proses per pengguna, pembatasan memori lewat "
			.. "cgroups, dan prinsip bahwa satu pengguna tidak boleh bisa menghabiskan "
			.. "seluruh sumber daya mesin. Hampir semua sistem modern memasang batas "
			.. "itu sejak awal.",
		fact = "Fork bomb tidak butuh hak akses admin dan panjangnya cuma tiga belas "
			.. "karakter. Itu sebabnya dia jadi contoh baku bahwa kerusakan besar "
			.. "tidak selalu butuh hak akses besar.",
	},

	weapon_panic = {
		quote = '"Kadang berhenti total adalah keputusan paling bertanggung jawab yang bisa diambil sebuah mesin."',
		term = "Kernel panic — inti sistem berhenti total",
		real = "Kernel adalah inti sistem operasi, bagian yang mengatur memori dan "
			.. "perangkat keras. Saat dia menemukan keadaan yang mustahil dipulihkan, "
			.. "dia tidak mencoba melanjutkan: dia menghentikan seluruh mesin dan "
			.. "mencetak keadaan terakhirnya. Di Windows hal yang sama muncul sebagai "
			.. "layar biru.",
		solution = "Berhenti di situ adalah pengamanan, bukan kegagalan. Kernel yang "
			.. "memaksakan diri jalan dengan memori yang sudah rusak akan menulis data "
			.. "rusak itu ke disk, dan kerusakan yang tersimpan jauh lebih mahal "
			.. "daripada mesin yang mati lalu dinyalakan ulang. Namanya fail-safe: "
			.. "kalau gagal, gagal dengan aman.",
		fact = "Keadaan terakhir itu disimpan sebagai crash dump supaya bisa dibaca "
			.. "sesudahnya. Jadi layar yang terlihat seperti akhir segalanya "
			.. "sebenarnya satu-satunya bagian yang meninggalkan bukti.",
	},

	weapon_botnet = {
		quote = '"Satu permintaan itu sopan. Sejuta permintaan yang sama persis itu serangan."',
		term = "Botnet — pasukan mesin bajakan",
		real = "Botnet adalah kumpulan komputer yang sudah terinfeksi dan bisa "
			.. "diperintah dari jauh lewat server command and control. Pemiliknya "
			.. "biasanya tidak tahu apa-apa. Dipakai serentak, mereka membanjiri satu "
			.. "sasaran dengan permintaan yang masing-masing terlihat wajar, dan itu "
			.. "yang membuatnya sulit disaring.",
		solution = "Pertahanan yang lahir darinya dipakai setiap hari: pembatasan laju "
			.. "permintaan, penyebaran lalu lintas ke banyak pusat data, dan "
			.. "penyaringan di tepi jaringan sebelum sampai ke server. Botnet-nya "
			.. "sendiri dilumpuhkan dengan merebut server C2-nya, lalu mengarahkan "
			.. "seluruh pasukannya ke tempat kosong.",
		fact = "Mirai, yang pada 2016 melumpuhkan sebagian besar internet di pantai "
			.. "timur Amerika, tidak dibangun dari komputer. Dia dibangun dari kamera "
			.. "CCTV dan router rumahan yang sandinya masih bawaan pabrik.",
	},

	weapon_sandbox = {
		quote = '"Kalau kamu belum tahu benda itu jahat atau tidak, jalankan di tempat yang memang boleh rusak."',
		term = "Sandbox — wadah terisolasi",
		real = "Sandbox adalah lingkungan terpisah yang membatasi apa yang boleh "
			.. "disentuh sebuah program: berkas mana, jaringan mana, memori proses "
			.. "mana. Tiap tab browser berjalan di dalamnya, begitu juga tiap aplikasi "
			.. "ponsel, dan peneliti memakainya untuk menjalankan malware dengan "
			.. "sengaja lalu menonton apa yang dia lakukan.",
		solution = "Dia mengganti pertanyaannya. Dari 'apakah program ini aman', yang "
			.. "tidak pernah bisa dijawab dengan pasti, jadi 'seberapa besar "
			.. "kerusakannya kalau ternyata tidak', yang bisa dibatasi sejak awal. Itu "
			.. "sebabnya isolasi dianggap lebih kuat daripada deteksi.",
		fact = "Malware canggih memeriksa apakah dirinya sedang berjalan di sandbox, "
			.. "dan kalau iya dia sengaja tidak melakukan apa-apa supaya dinilai tidak "
			.. "berbahaya. Jadi sebagian analisis justru dirancang untuk terlihat "
			.. "seperti komputer biasa.",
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
