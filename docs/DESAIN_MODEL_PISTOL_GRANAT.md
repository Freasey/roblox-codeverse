# Brief desain: enam model bentuk evolusi Pistol dan Granat

Dokumen ini berdiri sendiri. Sesi yang mengerjakannya tidak perlu tahu apa pun
tentang kemampuan, damage, atau sistem evolusi yang sedang dibangun di sesi
lain. Semua yang dibutuhkan ada di sini.

**Yang diminta:** enam bentuk senjata baru di
`src/shared/Modules/WeaponVisuals.luau`.

**Catatan waktu:** seluruh sisi kemampuan sudah selesai dan sudah jalan di
game per 20 Desember 2026. Ketiga keluarga bisa dipilih di Loadout, kemampuan
dan evolusinya sudah bekerja, dan satu-satunya yang kurang adalah model keenam
bentuk evolusi ini. Sampai modelnya ada, game memakai cadangan: bentuk yang
belum punya model dipegang dan digambar sebagai model PANGKAL keluarganya. Jadi
tidak ada yang rusak, cuma ada enam senjata yang bentuknya belum sesuai.

**Yang TIDAK diminta:** kemampuan, damage, cooldown, animasi, suara,
keseimbangan. Semua itu dikerjakan di tempat lain dan tidak boleh disentuh
dari sini.

Baca juga `docs/DESAIN_MODEL_SENJATA.md`. Dokumen ini meneruskan aturannya,
bukan menggantikannya.

---

## 1. Kenapa enam sekaligus, dan kenapa itu mengubah patokannya

Sebelum ini game punya satu keluarga senjata: Patch Wrench yang berevolusi jadi
Hotfix Hammer, Debug Rod, atau Firewall Shield. Empat bentuk, dan tiap bentuk
cukup dibedakan dari tiga saudaranya.

Sekarang ada tiga keluarga. Pemain memilih keluarganya di loadout lobby, lalu
lima pilihan stat di arena menentukan dia jadi bentuk yang mana:

| Stat yang menang | Keluarga Wrench | Keluarga Pistol | Keluarga Granat |
|---|---|---|---|
| damage | Hotfix Hammer | Zero-Day Magnum | Kernel Panic |
| speed | Debug Rod | Bruteforce Repeater | Botnet Scatter |
| hp | Firewall Shield | Honeypot | Sandbox Charge |
| (dasar, wave 1-4) | Patch Wrench | Packet Rifle | Fork Bomb |

Baris terakhir itu yang membuat pekerjaan ini enam dan bukan delapan: **ketiga
bentuk dasarnya sudah punya model.** Patch Wrench, Packet Rifle, dan Fork Bomb
sudah ada di `WeaponVisuals.luau` sejak lama, dan ketiganya dipakai ulang apa
adanya sebagai pangkal keluarga. Jangan buat ulang ketiganya.

Artinya arena bisa berisi dua belas siluet berbeda, dan seorang pemain yang
melihat rekannya di lane seberang harus bisa menjawab **dua** pertanyaan dalam
satu kedipan mata, bukan satu:

1. Dia pegang keluarga apa? (Dia menyerang dari jarak berapa?)
2. Dia bentuk apa? (Dia tukang damage, tukang cepat, atau tukang bertahan?)

Satu siluet yang cuma unik tapi tidak menjawab dua pertanyaan itu sudah gagal,
walaupun bagus dilihat dari dekat. Dua belas bentuk yang masing-masing unik
tanpa sistem akan jadi dua belas bentuk yang semuanya terlihat asing.

Jadi patokannya dinaikkan: **bukan "unik", melainkan "terbaca dalam dua
tingkat".**

---

## 2. Tata bahasa dua tingkat

Ini aturan inti dokumen ini. Kalau cuma satu hal yang dibaca dari dokumen ini,
bacalah bagian ini.

**Tingkat pertama, keluarga, dibawa oleh BENTUK.** Terbaca dari 60 stud, dari
belakang, saat pemainnya bergerak.

