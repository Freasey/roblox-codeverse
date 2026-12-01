# Area serangan

Bidang merah transparan yang digambar di lantai pada harness pratinjau
(`tools/weapon-preview/`) adalah **area serangan**: kalau seorang musuh berada
di dalamnya pada saat pukulan mendarat, dia pasti kena damage. Di luar bidang
itu, pasti tidak kena.

Dokumen ini menjelaskan bentuk tiap area dan dari mana angkanya datang. Yang
dibahas di sini **desainnya**, bukan pemasangannya di game — sampai sekarang
tidak ada satu pun yang menggambar area ini untuk pemain, dan itu dibahas di
bagian terakhir.

## Dari mana bentuknya

Tidak satu angka pun diketik ulang di harness. Semuanya dibaca dari
`src/shared/Modules/Abilities.luau` lewat `dump_weapons.luau`:

| medan | arti |
| --- | --- |
| `range` | panjang kerucut untuk `arc`/`push`, jari-jari lingkaran untuk `spin`, jarak lompat untuk `leap` |
| `arcCos` | kosinus **setengah** sudut kerucut. Makin KECIL makin LEBAR: 0.5 artinya setengah sudut 60 derajat, 0 artinya kerucut 180 derajat penuh |
| `slamRadius` | jari-jari lingkaran hantaman saat mendarat (`leap`) |
| `maxTargets` | berapa musuh yang boleh kena sekali pakai |

Bentuknya **datar di tanah**, dan itu bukan penyederhanaan gambar:
`HitTest.inCone` memakai `horizontalDistance` dan membuang komponen tegak dari
arah bidikan. Tinggi tidak dihitung sama sekali. Musuh di atas kepala pemain,
kalau jarak datarnya nol, selalu kena.

## Tabelnya

| Kemampuan | Bentuk area | Ukuran | Sasaran | Damage |
| --- | --- | --- | --- | --- |
| Pukul (wrench ringan) | kerucut | 12 stud, 139 derajat | 1 | 1.0x |
| Ayun Lebar (wrench berat) | kerucut | 13 stud, **180 derajat** | 6 | 2.2x |
| Hantam (hammer ringan) | kerucut | 13 stud, 145 derajat | 3 | 2.0x |
| Lompat Hantam (hammer berat) | lingkaran di **titik mendarat** | jari-jari 12 stud | 8 | 3.2x |
| Putar Palu (hammer jarak jauh) | lingkaran mengelilingi pemain | jari-jari 14 stud | 8 | 2.4x |
| Tusuk (rod ringan) | kerucut | 14 stud, 120 derajat | 1 | 0.6x |
| Putar Kelilingi (rod berat) | lingkaran mengelilingi pemain | jari-jari 12 stud | 6 | 0.5x |
| Bentur (shield ringan) | kerucut | 12 stud, 157 derajat | 2 | 0.9x |
| Dorong (shield berat) | kerucut | 10 stud, 145 derajat | 4 | 1.0x |
| Lempar Wrench / Rod / Perisai | **tidak ada** | — | 5 / 6 / 1 | — |
| Keempat support | **tidak ada** | — | kawan, bukan lawan | — |

Lemparan tidak punya area karena yang menentukan kena atau tidak bukan sebuah
bidang di tanah, tapi tabrakan proyektilnya sepanjang terbang
(`projectileRadius`, `maxDistance`, dan untuk perisai `bounceRadius`). Support
juga tidak: `range` dan `maxTargets`-nya nol, sasarannya seluruh tim, dan itu
yang diwakili cincin biru yang sudah ada.

## Kapan areanya menyala

Nyalanya dibaca dari pose, bukan dari jam terpisah, jadi kilatannya tidak bisa
melenceng dari hantamannya:

- **redup (sekitar 40 persen)** sejak tarikan dimulai — ini jendela peringatan
  buat musuh, dan panjangnya persis sama dengan `windup` kalau kemampuannya
  punya `windup`;
- **paling terang** tepat di frame kontak;
- **luntur** sepanjang pemulihan.

Lingkaran Lompat Hantam berbeda sendiri: dia **dipaku di titik mendarat**, bukan
mengikuti pemain. Yang kena bukan siapa yang dekat pemain selama melayang, tapi
siapa yang berdiri di tempat palunya jatuh.

## Yang perlu dibaca sebagai pertanyaan desain

Begitu areanya digambar, dua hal langsung kelihatan dan dua-duanya keputusan
desain, bukan bug:

1. **Kerucutnya sangat lebar.** Yang paling sempit, Tusuk, masih 120 derajat.
   Ayun Lebar 180 derajat penuh — artinya arah bidik tidak berpengaruh sama
   sekali selama musuhnya ada di sisi depan. Kalau arah bidik mau terasa punya
   harga, angka yang perlu diubah `arcCos`, dan Tusuk kandidat paling masuk
   akal untuk dipersempit duluan: dia serangan satu sasaran dengan damage
   0.6x, dan kerucut 120 derajat membuatnya tidak pernah meleset.
2. **Jangkauannya jauh lebih panjang dari senjatanya.** Pukul menjangkau 12
   stud dengan kunci pas 3.1 stud. Itu wajar untuk game yang perlu terasa
   enak dimainkan dengan lag, tapi perlu disadari: area merah di harness
   kira-kira **empat kali** panjang senjata yang terlihat mengayun.

Keduanya cuma catatan. Tidak ada angka di `Abilities.luau` yang diubah untuk
dokumen ini.

## Dua hal yang BUKAN janji

- **Posisi lingkaran Lompat Hantam di pratinjau tidak sama dengan di game.**
  Jari-jarinya benar (12 stud), tapi pemain di harness cuma melompat 5.2 stud,
  sedangkan `range`-nya 28 stud. Lompatan sejauh itu membuat pemainnya keluar
  bingkai dan geraknya tidak bisa dinilai sama sekali.
- **Game belum menggambar area ini untuk pemain.** Yang ada di harness alat
  bantu desain. Kalau area ini mau betul-betul muncul di layar pemain sebagai
  telegraf serangan, tempatnya di `FxController` dan itu di luar lingkup
  pekerjaan desain model senjata — ditulis di sini sebagai catatan, bukan
  dikerjakan.
