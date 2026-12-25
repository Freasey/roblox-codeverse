# Weapon Pose Harness

Pratinjau bentuk dan gerakan senjata arena di browser, tanpa membuka Roblox
Studio. Dipakai waktu merancang `src/shared/Modules/WeaponVisuals.luau`:
siluetnya terbaca atau tidak, panjangnya jujur atau tidak, dan ayunannya
terlihat seperti manusia atau seperti palang pintu.

Alat ini **tidak ikut dibangun ke dalam game**. `tools/` tidak dipetakan di
`default.project.json` dan tidak disentuh StyLua, Selene, maupun type check di
CI — semuanya dibatasi ke `src/` dan `tests/`.

## Menjalankan

Dua perintah, dari akar repo:

```powershell
lune run tools/weapon-preview/dump_weapons
```

```powershell
python tools/weapon-preview/serve.py
```

Lalu buka <http://127.0.0.1:8777/gerakan.html>.

Server lokalnya bukan kemewahan: halaman yang dibuka langsung dari `file://`
tidak boleh memuat berkas tetangganya, jadi `weapons.js` tidak akan terbaca.
Dan `serve.py` bukan sekadar pembungkus `python -m http.server`: dia mengirim
`Cache-Control: no-store`, karena browser yang menyimpan `index.html` atau
`weapons.js` di cache akan menampilkan senjata versi sebelumnya tanpa memberi
tahu siapa pun.

Setiap kali angka di `WeaponVisuals.luau` atau `Abilities.luau` berubah,
jalankan ulang perintah pertama lalu refresh halamannya.

## Kenapa ada dump-nya

`dump_weapons.luau` memuat kedua modul itu dan menulis `weapons.js`.
Harness-nya tidak mengetik ulang satu angka pun — kalau dia memakai salinan
yang ditulis tangan, yang dinilai di layar bukan lagi senjata yang dirakit
server.

Dua hal yang bikin dump ini tidak sesederhana `require`:

- `WeaponVisuals.luau` disebut modul murni, tapi murni di sini cuma berarti
  tanpa `game:GetService` — isinya tetap `Vector3.new` dan `Color3.fromRGB`,
  global Roblox yang tidak ada di Lune. Memasang shim ke `_G` tidak menolong:
  global tidak menyeberang ke modul yang di-`require`. Jadi sumbernya dimuat
  lewat `luau.load(src, { environment = env, injectGlobals = false })`.
- Komponen shim-nya harus huruf besar (`.X`, `.Y`, `.Z`), karena
  `validate()` membaca `muzzle.Z`.

Hasil dump (`weapons.js`, `weapons.json`) **tidak di-commit**. File hasil dump
yang ikut masuk repo persis jadi sumber kebenaran kedua yang mau dihindari
seluruh alat ini.

## Gerakan yang dipakai game: `gerakan.html`

Animasi di `bentuk.html` adalah tebakan tulisan tangan dan **tidak** membaca
`Poses.luau`. Untuk menilai gerakan, pakai `gerakan.html`:

```powershell
lune run tools/weapon-preview/dump_moves
```

Nama gerakan, sudut sendi, dan peredamannya berasal dari `Poses.luau`; cuma
bentuk boneka dan efek tembakannya yang dikira-kira. Jalankan ulang setiap
`Poses.luau` berubah. `#strip=1&w=<id>&s=<slot>` memperlihatkan cuplikan
berurutan, `#sheet=<slot>` semua senjata sekaligus.

## Kontrol di `bentuk.html`

| Tombol | Guna |
| --- | --- |
| Idle / Ringan / Berat / Lempar / Support | klip; keempat slot kemampuan diambil dari `Abilities.luau` |
| Kamera | 3/4 belakang (sudut rekan setim), depan (sudut musuh dan kartu Loadout), samping (paling jujur soal panjang), atas (satu-satunya yang jujur soal bentuk area serangan) |
| Area | juring merah di lantai: kalau musuh ada di dalamnya saat pukulan mendarat, dia pasti kena. Lihat [AREA_SERANGAN.md](../../docs/AREA_SERANGAN.md). Mematikannya juga mengembalikan bingkai kamera ke dekat — area 14 stud jauh lebih besar dari orangnya |
| Siluet | semua jadi hitam di atas putih — ini yang memergoki Debug Rod terbaca sebagai pentungan dan kepala Hammer terbaca sebagai rahang kunci pas |
| Badan | boneka R15 kasar, untuk membandingkan ukuran senjata dengan tinggi pemain |
| Kecepatan | 1x / 0.35x / 0.15x |
| Step | maju per 2% klip dengan panah kiri/kanan; timing hentakan tidak bisa dinilai dari gerakan yang berjalan terus |

## Catatan rangka

Boneka di harness ini bukan boneka kaku dengan satu sendi bahu. Rantainya
kaki - pinggul - dada - kepala, dan dua lengan masing-masing dengan siku dan
pergelangan. Dua hal yang perlu diketahui sebelum mengubah angkanya:

- **Senjata satu tangan**: pose menggerakkan sendinya, senjata ikut telapak
  kanan. `pitch` di `setAim` adalah sudut SENJATA, lalu dibagi ke bahu dan
  pergelangan — makin jauh dari sikap diam, makin besar porsi bahu.
- **Palu (dua tangan)**: kebalikannya. Yang ditulis posisi dan sudut PALUNYA,
  lalu kedua lengan menyusul lewat IK dua tulang. Itu bukan selera: bahu
  boneka ini berjarak 3 stud sedangkan lengannya 2.6 stud, jadi telapak kiri
  tidak akan pernah mencapai senjata yang menggantung di telapak kanan.
  Satu-satunya tempat yang terjangkau dua tangan sekaligus adalah depan-tengah
  badan setinggi dada.
- Sudut turun tiap senjata **diukur**, bukan ditebak (`calibrateFloor`). Palu
  6.6 stud praktis harus dibawa mendatar: ujungnya menyentuh lantai pada 1
  derajat ke bawah.

## Yang BUKAN dijanjikan alat ini

- **Gerakannya tebakan.** Yang diambil dari data cuma nama kemampuan, `kind`,
  dan `windup`. Panjang tiap klip dipilih supaya enak dilihat, bukan disalin
  dari `cooldown` — cooldown itu jeda sesudah gerakan, bukan durasi geraknya.
- **Jarak lemparnya 7 stud**, angka pratinjau. `Abilities.luau` menyebut 30–70
  stud untuk lemparan sungguhan; senjata yang terbang sejauh itu keluar
  bingkai dan tidak bisa dinilai sama sekali.
- **Senjata yang kembali ke tangan** di akhir klip lempar cuma supaya klipnya
  bisa diulang tanpa pemain berdiri bertangan kosong.
- **Area serangannya belum ada di game.** Bentuk dan angkanya dibaca dari
  `Abilities.luau`, tapi tidak ada satu pun kode yang menggambarkannya untuk
  pemain. Itu alat bantu desain, bukan tangkapan layar dari game.
- **Bahan dan cahaya tidak sama dengan Roblox.** Neon di sini cuma warna
  datar; yang bisa dinilai bentuk dan kontras, bukan kilaunya.