| Keluarga | Siluet | Patokan |
|---|---|---|
| Wrench (sudah ada) | perkakas bergagang, massa menumpuk di ujung | terlihat seperti diambil dari sabuk alat |
| Pistol | badan pendek, laras menjulur ke depan, pegangan di bawah badan | satu-satunya keluarga dengan garis lurus horizontal setinggi pinggang |
| Granat | tabung gemuk, moncong lebar, ada bagian bulat | satu-satunya keluarga yang siluetnya lebih tinggi daripada panjang |

**Tingkat kedua, peran, dibawa oleh WARNA AKSEN NEON.** Terbaca setelah mata
sempat berhenti sejenak.

| Peran | Aksen | Alasannya |
|---|---|---|
| damage | oranye `WARM` | sama persis dengan `BLAST_COLOR`, warna ledakan di game |
| speed | biru `ACCENT` | sudah dipakai Debug Rod, senjata tercepat yang ada |
| hp / bertahan | hijau `GUARD` | sama persis dengan `ZONE_COLOR`, warna wilayah yang dipegang |
| bentuk dasar | tanpa neon sama sekali | ketiadaan aksen itu sendiri yang jadi penanda |

Kenapa ini berharga lebih dari sekadar rapi: di game bertahan tiga lane, melihat
pendar oranye di lane sebelah berarti "lane itu akan bersih tapi pelan", dan
melihat pendar hijau berarti "lane itu akan bertahan lama". Itu informasi yang
mengubah keputusan orang, dan dia sampai tanpa satu pun teks di layar.

### Status: sudah diputuskan dan sudah dikerjakan

Versi pertama dokumen ini mengusulkan tata bahasa di atas lalu melarang
menyentuh senjata lama, dan dua hal itu bertabrakan: ketiga bentuk dasar yang
sudah ada semuanya punya neon, Hotfix Hammer menyala biru padahal dia bentuk
damage, dan Firewall Shield menyala biru padahal dia bentuk bertahan. Dengan
begitu oranye akan berarti dua hal sekaligus dan biru tiga, jadi tingkat kedua
patah sebelum baris pertamanya ditulis.

**Daffa memilih aturannya yang menang, dan perubahannya sudah dikerjakan pada
20 Desember 2026, di luar sesi ini.** Palet `WeaponVisuals.luau` sekarang:

```luau
local GUARD = Color3.fromRGB(80, 230, 140)  -- hijau neon, bentuk bertahan
```

Lima senjata lama sudah dicat ulang, dan kamu TIDAK perlu mengulangnya:

| Senjata | Dulu | Sekarang |
|---|---|---|
| Patch Wrench | `Charge` biru neon | logam, tanpa neon |
| Packet Rifle | `ScopeLens` + `Rail` biru neon | kaca gelap dan logam, tanpa neon |
| Fork Bomb | tiga potongan oranye neon | logam, tanpa neon |
| Hotfix Hammer | `Charge` biru neon | `Charge` oranye `WARM` |
| Firewall Shield | `Core` biru neon | `Core` hijau `GUARD` |
| Debug Rod | `Sleeve` + `Tip` biru neon | tidak berubah, sudah benar |

Jadi saat kamu mulai, tingkat kedua sudah berlaku penuh untuk enam senjata lama
dan tinggal menunggu enam senjata barumu. Kalau kamu menemukan satu saja potongan
neon yang warnanya tidak cocok dengan peran senjatanya, itu bug dan tolong
sebutkan di catatan akhir, jangan diperbaiki sendiri.

---

## 3. Enam bentuk yang diminta

Id-nya sudah TERKUNCI: keenamnya sudah dipakai `Abilities.luau`,
`Families.luau`, dan `WeaponLore.luau`. Tulis persis seperti di tabel ini, dan
jangan mengarang id baru. Nama yang dibaca pemain datang dari
`Abilities.nameOf`, jadi field `name` di `WeaponVisuals` cukup menyalin kolom
pertama.

| Nama | id | `kind` | Aksen |
|---|---|---|---|
| Zero-Day Magnum | `weapon_magnum` | `ranged` | `WARM` |
| Bruteforce Repeater | `weapon_repeater` | `ranged` | `ACCENT` |
| Honeypot | `weapon_honeypot` | `ranged` | `GUARD` |
| Kernel Panic | `weapon_panic` | `ranged` | `WARM` |
| Botnet Scatter | `weapon_botnet` | `ranged` | `ACCENT` |
| Sandbox Charge | `weapon_sandbox` | `ranged` | `GUARD` |

