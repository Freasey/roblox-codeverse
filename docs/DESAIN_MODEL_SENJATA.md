# Brief desain: tiga model senjata baru

Dokumen ini berdiri sendiri. Sesi yang mengerjakannya tidak perlu tahu apa pun
tentang perombakan tempur yang sedang berjalan — yang dibutuhkan semuanya ada
di sini.

**Yang diminta:** tiga bentuk senjata baru di `src/shared/Modules/WeaponVisuals.luau`.
**Yang TIDAK diminta:** kemampuan, damage, cooldown, animasi, keseimbangan.
Semua itu dikerjakan di tempat lain dan tidak boleh disentuh dari sini.

---

## 1. Kenapa bentuk senjata penting, padahal tidak berpengaruh ke gameplay

Uji kena di game ini sepenuhnya geometris: kerucut untuk jarak dekat, silinder
di sekitar garis bidik untuk jarak jauh. **Tidak ada satu baris kode pun yang
membaca Part senjata.** Model yang kamu buat tidak akan mengubah damage, tidak
akan mengubah jangkauan, dan tidak bisa merusak perhitungan tempur.

Tapi ketiadaannya punya harga: pemain tidak punya cara mengetahui senjata apa
yang dipegangnya, dan — ini yang lebih penting — tidak punya cara mengetahui
senjata apa yang dipegang **rekan setimnya**. Ini game bertahan empat pemain di
tiga lane; mengetahui bahwa yang menjaga lane sebelah memegang palu lambat
atau tongkat cepat mengubah keputusan orang.

Jadi patokan yang sebenarnya bukan "bagus dilihat dari dekat", melainkan:
**siluetnya harus terbaca dari seberang arena, dalam satu kedipan mata.**
Ketiga bentuk ini harus bisa dibedakan satu sama lain dari jarak 60 stud, dari
belakang, saat pemainnya bergerak.

---

## 2. Format datanya

Model bukan file mesh. Model adalah **daftar Part primitif** yang dirakit
`WeaponService` di server lalu dilas ke telapak tangan kanan pemain.

```luau
export type Piece = {
	name: string,
	shape: string,        -- hanya "Block" | "Ball" | "Cylinder"
	size: Vector3,
	offset: Vector3,      -- relatif terhadap TELAPAK TANGAN KANAN
	rotation: Vector3?,   -- derajat, opsional
	color: Color3,
	material: string,     -- nama Enum.Material, mis. "Metal", "Neon"
	transparency: number?,
}

export type Weapon = {
	id: string,
	name: string,
	kind: string,         -- "melee" | "ranged"
	muzzle: Vector3,      -- ujung alat; dipakai client untuk efek
	pieces: { Piece },
}
```

Aturan sumbu, dan ini sumber kesalahan paling sering: **offset relatif terhadap
telapak tangan kanan, dengan sumbu mengikuti badan — +X kanan, +Y atas, −Z
depan.** Jadi senjata yang menjulur ke depan punya offset Z **negatif**, dan
angka yang dibalik akan membuat senjatanya menancap ke dalam tubuh pemain.

Semua ukuran dalam stud.

### Palet yang sudah ada

Keempat warna ini sudah dipakai ketiga senjata lama. Pakai ini; jangan
memperkenalkan warna baru kecuali ada alasan yang kamu tulis sebagai komentar.

```luau
local STEEL  = Color3.fromRGB(58, 64, 76)    -- badan logam
local DARK   = Color3.fromRGB(26, 30, 38)    -- pegangan, bagian non-logam
local ACCENT = Color3.fromRGB(0, 212, 255)   -- biru neon, senjata teknisi
local WARM   = Color3.fromRGB(255, 160, 50)  -- oranye neon, senjata boss
```

Neon dipakai **hemat** — satu atau dua potongan kecil sebagai aksen, bukan
seluruh badan senjata. Yang membuat siluet terbaca adalah bentuknya, bukan
cahayanya.

---

## 3. Tiga bentuk yang diminta

Nama akhirnya belum dikunci. Pakai ini sebagai nama kerja, dan taruh id-nya di
satu tempat supaya gampang diganti:

| Nama kerja | id kerja | `kind` |
|---|---|---|
| Hotfix Hammer | `weapon_hammer` | `melee` |
| Debug Rod | `weapon_rod` | `melee` |
| Firewall Shield | `weapon_shield` | `melee` |

### Hotfix Hammer

Tongkat dengan **kepala palu berbentuk kotak** di ujungnya. Ini senjata paling
lambat dan paling besar damage-nya di keluarganya, dan siluetnya harus
mengatakan itu sebelum pemain memukul sekali pun: **berat, bongsor, ujungnya
jelas lebih tebal dari gagangnya.**

Patokan: dari jauh, yang harus terlihat adalah massa di ujung tongkat.

### Debug Rod