### Keluarga Pistol

Pangkalnya, **Packet Rifle** (`weapon_ranged`), sudah ada dan tidak diminta
diubah. Baca potongannya lebih dulu: ketiga bentuk di bawah harus terbaca
sebagai keturunannya, bukan sebagai senjata dari game lain.

**Zero-Day Magnum** (damage). Revolver besar. Larasnya paling tebal di seluruh
keluarga dan ada massa yang jelas di belakang laras, seperti silinder peluru
yang kelewat besar. Siluetnya harus bilang "sekali tembak, dan itu cukup".
Patokan: dari jauh yang terlihat adalah larasnya, bukan pegangannya.

**Bruteforce Repeater** (speed). Pistol yang sudah dipasangi terlalu banyak
hal: laras lebih panjang dan tipis, magasin memanjang ke bawah melewati
pegangan, ada rel di atasnya. Siluetnya tidak boleh terlihat berat, dia harus
terlihat **sibuk**. Patokan: potongan paling banyak, tapi tiap potongan paling
kecil.

**Honeypot** (hp). Ini yang paling menarik dan paling mudah salah. Honeypot
bukan senjata penembak, dia pemasang umpan, jadi bentuknya harus setengah
pistol setengah alat pasang. Usulku: badan pistol dengan **tabung peluncur
pendek yang menghadap sedikit ke atas** di atas larasnya, dan satu kotak kecil
menempel di sisinya yang terbaca sebagai perangkat yang akan ditinggalkan di
tanah. Patokan: harus terlihat seperti alat yang menaruh sesuatu, bukan alat
yang melubangi sesuatu.

### Keluarga Granat

Pangkalnya, **Fork Bomb** (`weapon_boss_a`), sudah ada lengkap dengan aksen
oranye dan tidak diminta diubah. Ketiga bentuk di bawah adalah keturunannya.

**Kernel Panic** (damage). Kernel panic adalah saat inti sistem operasi
memutuskan bahwa melanjutkan lebih berbahaya daripada berhenti, lalu
menghentikan SEMUANYA sekaligus. Ini pelontar dengan ledakan terlebar di game,
jadi siluetnya harus paling berat di keluarganya: tabung paling tebal, badan
paling pendek, dan kesan bahwa dia nyaris terlalu besar untuk dipegang satu
orang. Patokan: dari jauh yang terlihat massa tabungnya, bukan pegangannya.

**Botnet Scatter** (speed). Banyak laras kecil, bukan satu laras besar. Botnet
adalah pasukan mesin bajakan yang menyerang serentak, jadi bentuknya memang
harus terlihat seperti beberapa benda yang diikat jadi satu. Patokan: tiga atau
empat tabung sempit sejajar.

**Sandbox Charge** (hp). Pelontar dengan **kurungan**: rangka terbuka berbentuk
kotak atau kubah di depan moncongnya, bukan laras tertutup. Sandbox adalah
wadah terisolasi tempat kode mencurigakan dijalankan supaya kalau dia jahat,
yang rusak cuma wadahnya. Patokan: dari jauh harus terlihat ada ruang kosong di
ujung senjata ini, dan ruang kosong itu yang jadi tanda pengenalnya.

---

## 4. Batasan keras

Sembilan batasan ini sama persis dengan yang berlaku untuk tiga model sebelumnya.

1. Hanya `Block`, `Ball`, `Cylinder`. Tidak ada mesh, tidak ada union, tidak
   ada aset yang diunggah.
2. Nama potongan unik di dalam satu senjata. Ada validator yang menolak nama
   kembar.
3. Tiap senjata minimal satu potongan. `kind` hanya `"melee"` atau `"ranged"`,
   dan keenamnya `"ranged"`.
4. `muzzle` wajib diisi, dan untuk keenam senjata ini artinya benar-benar
   ujung laras: client memasang kilatan tembakan di titik itu, dan nilai yang
   meleset akan membuat kilatannya muncul di dalam lengan pemain.
5. Offset relatif terhadap telapak tangan kanan, sumbu mengikuti badan: +X
   kanan, +Y atas, **-Z depan**. Laras yang menjulur ke depan punya Z negatif.
   Ini sumber kesalahan paling sering.
6. `Cylinder` di Roblox sumbunya di X. Tabung yang menghadap ke depan butuh
   `rotation` sekitar `(0, 90, 0)`. Lihat `Tube` pada Fork Bomb lama sebelum
   menebak.
7. Jumlah potongan 6 sampai 8 per senjata. Tiap Part adalah Part yang dilas ke
   tiap pemain, dan 40 musuh plus 4 pemain sudah ramai. Bruteforce Repeater
   boleh menyentuh 8 karena "sibuk" memang cirinya.
8. Modul ini murni: tanpa `game:GetService`, tanpa `script`, require relatif
   saja. Dia di-require Lune saat unit test, dan satu baris Roblox API di
   dalamnya akan mematikan seluruh test suite.
9. Jangan sentuh file lain, dan jangan sentuh keenam senjata lama di
   `WeaponVisuals.luau`. Aksennya sudah dibereskan terpisah (bagian 2), jadi
   tidak ada lagi pengecualian apa pun: yang kamu tambahkan murni enam entri
   baru. Kalau ada yang terasa perlu diubah di luar itu, tulis sebagai catatan
   di akhir, jangan kerjakan.

---

## 5. Cara melihat hasilnya tanpa Studio

Bentuk senjata dirender dari data yang sama di dua tempat:

- `src/clientcommon/WeaponViewport.luau`, kartu Loadout di lobby yang berputar
  pelan. Ini cara termurah melihat hasilnya.
- `src/server/Services/WeaponService.luau`, yang benar-benar dilas ke tangan
  pemain di arena.

Keduanya membaca `WeaponVisuals.get(id)`, jadi tidak ada risiko bentuk di lobby
berbeda dengan bentuk di tangan.

Keenam id di atas **sudah** terpasang di seluruh sisi kemampuan, jadi begitu
modelnya ada dia langsung muncul di dua tempat tanpa menyentuh file lain: di
kartu Evolusi lobby (tombol EVOLUSI, tiga kartu bentuk keluarga yang sedang
dipilih) dan di tangan pemain begitu bentuknya terkunci di wave 5.

Sebelum modelnya ada, kedua tempat itu menampilkan model pangkal keluarganya
sebagai cadangan. Jadi cara tercepat memeriksa hasil kerjamu: buka Loadout,
pilih Packet Rifle atau Fork Bomb, lalu tekan EVOLUSI. Kartu yang tadinya
menampilkan model pangkal akan berganti jadi modelmu begitu id-nya terdaftar.

---

## 6. Verifikasi

Semua harus hijau sebelum selesai:

```
stylua --check src/ tests/
selene src/
lune run tests/run
```

`WeaponVisuals.validate()` dipanggil unit test dan sekali saat server boot, jadi
potongan yang salah bentuk ketahuan di CI, bukan di tengah match.

---

## 7. Yang jelas di luar lingkup

Jangan kerjakan, bahkan kalau terlihat sepele:

- Menyentuh `Weapons.luau`, `Abilities.luau`, atau `Families.luau`. Keenam id
  sudah terdaftar di sana dan sudah bekerja; satu perubahan di situ bisa
  mematahkan keluarga yang sudah jalan.
- Mengubah `WeaponService`, `FxController`, `WeaponViewport`, atau kartu
  loadout di lobby.
- Animasi serangan, efek partikel, suara, kilatan moncong.
- Angka damage, cooldown, jangkauan, radius ledakan.
- Entri `WeaponLore.luau` (penjelasan istilah IT tiap senjata).

---

## 8. Kalau ragu

Dua pertanyaan ini yang memutuskan, dan urutannya tidak boleh dibalik:

1. Dari 60 stud, dari belakang, bisakah orang menebak keluarganya?
2. Setelah itu, bisakah dia menebak perannya?

Bentuk yang menjawab keduanya tapi jelek dilihat dari dekat masih berhasil.
Bentuk yang indah dilihat dari dekat tapi gagal di pertanyaan pertama tidak.