**Tongkat panjang yang menyala.** Ini kebalikan Hammer: cepat, ringan, satu
target. Siluetnya garis lurus panjang dan tipis.

Ini satu-satunya dari ketiganya yang neon-nya boleh dominan — "glowing long
stick" memang permintaannya. Tapi tetap: badan tongkatnya tetap punya bentuk,
bukan sekadar balok Neon.

### Firewall Shield

**Bundar, mirip perisai Captain America.** Dipegang di satu tangan, dan satu-
satunya dari ketiganya yang bukan tongkat — itu bagus, karena berarti dia
paling mudah dikenali dari jauh.

Perisai bundar dari primitif: `Cylinder` tipis yang diputar supaya mukanya
menghadap ke depan, ditambah lingkaran-lingkaran konsentris yang lebih kecil
sebagai motif, dan satu pegangan kecil di sisi dalamnya.

Catatan teknis: `Cylinder` di Roblox sumbunya di **X**, jadi perisai yang
menghadap ke depan butuh `rotation` sekitar `(0, 90, 0)` — pola yang sama
dipakai `Drum` dan `Tube` pada Fork Bomb yang sudah ada. Lihat contohnya di
file itu sebelum menebak.

---

## 4. Contoh yang sudah ada, dan kenapa bentuknya begitu

Baca ketiganya sebelum mulai. Masing-masing punya alasan desain yang ditulis
sebagai komentar di atasnya, dan tiga model baru harus masuk ke keluarga yang
sama.

- **Patch Wrench** (`weapon_starter`) — kunci pas besar, 6 potongan. Sengaja
  terlihat sebagai perkakas tukang, bukan pedang: tim ini teknisi IT, dan
  senjatanya diambil dari sabuk alat.
- **Packet Rifle** (`weapon_ranged`) — senapan panjang. Siluetnya paling
  panjang **dengan sengaja**, karena jangkauannya paling jauh: pemain di
  seberang arena harus bisa menebak jangkauan rekannya dari bentuknya saja.
- **Fork Bomb** (`weapon_boss_a`) — pelontar bertabung gemuk, aksen oranye.
  Sengaja paling tidak rapi: senjata hasil crafting material boss, dan tim
  harus bisa melihat dari jauh bahwa seseorang sudah sampai ke sana.

Aturan tak tertulis yang terbaca dari ketiganya: **jangkauan dipetakan ke
panjang siluet, dan kelangkaan dipetakan ke kekacauan bentuk.**

---

## 5. Batasan keras

1. Hanya `Block`, `Ball`, `Cylinder`. Tidak ada mesh, tidak ada union, tidak
   ada aset yang diunggah.
2. Nama potongan **unik di dalam satu senjata**. Ada validator yang menolak
   nama kembar.
3. Tiap senjata minimal satu potongan, `kind` hanya `"melee"` atau `"ranged"`.
4. `muzzle` wajib diisi — untuk senjata jarak dekat artinya ujung alat.
5. Jumlah potongan: ketiga senjata lama memakai 6–7. Tetap di kisaran itu.
   Setiap Part adalah Part yang dilas ke tiap pemain, dan 40 musuh plus 4
   pemain sudah ramai.
6. Modul ini **murni** — tanpa `game:GetService`, tanpa `script`, require
   relatif saja. Dia di-require Lune saat unit test, dan satu baris Roblox API
   di dalamnya akan mematikan seluruh test suite.
7. Jangan sentuh file lain. Kalau ada yang terasa perlu diubah di luar
   `WeaponVisuals.luau`, tulis itu sebagai catatan di akhir, jangan kerjakan.

---

## 6. Cara melihat hasilnya tanpa Studio

Bentuk senjata dirender dari data yang sama di dua tempat:

- `src/clientcommon/WeaponViewport.luau` — kartu Loadout di lobby, berputar
  pelan. Ini cara termurah melihat hasilnya.
- `src/server/Services/WeaponService.luau` — yang benar-benar dilas ke tangan
  pemain di arena.

Keduanya membaca `WeaponVisuals.get(id)`, jadi tidak ada risiko bentuk di
lobby berbeda dengan bentuk di tangan.

---

## 7. Verifikasi

Semua harus hijau sebelum selesai:

```
stylua --check src/ tests/
selene src/
lune run tests/run
```

`WeaponVisuals.validate()` dipanggil unit test **dan** sekali saat server boot,
jadi potongan yang salah bentuk akan ketahuan di CI, bukan di tengah match.

---

## 8. Yang jelas di luar lingkup

Jangan kerjakan, bahkan kalau terlihat sepele:

- Menambahkan senjata baru ke `Weapons.luau` (definisi gameplay-nya).
- Mengubah `WeaponService`, `FxController`, atau `WeaponViewport`.
- Animasi serangan, efek partikel, suara.
- Angka damage, cooldown, jangkauan.
