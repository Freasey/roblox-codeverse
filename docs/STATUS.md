# Status proyek CodeVerse

Dokumen ini menjawab satu pertanyaan: **di mana kita sekarang, dan apa langkah
berikutnya.** Dia sengaja hidup di repo, bukan di kepala siapa pun dan bukan di
riwayat chat, supaya sesi atau percakapan yang dihapus tidak membawa
informasinya ikut hilang.

`docs/DEVELOPMENT_PLAN.md` menjelaskan **rencana**. Dokumen ini menjelaskan
**kenyataan**. Kalau keduanya berbeda, dokumen ini yang benar — perbarui dia
tiap kali ada milestone tutup atau ada hasil playtest.

Terakhir diperbarui: 2026-12-01, sesudah tiga bentuk senjata wave 5
digambar dan harness pratinjaunya masuk repo.

## 0. Perombakan senjata arena (30 November 2026) — BELUM DIUJI DI GAME

Seluruh sistem progres senjata DI DALAM match diganti. Yang berlaku sekarang:

* Semua orang masuk arena memegang **Patch Wrench**. Loadout lobby cuma
  menawarkan senjata itu; Packet Rifle dan Fork Bomb masih utuh di
  `Weapons.luau` tapi tidak ditawarkan dan tidak dipakai arena.
* Tiap bentuk senjata punya **empat kemampuan**: klik (ringan), klik ditahan
  (berat), klik kanan (lemparan), dan F (menolong seluruh tim). Definisinya di
  `src/shared/Modules/Abilities.luau`.
* Pemain memilih **lima peningkatan stat** — HP, kecepatan, atau damage —
  sekali saat Warmup dan di tiap jeda sesudah wave 1 sampai 4. Maksimal tiga
  kali per stat, dan stat ketiga terkunci begitu dua stat berbeda dipilih.
  Aritmetikanya menjamin tepat satu stat sampai tiga; ada unit test yang
  menelusuri seluruh pohon pilihan.
* Di **wave 5** stat yang sampai tiga menentukan bentuk senjatanya: damage jadi
  Hotfix Hammer, kecepatan jadi Debug Rod, HP jadi Firewall Shield. Jeda sesudah
  wave 5 sampai 9 memberi hadiah merata ke ketiga stat, tanpa pilihan.
* Tidak ada mata uang sama sekali di jalur ini. Level senjata 1–10, harga
  upgrade cash, tiga kartu alur, dan `MatchUpgradeRules` **dihapus**. Upgrade
  permanen lewat koin juga dihapus dari `ProgressionService`.

**Yang belum ada, dan sudah diketahui:**

* **Model tiga bentuk baru sudah digambar** (1 Desember 2026), jadi
  `WeaponService` tidak lagi jatuh ke bentuk Patch Wrench untuk ketiganya.
  Ukuran dan alasan tiap angkanya di bagian 4.z; briefnya tetap
  `docs/DESAIN_MODEL_SENJATA.md`.
* **Belum pernah dijalankan di game.** Seluruh perombakan ini lolos stylua,
  selene, dua pass type check, dan 358 unit test — tapi tidak satu pun dari itu
  menyentuh Roblox yang sedang berjalan. Lompatan palu, dorongan perisai, dan
  kunci bahu khususnya cuma terbukti benar secara tipe, bukan terasa benar.
* `Config.DEV_FORCE_FORM` memaksa satu bentuk sejak wave 1 untuk menguji tanpa
  memainkan empat wave lebih dulu. Mati secara default, dan tidak boleh ikut
  ter-commit dalam keadaan hidup.
* `ProgressionRules.canUpgrade`, `pathToApply`, dan `pathChoiceRequired` sudah
  tidak dipakai kode mana pun; unit test-nya masih ada. Dibiarkan sampai jelas
  apakah senjata non-Wrench memakai sistem yang sama.

## 1. Ringkasan satu paragraf

Kode untuk **M0 sampai M5 sudah ada di `main` dan CI-nya hijau**: fondasi,
pertarungan, state machine match dengan 10 wave, Toko Match, dua boss, dan
progres permanen plus lobby. **Isi Toko Match sejak itu berganti seluruhnya**:
dia tidak lagi menjual lima item berefek tim melainkan upgrade senjata per
pemain, dan upgrade senjata pindah ke sana dari lobby (bagian 4). Satu
tambahan besar di luar milestone mana pun mendarat 2026-10-26, diangkat dari
`Gameplay.rbxl` yang dikerjakan Daffa terpisah: **tampilan dan gerak**. Arena,
lobby, latar belakang, dan pencahayaan tidak lagi datang dari file `.rbxmx`
melainkan **dibangun saat runtime dari kode**; arenanya punya **tiga lane**,
bukan dua; senjata dan musuh punya rancangan visual yang dirakit server;
animasinya **dihitung tiap frame**, bukan diputar dari klip; dan gerak pemain
jadi tiga sikap badan -- jalan, lari, jongkok -- yang diikat stamina. Satu
bagian dari tambahan itu **dicabut lagi pada hari yang sama**: rancangan
karakter pemain. Yang spawn sekarang **avatar Roblox milik akun pemain**, apa
adanya (bagian 4).
M7 dan M8 belum disentuh. Sebagian besar
perilaku game belum pernah dijalankan oleh seorang pemain.

**Perubahan terbesar sejak itu mendarat 2026-11-30: alurnya dipecah jadi DUA
place** (permintaan Daffa). Pemain sekarang masuk ke **place lobby** yang tidak
punya arena sama sekali — di sana dia membuat room (dan memilih kesulitan
sebagai host) atau ikut room orang lain dengan kode lima huruf, memilih
senjatanya, lalu menekan siap. Begitu seluruh anggota room siap, host
memberangkatkan dan semuanya di-teleport ke **server privat di place arena**,
yang menunggu 20 detik lalu langsung menjalankan wave 1 — tanpa pilih senjata
lagi, tanpa hitung mundur kedua. Room-nya sendiri tidak dimiliki server mana
pun; dia catatan di MemoryStore, supaya host dan orang yang ikut tidak harus
berada di server lobby yang sama. Rinciannya di bagian 4.

**M6 kodenya sudah lengkap, buktinya belum.** Lima item M6 di
`docs/DEVELOPMENT_PLAN.md`, dan empat di antaranya ternyata sudah terpasang
sejak milestone sebelumnya: ready check menuntut SEMUA pemain di server
(`everyoneReady`), koin match satu kolam tim dengan reward dihitung per
pemain, peserta yang disconnect boleh rejoin dan match dibatalkan kalau
semuanya keluar, dan setiap remote C -> S sudah punya rate limit. Yang
benar-benar belum ada satu baris pun cuma papan leaderboard, dan itu yang
baru mendarat: `LeaderboardService` dengan satu OrderedDataStore per tingkat
kesulitan, `GetLeaderboard` yang akhirnya terdaftar bersama handler-nya, dan
panel papan di lobby.

Jadi yang tersisa di M6 bukan kode, melainkan dua hal yang tidak bisa
dikerjakan dari command line: **playtest 4 client** (MP-01 sampai MP-14) dan
**publish**, karena OrderedDataStore tidak jalan sama sekali di place yang
belum pernah di-publish.

**Rancangan ulang arena SELESAI.** Ketujuh langkah di
`docs/ARENA_REDESIGN.md` bagian 8 sudah mendarat: musuh yang mencapai base
berhenti dan memukul sampai dibunuh, pemain bisa mati, hadiah koin per wave
jalan, harga Toko Match naik tiap pembelian, ada fase `Loadout` 20 detik
sebelum hitung mundur, tiap senjata bercabang jadi tiga alur upgrade permanen
di level 4, dan isi efek kesembilan alur itu sudah terpasang — termasuk empat
mekanik yang sebelumnya tidak ada sama sekali: slow, pengurangan damage yang
masuk ke pemain, splash, dan tanda, plus zona jebakan yang menempel ke tempat.

**Jadi playtest sekarang yang menghalangi, bukan kode.** Playtest ditunda atas
permintaan Daffa (2026-10-25) sampai rancangannya selesai; rancangannya sudah
selesai, jadi alasan penundaannya sudah habis. Prosedurnya lengkap di
[bagian 3](#3-playtest-m1-tugas-daffa). Dua catatan yang perlu dibaca lebih
dulu: angka **jumlah serangan** di beberapa baris (`WAVE-03`, `WAVE-07`,
`SHOP-16`) dihitung untuk senjata TANPA alur, jadi mainkan dengan senjata level
1-3 atau dengan alur yang belum mencapai tingkatnya; dan satu kekurangan yang
diketahui — **zona jebakan tidak kelihatan di layar**, jadi musuh yang melambat
dan kehilangan HP tanpa sebab yang terlihat itu benar, bukan bug (lihat
`docs/TEST_CASES.md` bagian 5.3).

## 2. Apa yang sudah terverifikasi, dan dengan cara apa

Penting dibedakan, karena ketiga lapis ini membuktikan hal yang berbeda:

| Lapis | Cakupan | Status |
| --- | --- | --- |
| Unit test murni (`lune run tests/run`) | Modul murni di `src/shared/Modules/`: aturan toko, balance, boss, hit test, lane, match, progresi, rate limit, papan wave tertinggi, upgrade dalam match, sikap badan dan stamina | **328 test lulus** |
| CI (lint, type check, build, test) | Seluruh repo tiap push | **hijau di `main`** |
| Harness Studio (`lune run tests/studio/run`) | Boot server, spawn musuh, penolakan remote, HP dan warna Core, urutan waypoint, pembagian lane, serangan berulang ke base per tipe musuh, slot cincin, skala HP per wave, slow dan zona dan tanda alur upgrade, pendaftaran remote papan | **258 assertion lulus, 0 gagal, 22 di-skip** |
| Playtest manusia (`docs/TEST_CASES.md`) | Semua yang butuh pemain sungguhan | **belum dijalankan** |

### Kenapa CI hijau tidak cukup

Ini bukan kehati-hatian berlebihan; sudah pernah terjadi di proyek ini. Pada
satu titik **kelima check CI lulus sementara script server mati saat boot**,
karena `PlayerDataService` memanggil `DataStoreService:GetDataStore()` di
lingkup modul. Lint, type check, dan build tidak pernah menjalankan game, jadi
tidak ada satu pun dari mereka yang bisa melihat itu. Dari situlah
`docs/TEST_CASES.md` dan harness Studio lahir.

### Kenapa harness Studio juga tidak cukup

`run-in-roblox` menjalankan sebuah script di dalam place, tapi **tidak ada
Player yang pernah join** — `CreateLocalPlayer` gagal dengan *lacking
capability LocalUser*. Jadi semua yang butuh karakter, Humanoid, input, atau
HUD tidak bisa diotomatisasi sama sekali. Rinciannya di
`tests/studio/COVERAGE.md`.

Ini bukan masalah yang bisa dipecahkan dengan usaha lebih; itu batas alatnya.
Tapi batas itu lebih jauh dari yang disangka semula. Apa pun yang dikerjakan
server sendiri bisa dijangkau: musuh digerakkan server lewat `CFrame`, jadi
urutan waypoint, pembagian lane, HP Core, dan warna Part Core semuanya terukur
tanpa Player. Case `core_wave` menutup itu dan membuat **WAVE-12, CORE-04, dan
CORE-06 jadi `OK` tanpa tangan manusia.** (WAVE-11 sempat ikut, lalu turun lagi
ke `-` setelah rancangan ulang arena mengubah harapannya.) Yang benar-benar mentok
cuma yang butuh karakter atau client: menyerang, bar HP, kamera, input.

## 3. Playtest M1 (tugas Daffa)

Tinggal **24 case bertanda M1** di `docs/TEST_CASES.md` (WAVE-12, CORE-04, dan CORE-06 sudah `OK` lewat harness). Naik dari 18, bukan karena ada yang gagal: lima case M1 baru lahir dari rancangan ulang arena (WAVE-17, WAVE-18, WAVE-19, COMBAT-16, COMBAT-17), dan WAVE-11 kembali manual karena harapannya berubah:

```
BOOT-02 BOOT-03 BOOT-06
WAVE-03 WAVE-07 WAVE-11 WAVE-13 WAVE-15 WAVE-17 WAVE-18 WAVE-19
CORE-01 CORE-02 CORE-03
COMBAT-01 COMBAT-02 COMBAT-03 COMBAT-04 COMBAT-05 COMBAT-10 COMBAT-13
COMBAT-15 COMBAT-16 COMBAT-17
```

Sebagian dari 24 itu **sudah terbukti separuh**, dan bagian mana yang tersisa
ditulis per case di `docs/TEST_CASES.md` bagian 3.2. Dua yang paling memendek:
geometri COMBAT-03 (musuh di belakang, musuh di luar jangkauan) dan pemilihan
target terdekat COMBAT-13 sudah dibuktikan unit test di
`tests/HitTest.spec.luau` — yang tersisa cuma memastikan kabelnya tersambung,
bukan menguji ulang matematikanya.

### Urutan menjalankannya

Urutan di bawah bukan selera. Tiga hal di dalamnya akan merusak hasil kalau
ditukar, dan alasannya ditulis di tempatnya masing-masing.

**Lapis 0 — sebelum Studio dibuka.**

```bash
cd "C:\Web Program\roblox-codeverse"
lune run tests/run          # 328 unit test, beberapa detik
lune run tests/studio/run   # harness Studio, ~130 detik
```

Baris `cd` itu bukan basa-basi. Tool di repo ini dikelola rokit, dan rokit
mencari versi tiap tool di `rokit.toml` milik folder tempat kamu berdiri (atau
induknya). Dijalankan dari `~`, `lune` gagal dengan *Failed to find tool 'lune'
in any project manifest file* — yang terbaca seperti lune belum terpasang,
padahal dia terpasang dan cuma tidak ada manifest yang menyebut versinya.
Berlaku untuk semua perintah di dokumen ini, `rojo serve` dan `git status`
termasuk.

Harness ini **harus jalan sebelum Studio dibuka**. Dia membuka instalasi Studio
sendiri (place salinan di `%TEMP%`), merebut fokus sekitar 10 detik, lalu
menutup diri. Perilakunya saat Studio sudah terbuka duluan belum pernah diuji
— lihat `tests/studio/README.md`. Exit code 0 berarti lulus.

**Lapis 1 — BOOT, sebelum apa pun yang lain.** `BOOT-01`, `BOOT-02`. Kalau BOOT
gagal, tidak ada gunanya menjalankan sisanya; yang kelihatan seperti belasan bug
gameplay biasanya satu map yang tidak ter-mount.

**Lapis 2 — main solo, F5.** Tekan **Ready** di panel lobby (solo cukup satu
pemain: `everyoneReady()` benar kalau semua pemain yang hadir ready), countdown
10 detik, lalu wave 1 jalan. Kerjakan dengan Output jendela server terlihat:

```
CORE-01                                          →  sebelum wave mulai
WAVE-03 WAVE-07 WAVE-11 WAVE-13 WAVE-15
COMBAT-01 COMBAT-02 COMBAT-03 COMBAT-04 COMBAT-13 COMBAT-15
WAVE-18                                          →  siapa yang keluar lane
CORE-02 WAVE-17                                  →  biarkan satu `basic` lolos
WAVE-19                                          →  biarkan 6+ lolos sekaligus
COMBAT-16 COMBAT-17                              →  biarkan dirimu dibunuh
COMBAT-10                                        →  serang saat sedang mati
CORE-03                                          →  biarkan Core sampai 0
```

Lima baris terakhir itu lahir dari rancangan ulang arena dan belum pernah
dijalankan siapa pun. Urutannya bukan selera: `WAVE-17` dan `WAVE-19` menuntut
kamu **sengaja membiarkan musuh lolos**, dan sejak musuh yang lolos tidak lagi
menghilang, itu berarti wave-nya tidak akan selesai sampai kamu membunuhnya —
jadi kerjakan keduanya setelah case yang butuh wave berjalan normal, bukan
sebelum.

`CORE-03` ditaruh terakhir di lapis ini karena dia **mengakhiri match**.

Tiga baris yang dulu ada di lapis ini sudah tidak ada lagi: WAVE-12, CORE-04,
dan CORE-06 `OK` lewat harness. WAVE-11 kembali ke lapis ini. Dan tiga yang masih di sini tinggal
sepotong — CORE-02 cuma perlu kamu lihat **bar Core di HUD** turun 5 (kelima
angka damage per tipe sudah dipatok), WAVE-07 cuma **jumlah serangan** (angka
HP-nya sudah dipatok), dan BOOT-02 di lapis 1 cuma **posisi karakter** (hitungan
barisnya sudah otomatis). Rinciannya per case di `docs/TEST_CASES.md` bagian
3.2.

**Lapis 3 — `COMBAT-05`, satu pass sendiri.** Nyalakan **Test → Network
Simulation → Bad Internet**, jalankan hanya case ini, lalu **matikan lagi**.
Jangan digabung dengan lapis 2: dengan lag menyala semua case lain ikut terasa
aneh dan kamu akan mengejar bug yang tidak ada.

**Lapis 4 — dua case `EDIT`, paling akhir.** `BOOT-03` (nonaktifkan
`ArenaBuilder.build()`) dan `BOOT-06` (set `DEBUG_VISIBLE_WAYPOINTS = true`).
Keduanya mengubah file di working tree, jadi menjalankannya lebih awal berarti
seluruh sisa playtest dikerjakan di atas repo yang sudah kotor. Setelah selesai,
`git status` harus bersih lagi — itu caranya tahu kedua perubahan sudah
dibalikkan.

Prakondisi `BOOT-06` tertulis "Lobby sudah ada", dan itu **lebih ketat dari yang
dia butuh sebenarnya**: yang dia uji adalah urutan waypoint di arena. Tanpa
lobby, pemain muncul di spawn arena (`BOOT-04`) dan case ini tetap bisa
dijalankan.

**Sisipkan `SHOP-16`** begitu sampai wave 10 di sesi mana pun — alasannya di
bagian 4.

### Dua hal yang jangan dicatat sebagai GAGAL

Keduanya prasyarat yang belum dipenuhi, bukan bug, dan satu baris GAGAL palsu
akan menenggelamkan yang sungguhan:

- Warn `[PlayerDataService] ... jalan dengan data default di memori` — place
  belum di-publish. Lihat bagian 5.
- ~~Warn `[MapService] Lobby tidak lengkap`~~ — **tidak muncul lagi** sejak
  `ArenaBuilder` membangun lobbynya sendiri. Kalau warn ini tetap keluar,
  dia sekarang temuan sungguhan: builder-nya gagal. `BOOT-04` berubah
  harapannya karena itu.

Isi kolom **Status** di `docs/TEST_CASES.md` sambil jalan: `OK`, `GAGAL` (tulis
apa yang terjadi), `BLOK` (prasyarat belum ada), `N/A`. Sebagian sesuai **bukan**
`OK`.

**`COMBAT-05` adalah satu-satunya case M1 yang jangan di-skip.** Dia menguji
apakah serangan terasa kena saat ping tinggi, dan itu syarat selesainya M1 di
rencana. Kalau gagal: **naikkan `Balance.MELEE_RADIUS_BONUS`, jangan cari bug
di `HitTest`.** Penyebabnya latensi, bukan geometri — toleransi longgar itu
desain yang disengaja, bukan kelalaian.

## 4. Yang ter-ship tapi belum pernah terbukti jalan

Jujur, karena ini mudah disalahpahami sebagai "sudah beres":

- **ALUR DIPECAH JADI DUA PLACE (2026-11-30), dan belum pernah dijalankan satu
  kali pun.** Ini perubahan struktural terbesar sejak repo ini ada, dan dia
  **tidak bisa diuji di Studio sama sekali** — jadi tidak ada satu lapis
  verifikasi pun di bawahnya selain type check, lint, dan 328 unit test.

  **Bentuk alurnya sekarang:**

  ```
  place LOBBY                                   place ARENA (server privat)
  ─────────────────────────────────────         ──────────────────────────────
  masuk game → layar awal                       Warmup 20 dtk
    buat room (host pilih kesulitan)              ↓
    atau gabung room (ketik kode 5 huruf)       WaveActive ⇄ Intermission
  panel loadout: pakai/upgrade/beli/craft         ↓
  layar room: daftar anggota, siap               Ended → teleport balik ke lobby
  host tekan Berangkat ──── teleport ──────────→
  ```

  **Apa yang berubah, dan kenapa:**

  | Dulu | Sekarang | Alasan |
  |---|---|---|
  | Satu server, fase `Lobby` | Dua place | Pemain tidak lagi menunggu 335 tile dan 506 objek latar dibangun cuma untuk melihat tombol "Buat room" |
  | `Lobby → Loadout 20 → Countdown 10` | `Warmup 20` | Senjata sudah dipilih sebelum berangkat; dua layar tunggu berurutan terbaca sebagai game yang macet |
  | Kesulitan divoting semua pemain | Host menentukan saat membuat room | Room sudah terlanjur dibuat sebelum voting bisa terjadi |
  | Siap = semua pemain di server | Siap = semua anggota room | Room bisa berisi orang dari server lobby yang berbeda |
  | `SetReady` + `SelectLoadout` di place match | **Nol remote C → S** milik MatchService | Kunci loadout sekarang ditegakkan oleh ketiadaan jalurnya, bukan oleh pemeriksaan state |

  **Room hidup di MemoryStore, bukan di server mana pun.** Itu inti rancangannya:
  dua server Roblox tidak berbagi memori apa pun, jadi host dan orang yang mau
  ikut room-nya belum tentu bisa saling melihat. Room jadi cuma catatan yang
  boleh dibaca dan diubah server lobby mana pun, lewat `UpdateAsync` supaya dua
  orang yang menekan Siap pada detik yang sama tidak saling menimpa. Tiap server
  lobby membaca ulang room penghuninya sekali per detik, dan loop yang sama itu
  juga yang memberangkatkan bagiannya masing-masing begitu status room berubah
  jadi `launching`.

  **Yang belum terbukti, dan daftarnya panjang:** reservasi server
  (`ReserveServer`), teleport berangkat dengan muatan, pembacaan muatan di sisi
  arena, teleport pulang, tabrakan kode room, room yang kadaluarsa di tengah
  menunggu, host yang keluar lalu digantikan anggota terlama, dan pemain yang
  gagal teleport. Tidak satu pun bisa dijalankan dari command line, dan tidak
  satu pun bisa dijalankan di Studio.

  **Pendatang yang bukan dari room dipulangkan.** Place arena memeriksa
  `game.PrivateServerId`: kosong berarti server publik, yaitu orang yang sampai
  lewat link langsung atau join teman, dan dia di-teleport balik ke lobby.
  Pemeriksaannya sengaja ada di SERVER, bukan di muatan teleport tiap pemain —
  kalau sebaliknya, satu bug kecil di pembacaan muatan akan memulangkan semua
  orang termasuk yang datangnya benar, dan game-nya tidak bisa dimainkan sama
  sekali. Pemain yang rejoin setelah koneksinya putus juga aman: dia tidak
  membawa muatan lagi, tapi server-nya tetap server privat yang sama. Kalau
  kepulangannya gagal (`LOBBY_PLACE_ID` belum diisi, misalnya saat menguji
  arena sendirian di Studio) dia dibiarkan main, bukan dikurung.

  **Kedua place harus berada di SATU experience (universe) yang sama.**
  Terbukti mahal pada 2026-11-30: arena dan lobby dipublish lewat "Create new
  game" dua kali, jadi dua experience terpisah. Di Creator Dashboard keduanya
  terlihat sama rapi, tapi `TeleportService:ReserveServer` cuma boleh memesan
  server untuk place di universe-nya sendiri — jadi tombol Buat room gagal di
  langkah paling pertama, sebelum room sempat dibuat.

  Arah perbaikannya cuma SATU, dan itu bukan selera: start place sebuah
  experience **tidak bisa diganti** setelah dibuat. Jadi yang dipertahankan
  harus experience milik LOBBY (karena start place-nya sudah lobby), dan arena
  yang pindah ke dalamnya sebagai place kedua lewat Places → Create Place.
  Arena mendapat place ID baru; experience arena yang lama ditinggalkan.
  Itu sudah dilakukan: arena sekarang place `127177469194073` di dalam
  experience lobby, menggantikan `96331319966394` yang berdiri sendiri.

  Satu jebakan kecil di dalam jebakan ini: halaman **Add a Place** di
  Creator Dashboard TIDAK bisa dipakai untuk memindahkan place arena ke
  sini. Dia menolak dengan "Cannot choose start places", karena place yang
  berdiri sendiri selalu start place experience-nya, dan memindahkannya
  keluar akan meninggalkan experience asalnya tanpa pintu masuk. Yang
  benar membuat place KOSONG baru lalu mem-publish `.rbxl` arena ke sana;
  tidak ada yang perlu dipindahkan, karena filenya sudah ada di disk.

  Sejak commit `1bbd8d2`, server lobby menguji reservasi ini **saat boot** dan
  mencetak `[RoomService] reservasi arena OK` atau warn yang menyebut kedua
  sebab yang mungkin. Jadi salah konfigurasi yang sama tidak perlu ditemukan
  lagi lewat tombol yang gagal di depan teman yang sudah menunggu.

  **Place LOBBY harus jadi start place universe-nya.** Itu yang membuat orang
  tidak pernah mendarat di arena duluan. Kalau terbalik, semua orang akan
  dipulangkan terus-menerus dan tidak ada yang bisa masuk game.

  Dua bug yang ketahuan saat menelusuri jalur ini, dan dua-duanya sudah
  ditutup: hitung mundur `Warmup` dulu jalan terus walaupun server masih
  kosong — server arena yang tidak pernah didatangi siapa pun akan memainkan
  seluruh match sendirian lalu duduk di `Ended` selamanya — dan cabang `Ended`
  memanggil kepulangan tiap 0,2 detik tanpa henti, karena timer yang sudah nol
  terus dikurangi jadi negatif.

  **Dua ID place HARUS diisi tangan sebelum apa pun bisa jalan**:
  `Config.LOBBY_PLACE_ID` dan `Config.ARENA_PLACE_ID`, dua-duanya masih `0`.
  Keduanya diperiksa saat boot dan mengeluarkan warn yang menyebut persis apa
  yang harus dilakukan — bukan saat tombol ditekan, karena tombol yang diam di
  depan teman yang sudah menunggu adalah tempat terburuk untuk menemukan
  konfigurasi yang belum diisi.

  Satu kejutan Rojo yang sempat memakan waktu dan layak dicatat: **nama node di
  project file yang sama dengan nama folder di disk membuat Rojo MENGGANDAKAN
  folder itu, bukan menggabungkannya.** `"Services": { "$path": ... }` di bawah
  node yang `$path`-nya sudah memuat folder `Services` menghasilkan DUA folder
  `Services` di place yang jadi — yang satu tanpa service bersama di dalamnya,
  dan `script.Parent.PlayerDataService` dari situ selalu nil. Itu sebabnya
  folder bersama bernama `Common`, bukan `Services`.


- **Seluruh lapisan tampilan dan gerak, dan belum satu baris pun dimainkan.**
  Diangkat dari `Gameplay.rbxl` pada 2026-10-26: enam belas file baru
  sekaligus, sekitar lima ribu baris. Tidak ada satu pun yang pernah dilihat
  manusia di dalam game ini, dan sifatnya membuat unit test tidak banyak
  menolong -- yang dinilai di sini "apakah kelihatan benar", dan itu cuma bisa
  dijawab dengan melihat.

  Yang masuk, dikelompokkan menurut apa yang akan terlihat kalau dia salah:

  **Karakter pemain TIDAK termasuk, dan itu perubahan di hari yang sama.**
  Yang diangkat dari `Gameplay.rbxl` juga membawa rancangan karakter "Teknisi
  IT": seragam, rompi, visor, dan ransel dari Part, di atas badan yang
  warnanya ditimpa per bagian tubuh. Rancangan itu **dicabut atas permintaan**
  -- yang spawn sekarang avatar Roblox milik akun pemain sendiri.
  `CharacterDesign.luau` dihapus dan `CharacterService` tinggal menjaga tiga
  hal: `LoadCharacterAppearance` kembali `true` (sebelumnya sengaja `false`,
  dan itu PROPERTI PLACE, bukan file, jadi menghapus rancangan dari disk saja
  tidak akan mengembalikan avatar siapa pun), cuma ada satu `Animate` di dalam
  karakter, dan aksesori akun disetel `CanQuery = false` supaya topi atau
  sayap rekan setim tidak menghentikan raycast bidikan orang lain.

  Yang hilang bersamanya dan perlu dilihat saat playtest: pemain dan musuh
  dulu dibedakan lewat warna -- pemain sisi dingin, musuh sisi panas. Avatar
  akun bisa berwarna apa saja, termasuk merah menyala, jadi sekarang yang
  membedakan **tinggal siluet**. Kalau di layar ramai ternyata masih tertukar,
  yang perlu ditambah penanda di sisi pemain (outline atau nameplate), bukan
  warna musuh digelapkan.

  **Arena dibangun dari kode, bukan dari file.** `ArenaBuilder` merakit arena,
  lobby, dan latar belakang dari `ArenaLayout` saat server start;
  `SceneryService` menyetel pencahayaan, kabut, dan atmosphere.

  **`assets/Arena.rbxmx` tidak lagi di-mount sejak 2026-11-27**, dan alasannya
  layak dibaca sekali. Dia sempat dibiarkan ter-mount sebagai jaring pengaman
  kalau builder gagal di tengah jalan. Tapi file itu arena graybox PRA-migrasi
  dengan **dua** lane (Lane1 dan Lane2, tujuh waypoint masing-masing),
  sementara kodenya tiga -- jadi yang dia tawarkan bukan arena sederhana yang
  masih bisa dimainkan, melainkan game yang menebar musuh ke lane yang tidak
  punya bentuk fisik.

  Dan dia menagih harga tiap hari: karena arena sungguhan baru ada setelah
  server hidup, satu-satunya yang terlihat di **Edit mode** adalah file itu.
  Membuka place-nya berarti melihat graybox dua lane tanpa lobby, tanpa latar,
  tanpa pencahayaan -- yang terbaca persis seperti seluruh pekerjaan migrasi
  dibatalkan. Itu betulan terjadi ke Daffa pada 2026-11-27.

  Sekarang `Workspace` tidak memetakan apa pun. Di Edit mode dia KOSONG, dan
  itu jujur: arena memang belum ada sebelum F5. Filenya tetap di git sebagai
  arsip; `docs/ARENA.md` yang menjelaskan cara membuatnya sudah diberi
  penanda kedaluwarsa. Kalau builder gagal sekarang, pemain jatuh tanpa lantai
  -- kegagalan yang tidak bisa disalahpahami sebagai "arenanya cuma jelek" --
  dan warn `[ArenaBuilder]` ada di Output.

  **Arena barunya punya TIGA lane.** Kode tidak pernah mematok dua; yang
  mematok cuma harness, dan patokannya sudah diperbarui. Yang perlu dilihat
  saat playtest: delapan musuh wave 1 sekarang terbagi 3-3-2, bukan 4-4.

  **Animasi dihitung, bukan diputar.** `Poses` menghasilkan pose tiap frame dan
  `CharacterAnimatorController` menuliskannya ke Motor6D.
  `StarterCharacterScripts/Animate` sengaja kosong untuk menahan Animate
  bawaan Roblox: dua penulis pada satu sendi tidak menghasilkan salah satu
  menang, melainkan karakter yang berkedip bergantian. **Kalau karakternya
  bergetar, itu gejala pertama yang harus dicari.**

  **`StarterPlayer.AvatarJointUpgrade` WAJIB `Disabled`, dan ini temuan
  playtest pertama (2026-11-27).** Roblox sedang memigrasi rig R15: sendinya
  bukan lagi `Motor6D` melainkan `AnimationConstraint`, dengan nama yang
  PERSIS SAMA (Root, Waist, Neck, LeftShoulder, ...). Place yang tidak
  menyetel properti ini ikut migrasi itu, dan akibatnya tidak terbaca sebagai
  error apa pun: `CharacterAnimatorController` mencari `Motor6D`, menemukan
  **nol**, dan karena Animate bawaan sudah ditahan oleh stub kosong,
  karakternya **meluncur tanpa animasi sama sekali** -- bukan animasi yang
  salah, tapi patung yang bergeser.

  `default.project.json` sekarang menyetelnya `Disabled`, dan itu terbukti:
  sebelum → `motor6d=0`, sendinya `AnimationConstraint`, Output berisi
  `animasi DAFFAARDHANA berjalan tanpa 13 sendi`. Sesudah → `motor6d=15` dan
  `animasi aktif untuk DAFFAARDHANA (13 sendi)`.

  Dua hal yang perlu disadari. Pertama, **place yang dibuat tangan di Studio
  tidak kebagian** properti ini; dia cuma ikut kalau place-nya dibangun atau
  disinkronkan dari `default.project.json`. Kedua, ini **menunda migrasi
  Roblox, bukan menyelesaikannya**: suatu saat opt-out-nya hilang, dan saat
  itu `CharacterAnimatorController` harus bisa menulis ke
  `AnimationConstraint`, bukan cuma ke `Motor6D`. Itu utang yang sudah punya
  tanggal jatuh tempo, cuma belum diketahui tanggalnya.

  Catatan kecil yang mahal: pesan peringatan animator dulu menyarankan
  "kalau rig-nya R6, setel Avatar Type ke R15". Saran itu **salah** untuk
  kasus ini -- rig-nya memang sudah R15 -- dan sempat membuat pelacakannya
  berputar ke arah yang keliru. Pesannya sudah dibetulkan: sekarang dia
  membedakan "semua sendi hilang" (joint upgrade) dari "sebagian hilang"
  (R6 atau replikasi yang belum selesai).

  **Gerak pemain jadi tiga sikap badan.** Shift lari, C jongkok, Q dash, dan
  ketiganya memakai stamina: sprint menguras, jongkok memulihkan paling cepat.
  Server yang menegakkannya (`MovementService` membaca `MoveRules`), client
  cuma mengirim niat lewat `MoveIntent` dan menggambar bar staminanya dari
  modul yang sama.

  **Ini menggantikan jongkok yang mendarat sehari sebelumnya**, dan bukan
  karena yang lama jelek: keduanya mengikat tombol C dan menulis `WalkSpeed`
  yang sama, jadi mereka tidak bisa hidup berdampingan. `CrouchService`,
  `CrouchRules`, remote `SetCrouch`, dan kedelapan unit test-nya dicabut. Yang
  menggantikan lebih lengkap di satu hal yang kemarin dicatat sebagai
  kekurangan: **lututnya benar-benar menekuk**, karena pose jongkoknya dihitung
  seperti pose lain.

  Yang BELUM ada dan tetap jadi kekurangan: **tidak ada tombol gerak di layar
  sentuh**. Shift, C, dan Q semuanya keyboard, jadi pemain mobile tidak bisa
  lari, jongkok, maupun dash.

  `MoveRules` kini punya 26 test di `tests/MoveRules.spec.luau`, dan dia yang
  didahulukan karena satu-satunya modul di kelompok itu yang di-require DUA
  SISI jaringan: histeresis sprint dibuktikan dari kedua arahnya, sprint di
  tempat yang memulihkan alih-alih menguras, clamp stamina di kedua ujung, dan
  satu test yang menyapu seluruh kombinasi masukan `resolveStance` untuk
  membuktikan nilai baliknya selalu punya kecepatan dan tinggi lompat, yaitu
  yang mengikat atribut `Stance` yang ditulis server ke animator yang
  membacanya di tiap client.

  Empat modul murni sisanya -- `ArenaLayout`, `EnemyVisuals`, `Poses`,
  `WeaponVisuals` -- **masih belum punya satu unit test pun**, dan keempatnya
  memang lebih sulit: yang dinilai di sana "apakah kelihatan benar".

- **Mekanik sandera boss Locker (opsi A).** Locker menonaktifkan efek upgrade
  tim yang sudah dibeli selama dia hidup; `purchases` tetap utuh, cuma efeknya
  nol. Terimplementasi di `ShopService.setSuspended` + `Locker.luau`, dan unit
  test memastikan `ShopRules.modifiers({})` memberi pengali dasar `1`/`1` —
  mekanik ini bergantung pada itu. Tapi **mengukur damage butuh Player dan
  Humanoid**, jadi harness tidak bisa menyentuhnya.

  `SHOP-16` adalah satu-satunya cara tahu dia benar-benar bekerja: hitung
  berapa serangan untuk membunuh satu musuh `basic` tiga kali — sebelum boss
  spawn, saat boss hidup, setelah boss mati. Angka tengah harus naik seperti
  belum pernah upgrade, lalu kembali.

  Kalau angka di fase tengah **tidak** naik, itu bug implementasi
  (`getModifiers` tidak terpanggil ulang saat sandera dipasang), bukan soal
  balancing.

- **Seluruh M2 sampai M5.** Kodenya ada dan CI hijau, tapi belum ada satu pun
  match yang pernah dimainkan dari lobby sampai layar hasil oleh manusia.

- **Damage musuh ke PEMAIN.** Damage ke base dipatok harness untuk kelima tipe,
  tapi memukul pemain butuh Humanoid, jadi harness cuma bisa men-skip-nya
  (`damage.pukulanKePlayer`). Yang terbukti baru pengalinya sendiri lewat unit
  test `EnemyAI.playerDamage`. Jadi "berapa pukulan sampai pemain mati" —
  `basic` 4, `fast` 7, `tank` 2, Splitter 2, Locker 1 — belum pernah diuji
  seorang pun. `COMBAT-16` dan `COMBAT-17` yang menutupnya.

- **Hadiah koin per wave dan harga toko yang naik.** Seluruh angkanya dipatok
  unit test (kurva 200 sampai 1300, total 5.300 / 10.600 / 21.200, dan kurva
  harga 200 sampai 1490), tapi jalurnya dari wave selesai sampai saldo di HUD
  belum pernah dilihat manusia. Yang paling mudah salah dan paling sunyi
  kalau salah: hadiah **wave terakhir**. Kodenya sempat punya urutan yang akan
  melewatkannya, karena `onWaveCleared` memanggil `endMatch` lalu `return`.

- **Fase `Loadout`.** State barunya ada di `MatchService` dan daftar state yang
  membolehkan `SelectLoadout` dipatok unit test (`MatchRules.canSelectLoadout`),
  tapi seluruh fase ini **tidak bisa disentuh harness sama sekali**: keluar dari
  `Lobby` butuh `everyoneReady()`, yang butuh Player, dan harness tidak bisa
  membuat satu pun. Jadi yang belum pernah dilihat: timer 20 detik berjalan,
  tombol mana yang hidup dan mati selama fase itu, dan — yang paling mudah
  salah — bahwa **tingkat kesulitan** yang diganti di dalam fase itu benar-benar
  berlaku. `lockDifficulty()` dipindah ke akhir fase justru untuk itu, dan kalau
  pemindahannya salah, gejalanya adalah tingkat yang dipilih diabaikan tanpa
  pesan apa pun sementara senjatanya diterima.

- **Tiga alur upgrade per senjata.** Seluruh aturannya dipatok unit test
  (`pathChoiceRequired`, `canUpgrade` dengan `pathId`, `pathToApply`,
  `Balance.weaponStats` lintas tiga tingkat), termasuk yang paling mahal kalau
  salah: **alur yang sudah terpilih tidak bisa diganti**, dan alur **tidak bisa
  dikunci sebelum level 4**. Yang belum pernah dilihat manusia: panel
  pemilihannya di layar, dan `data.weapons[id].path` yang benar-benar bertahan
  setelah keluar dan join lagi — yang terakhir butuh place yang sudah
  di-publish, jadi dia terkunci di belakang bagian 5.1.

- **Tiga dari enam efek alur.** Slow, zona jebakan, dan tanda sudah dipatok
  harness di engine sungguhan (`tests/studio/cases/path_effects.luau`): slow
  benar-benar memperlambat Part yang bergerak, zona memberi damage sebanding
  waktu dan terbuang saat `clearAll`, dan tanda mengalikan damage dari sumber
  yang tidak punya pemain. **Tiga sisanya tidak bisa disentuh harness sama
  sekali**, karena ketiganya masuk lewat `CombatService.onAttack` yang menuntut
  Player: **splash**, **kerucut melee yang melebar**, dan **pengurangan damage
  yang masuk ke pemain**. Matematikanya punya unit test
  (`tests/CombatEffects.spec.luau`), tapi kabelnya belum pernah dibuktikan.

  Yang paling mahal di antara ketiganya: splash yang mengenai target utamanya
  **dua kali**. Gejalanya cuma damage yang lebih besar daripada yang tertulis di
  panel — tidak ada error, tidak ada yang kelihatan rusak, dan pemain yang
  diuntungkan tidak akan melaporkannya. `CombatEffects.withinRadius` punya test
  untuk pengecualiannya, tapi yang menyusun daftar pengecualiannya
  `CombatService`, dan bagian itu belum teruji.

- **Papan wave tertinggi.** Aturannya dipatok 13 unit test
  (`tests/LeaderboardRules.spec.luau`), termasuk yang paling mahal kalau
  salah: **catatan tidak pernah turun**, diuji dua kali karena aturan itu
  dipakai di dua tempat yang sifatnya berbeda -- transform `UpdateAsync` yang
  memutuskan tulisan ke OrderedDataStore dibatalkan, dan `merge` yang menjahit
  rekor baru ke papan di memori. Kalau keduanya tidak sepakat, papan di layar
  bisa menunjukkan angka yang lebih tinggi daripada yang tersimpan, dan
  selisihnya baru ketahuan setelah server restart -- papannya "turun sendiri".

  Harness membuktikan dua hal saja, dan keduanya di case `boot`: remote
  `GetLeaderboard` benar-benar terdaftar di engine sebagai RemoteFunction, dan
  jalur tanpa OrderedDataStore menghasilkan papan kosong yang diam. **Sisanya
  terkunci di belakang publish**, karena OrderedDataStore tidak jalan sama
  sekali di place yang belum pernah di-publish: tidak ada satu catatan pun
  yang pernah ditulis atau dibaca sungguhan. Lihat LB-01 sampai LB-05.

- **Toko Match sekarang menjual UPGRADE SENJATA, bukan lima item.**
  Permintaan Daffa, 2026-10-25. Tiap jeda antar wave pemain bisa menaikkan satu
  level senjata yang sedang dia pakai, dibayar cash, dan di level 4 dia memilih
  satu dari tiga alur. Seluruh aturannya dipatok 19 unit test di
  `tests/MatchUpgradeRules.spec.luau`, termasuk yang paling mahal kalau salah:
  alur **tidak** tersimpan sebelum titik percabangan, dan alur yang sudah
  terpilih tidak bisa diganti di match yang sama.

  Tiga hal yang belum pernah dilihat manusia, dan ketiganya cuma bisa dilihat
  dengan bermain: panel upgrade di layar saat jeda, tiga kartu alur yang
  menggantikan tombol tunggal di level 4, dan -- yang paling mudah salah --
  **cash yang berkurang persis sebesar angka yang tertulis di tombol**. Harga
  dibaca dari save SEBELUM naik; kalau urutannya terbalik pemain dibebani harga
  level berikutnya, dan selisihnya tidak terlihat sampai ada yang
  membandingkan.

  **Level dan alur dimulai ulang tiap match**, karena cash habis tiap match.
  Itu bukan efek samping: alur yang terkunci selamanya cuma pernah dialami
  sekali per senjata, sementara alur yang dipilih ulang tiap match adalah
  keputusan yang diambil berkali-kali. `data.weapons[id].level` yang permanen
  tidak dibaca `CombatService` lagi dan tidak pernah naik.

- **Cash jadi per pemain, bukan satu kolam tim.** Ikut berubah bersamanya, dan
  harus: upgrade senjata milik satu orang, jadi kolam bersama berarti tiap
  orang di tim berempat cuma kebagian seperempat anggaran dan yang paling cepat
  menekan tombol memakai uang bersama untuk dirinya sendiri. `MatchCoins`
  sekarang `FireClient`. Cash dari musuh mati masuk ke yang membunuhnya; musuh
  yang mati tanpa pembunuh (zona jebakan, turret, mekanik boss) dibayarkan ke
  semua peserta, supaya alur Jebakan tidak justru menghasilkan lebih sedikit
  karena dia bekerja sendiri.

  Anggaran satu run penuh per pemain: **5.300** dari hadiah wave ditambah cash
  dari membunuh (1.394 solo, 513 per orang berempat), jadi 6.694 solo dan 5.813
  berempat. Menaikkan satu senjata dari level 1 ke 10 butuh **5.951**. Jadi
  level maksimum bisa dicapai dalam satu run, tapi cuma kalau hampir seluruh
  cash ditumpahkan ke satu senjata. **Itu tebakan pertama yang menunggu
  playtest, bukan angka yang sudah terbukti.**

- **Mekanik sandera boss Locker sekarang HAMPA.** Dia menyandera efek upgrade
  TIM yang dibeli dari kelima item toko. Kelima item itu dimatikan, jadi tidak
  ada lagi yang bisa disandera: `getModifiers` mengembalikan pengali dasar
  `1`/`1` dengan atau tanpa sandera. Mekanik andalan boss wave 10 karena itu
  tidak melakukan apa-apa sampai dia diarahkan ke sesuatu yang lain.

  Kandidat yang paling jelas: menyandera level senjata DALAM MATCH selama
  Locker hidup -- analogi ransomware-nya justru lebih tepat di sana, karena
  yang disandera jadi barang yang baru saja dibeli pemain dengan cash-nya
  sendiri. Tapi itu keputusan desain yang belum diambil, dan menyandera
  seluruh level bisa jadi jauh lebih kejam daripada menyandera +10% damage.
  SHOP-16 yang dulu satu-satunya cara membuktikan mekanik ini tidak bisa
  membuktikan apa pun sekarang.

  **Daffa menunda keputusannya sampai sesudah playtest (2026-10-25)**, dan
  alasannya masuk akal: seberapa kejam sandera yang pantas tergantung seberapa
  mahal level senjata itu terasa saat dimainkan, dan harga 150 x1.35 sendiri
  masih tebakan pertama. Sampai itu diputuskan, wave 10 dimainkan dengan boss
  yang mekanik andalannya tidak melakukan apa-apa -- itu keadaan yang
  diketahui, bukan bug yang perlu dilaporkan.

- **Ketiga senjata terbuka sejak awal, dan ini SEMENTARA.**
  `Config.DEFAULT_DATA.weapons` sekarang memuat `weapon_starter`,
  `weapon_ranged`, dan `weapon_boss_a` di level 1 (permintaan Daffa,
  2026-10-25). **Upgrade tetap bayar koin**; yang dimatikan pintu masuknya,
  bukan ekonominya, jadi harga 50 untuk level 1 ke 2 dan kurva x1.35 di atasnya
  tidak berubah sedikit pun.

  Dilakukan lewat `DEFAULT_DATA`, bukan lewat `Config.DEV_ALL_WEAPONS`, dan
  bedanya bukan gaya: flag itu memberi senjata di MEMORI saja, sementara
  `canUpgrade` membaca `data.weapons` langsung -- lewat flag, senjatanya bisa
  dipakai tapi upgrade-nya ditolak "belum dimiliki" selamanya. Dua unit test
  baru di `tests/ProgressionRules.spec.luau` yang menjaganya.

  Yang perlu disadari sebelum ini dibalikkan: begitu data pernah tersimpan,
  ketiga senjata sudah ada di DataStore dan tidak bisa dibedakan dari senjata
  yang dibeli. Menghapus baris di `Config.luau` TIDAK mengambilnya kembali;
  yang mengambilnya cuma menaikkan `Config.DATASTORE_NAME`. Hari ini biayanya
  nol karena place-nya belum pernah di-publish.

  Akibatnya untuk playtest: setiap baris yang prakondisinya "senjata belum
  dimiliki" tidak bisa dijalankan apa adanya lagi -- MATCH-22 dan MATCH-23
  yang justru menguji flag dev itu sendiri, SEC-02, dan beberapa baris PROG dan
  COMBAT. Rinciannya per case di `docs/TEST_CASES.md`.

  Tiga pesan penolakan ikut jadi **tidak terjangkau** selama keadaan ini
  berlaku, dan itu bukan kebetulan melainkan urutan gerbangnya: `canBuy` dan
  `canCraft` memeriksa kepemilikan SEBELUM `acquire.method`, jadi yang pulang
  selalu "sudah kamu miliki." dan bukan "tidak dijual dengan koin." /
  "tidak dibuat dengan material."; dan `onSelectLoadout` membuang id senjata
  yang tidak dikenal secara diam-diam sebelum memeriksa kepemilikan, jadi
  "Senjata itu belum kamu miliki." tidak punya satu pun id yang bisa
  memicunya. Ketiganya kembali hidup sendiri begitu senjata dikunci lagi --
  yang perlu dijaga cuma jangan sampai ada yang menghapusnya karena mengira
  kode mati.

  Dan satu akibat yang tidak kelihatan dari panel lobby: **material drop boss
  sekarang tidak bisa dibelanjakan sama sekali.** Satu-satunya yang pernah
  memakainya craft Fork Bomb, dan Fork Bomb sudah dimiliki sejak awal. Layar
  hasil tetap mengumumkan "Material: material_a x1" tiap boss mati, jadi
  pemain tetap dijanjikan sesuatu yang tidak ada tempat membelanjakannya.
  Bukan bug, tapi janji yang menggantung selama keadaan ini berlaku.

- **Mata uang dalam match sekarang bernama "cash", bukan "koin".** Koin tetap
  nama mata uang global di lobby. Keduanya pernah sama-sama disebut "koin", dan
  itu membuat pemain menabung mata uang yang salah untuk barang yang dia incar
  -- satu-satunya tanda bahwa dia salah adalah angka yang tidak pernah naik.

  Yang TIDAK ikut berganti nama: field dan remote. `MatchCoins`, `addCoins`,
  `context.coins`, dan `Enemies[...].matchCoins` tetap memakai kata coins,
  karena nama remote dipatok `docs/DEVELOPMENT_PLAN.md` bagian 3.6 dan
  mengubahnya berarti mengubah kontrak jaringan untuk sebuah pergantian kata di
  layar. Aturannya: dibaca PEMAIN berarti "cash", dibaca programmer berarti
  tetap coins. Catatan lengkapnya di header `ShopService.luau`.

- **Zona jebakan tidak punya Part.** Efeknya bekerja; tempatnya tidak terlihat.
  Jadi pemain melihat musuh melambat dan kehilangan HP tanpa sebab yang
  terlihat. Ini kekurangan yang diketahui dan dicatat di `TEST_CASES.md` bagian
  5.3, bukan bug — menggambarnya butuh aset, dan itu M7.

- **`Config.DEV_ALL_WEAPONS`.** Default `false`, jadi jalur ini tidak pernah
  aktif di CI maupun di harness. Unit test memastikan `ownedWeapons` dan
  `equippedWeapon` setuju soal senjata yang sama, termasuk bahwa `canBuy`,
  `canCraft`, dan `canUpgrade` TIDAK ikut flag — tapi "memilih Packet Rifle lalu
  benar-benar mengayunkan Packet Rifle" cuma bisa dibuktikan dengan mengukur
  damage, dan itu butuh Player. Kalau flag ini dinyalakan untuk mencoba senjata,
  **kembalikan ke `false` sebelum commit**; nilainya tidak pernah masuk
  DataStore, tapi pembelian senjata jadi tidak bisa diuji selama dia hidup.

### 4.x Menu lobby digambar ulang dari mockup (2026-11-30)

Seluruh UI place lobby diganti mengikuti `malware-invasion-menu.zip` (mockup
HTML + 21 PNG ikon, dibuat di sesi lain). **Belum pernah dijalankan satu kali
pun di Studio maupun di client Roblox** -- yang ada di bawahnya cuma stylua,
selene, dua pass type check, dan 351 unit test.

**Yang sekarang ada:**

- `src/clientcommon/MenuKit.luau` -- bahasa visual menu: navy, sudut 28px,
  badge, chip, slider, toast, modal. **Terpisah dari `UiKit.luau`** yang tetap
  jadi bahasa HUD arena; mengubah `UiKit` jadi navy akan mengubah HUD arena
  juga.
- `src/clientcommon/Icons.luau` -- satu tempat untuk 21 ikon. `MODE = "name"`
  merujuk gambar lewat `rbxgameasset://Images/<nama>` (Asset Manager, tanpa ID);
  kalau format itu ternyata tidak memuat, tukar ke `"id"` dan isi `assetId` per
  entri. **Tiap slot punya cadangan teks**, jadi layar tetap utuh tanpa satu
  gambar pun.
- `src/clientcommon/WeaponViewport.luau` -- senjata ditampilkan sebagai model
  3D berputar, dirakit dari `WeaponVisuals.luau` (data yang sama yang dipakai
  server untuk senjata di tangan pemain). Tidak ada model yang perlu diunggah,
  dan senjata di menu dijamin sama bentuknya dengan di arena.
- `MenuController` -- pemilik satu ScreenGui, satu panggung berskala
  (`UIScale`, desain 1280x720), daftar layar, dan `go()`. Layar Room DIKUNCI
  lewat `lock("room")`: pemain di dalam room tidak bisa membuka Loadout, karena
  senjata yang diganti setelah room berangkat tidak ikut ke arena.
- `RoomController` -- Join Room (daftar + filter + cari host + password modal),
  Create Room (mode, akses, ringkasan, senjata), layar Room (4 slot pemain).
- `LobbyController` -- layar Loadout: tiga kartu 3D + panel detail.
- `SettingsController` + `src/shared/Modules/Settings.luau` + remote
  `SetSettings` + field `settings` di `PlayerData`.
- `LeaderboardController` -- jadi modal.
- `MenuCameraController` -- latar menu adalah ARENA SUNGGUHAN: place lobby
  sekarang memanggil `ArenaBuilder.build()` dan `SceneryService.build()` (dua
  modul itu pindah ke `src/servercommon`), kamera berpindah di antara empat
  sudut yang dihitung dari kotak pembatas arena, dengan `BlurEffect` 18.

**Harga yang disadari:** place lobby tidak lagi kosong. Dia membangun 335 tile
dan ratusan objek latar saat boot, jadi waktu muatnya tidak lagi nol. Itu
pertukaran yang diminta, bukan sisa copy-paste.

**Tiga tempat mockup TIDAK diikuti, dan alasannya:**

1. **Tombol Siap tetap ada di layar Room** walaupun mockup tidak punya.
   `RoomRules.canStart` mensyaratkan semua anggota menandai dirinya siap, dan
   host tidak dikecualikan. Tanpa tombol itu, Berangkat tidak pernah bisa
   ditekan.
2. **Tidak ada tombol Upgrade di Loadout.** Upgrade senjata hidup di dalam
   match dan dibayar cash match (`MatchUpgradeRules`). Versi panel sebelumnya
   menggambar tombol "Upgrade <harga>" yang penangan kliknya dimulai dengan
   `if ProfileStore.owns(weaponId) then return` -- tombol yang terlihat hidup
   dan tidak melakukan apa pun. Itu ikut hilang.
3. **Leaderboard tetap dua tab**, bukan satu daftar gabungan: server menyimpan
   papan per tingkat kesulitan, dan wave 20 di Hard bukan pencapaian yang sama
   dengan wave 20 di Normal.

**Yang belum ada dari mockup:** tab Settings "Kontrol" (rebind tombol) dan
"Tampilan" (angka damage, info wave). Keduanya milik place ARENA -- rebind
dibaca `InputController`, dua sisanya HUD -- jadi keduanya pekerjaan
tersendiri, bukan dua tab tambahan.

**Audio: game ini belum punya satu pun suara.** Tidak ada `Instance.new("Sound")`
di seluruh `src/`. Tiga slider audio menyetel dua SoundGroup
(`SoundVolumes.luau`) yang sudah siap dipakai, dan layarnya mengatakan itu apa
adanya ke pemain. Setelan kualitas efek dan guncangan kamera DIPAKAI sekarang:
`CameraController.shake` menolak kalau guncangan dimatikan, dan `FxController`
memotong jumlah pecahan serta jatah efek per detik sesuai kualitas.

### 4.z Tiga bentuk senjata wave 5 digambar (2026-12-01)

Palu, rod, dan perisai sekarang punya bentuknya sendiri di
`WeaponVisuals.luau`, dirakit dari Block, Ball, dan Cylinder saja -- tanpa
mesh, tanpa union, tanpa satu pun aset diunggah. **Belum pernah dilihat di
Roblox satu kali pun**; yang ada di bawahnya stylua, selene, dan 358 unit test,
ditambah pratinjau di browser yang bukan Roblox.

**Ukurannya, dan kenapa sebesar itu:**

| Bentuk | Panjang (muzzle) | Yang membuatnya terbaca |
| --- | --- | --- |
| Hotfix Hammer | 6.6 stud | gagang 0.42 lawan kepala 2.1 -- rasio lima kali |
| Debug Rod | 6.0 stud | selongsong neon dominan, dipotong pegangan gelap di tengah |
| Firewall Shield | 1.55 stud | lebar, bukan panjang: muka 2.7 stud, pelek 2.9 |

Palu dan rod **melanggar aturan "panjang siluet = jangkauan"** yang dipegang
sisa file itu, dan itu dilanggar sadar: dua-duanya lebih panjang dari tinggi
pemainnya sendiri. Yang menahan salah baca bukan panjangnya tapi perbandingan
tebal, karena tidak ada senjata jarak jauh di file ini yang punya rasio
segitu. Perisai melanggar aturan yang sama dari arah berlawanan -- muzzle-nya
cuma 1.55 stud -- dan dia satu-satunya yang memakai sumbu asli Cylinder, jadi
dia dibawa menempel di sisi luar lengan kanan, bukan melayang seperti piring
di depan telapak tangan.

**Alat yang ikut masuk: `tools/weapon-preview/`.** Ukuran sebesar itu tidak
bisa diputuskan dari angka di berkas Luau, jadi ada harness browser yang
memuat `WeaponVisuals.luau` dan `Abilities.luau` apa adanya lewat
`luau.load`, lalu menggambar keempat senjata di satu halaman dengan boneka
berskala pemain. Dia **tidak mengetik ulang satu angka pun**, dan hasil
dump-nya (`weapons.js`) tidak di-commit supaya tidak jadi sumber kebenaran
kedua. `tools/` tidak dipetakan Rojo dan tidak disentuh stylua, selene,
maupun type check -- lihat `tools/weapon-preview/README.md`.

**`docs/AREA_SERANGAN.md`** mencatat sembilan area serangan: bentuk, ukuran,
dan dari medan `Abilities.luau` mana angkanya datang. Dua hal langsung
kelihatan begitu areanya digambar, dan dua-duanya keputusan desain yang
menunggu ditinjau: kerucut tersempit masih 120 derajat (Ayun Lebar 180 penuh,
jadi arah bidik tidak berpengaruh sama sekali), dan jangkauannya kira-kira
empat kali panjang senjata yang terlihat mengayun. **Tidak ada satu angka di
`Abilities.luau` yang diubah** untuk dokumen itu.

**Yang BUKAN dijanjikan bagian ini:**

- **Gerakan di harness bukan gerakan game.** Animasi arena dihitung tiap frame
  oleh `FxController`; yang di harness ditulis terpisah untuk menilai siluet
  dan panjang, dan panjang tiap klipnya dipilih supaya enak dilihat, bukan
  disalin dari `cooldown`.
- **Game belum menggambar area serangan untuk pemain.** Itu alat bantu desain.
  Kalau area ini mau muncul sebagai telegraf serangan, tempatnya `FxController`
  dan itu belum dikerjakan.
- **Bahan dan cahaya di harness tidak sama dengan Roblox.** Neon di sana cuma
  warna datar, jadi yang terbukti bentuk dan kontras, bukan kilaunya.

### 4.aa Core diisi penuh tiap wave baru (2026-12-07)

`MatchService.startNextWave` memanggil `CoreService.heal(getMaxHp())` sebelum
musuh di-queue. Jadi kerusakan Core tidak lagi menumpuk antar wave: setiap wave
dimulai dari 1000 HP, dan yang bisa membunuh tim cuma satu wave yang gagal
ditahan sampai habis.

**Kenapa `heal` dan bukan `reset`:** `reset` juga membersihkan flag
`destroyed`, dan Core yang hancur berarti match sudah kalah -- memanggilnya di
sini bisa membatalkan kekalahan yang sudah diumumkan. `heal` menolak Core yang
hancur, jadi jalur itu tertutup tanpa pengecekan tambahan.

**Yang BUKAN janji:**

- **Belum diuji di game.** Yang hijau stylua, selene, dua pass type check, dan
  358 unit test -- dan tidak satu pun dari itu menjalankan `startNextWave`.
  `MatchService` punya dependensi Roblox, jadi dia tidak bisa masuk set Lune;
  buktinya harus dari main langsung atau dari harness Studio.
- **Tidak ada unit test untuk aturan ini.** Alasannya di atas, bukan karena
  terlupa.
- **`shop_core_repair` jadi jauh lebih lemah** -- dia menyembuhkan 15% maxHp,
  dan sekarang gratis penuh tiap wave. Belum jadi masalah nyata karena
  `Config.MATCH_SHOP_ITEMS_ENABLED` masih `false`; kalau shop dinyalakan lagi,
  item itu perlu ditimbang ulang.

### 4.ab Panel panduan F1 dihapus dari arena (2026-12-07)

`GuideController.luau` dihapus seluruhnya, beserta require dan `start()`-nya
di `src/client/init.client.luau`. Panel tiga tab (Cara Bermain / Musuh /
Coming Soon) tidak ada lagi di arena, dan F1 tidak lagi melakukan apa pun.

**Kenapa dihapus, bukan diperbaiki:** sejak kunci bahu masuk, kursor terkunci
di tengah layar sepanjang match, jadi tombol X panelnya tidak bisa diklik --
panel yang terbuka tidak bisa ditutup lagi. Itu bisa diperbaiki dengan
menambahkan panel ini ke `uiWantsMouse()` di `InputController`, tapi Daffa
memilih membuangnya.

**Utang yang ikut terlihat dari sini:** `uiWantsMouse()` sekarang cuma
melepas kursor untuk panel pilihan stat (`FormController`). Panel apa pun yang
ditambahkan ke arena nanti akan mengalami hal yang sama kalau lupa didaftarkan
di sana. `ResultController` dan `InfoCardController` belum diperiksa untuk ini.

### 4.ac Audit UI arena terhadap kunci bahu (2026-12-07)

Setelah panel panduan dihapus, seluruh UI arena diperiksa: mana yang punya
tombol, dan mana yang jadi tidak bisa dipakai karena kursor dipaku di tengah
layar.

| UI | Punya tombol? | Terkunci? |
|---|---|---|
| `FormController` (pilihan stat) | ya, 3 kartu | tidak -- terdaftar di `uiWantsMouse()` |
| `InfoCardController` (kartu boss) | ya, "Tutup" | **ya** -- sudah diperbaiki, lihat bawah |
| `StanceController` (LARI/JONGKOK/DASH) | ya, 3 tombol | tidak -- hanya dibuat di perangkat sentuh tanpa keyboard |
| `ResultController` (layar hasil) | tidak | tidak -- menutup sendiri |
| `HudController`, `AbilityBarController`, `TutorialController` | tidak | tidak |

**Yang diperbaiki:** kartu info boss sekarang bisa ditutup dengan tombol **E**,
dan labelnya berbunyi "Tutup  (E)". Sebelumnya kartu itu menahan layar 18 detik
penuh tanpa bisa dilewati -- tepat saat pecahan boss masih berjalan ke Core.

**Kenapa E dan bukan melepas kursor:** melepas kursor akan mematikan bidikan
selama 18 detik di tengah pertarungan. Kartu itu cuma perlu satu perintah
"tutup", bukan kursor. Ketiga jalan tutup (tombol, E, auto-hide) sekarang lewat
satu fungsi `hide()`, supaya `hideToken` tidak pernah lupa dinaikkan -- token
yang tertinggal akan membuat auto-hide lama menutup kartu berikutnya.

**Yang BUKAN janji:** belum diuji di game. Bukti butuh boss dikalahkan dulu,
dan itu wave 5 ke atas.

### 4.ad Senjata tidak muncul di tangan — diperbaiki, penyebab belum pasti (2026-12-07)

Daffa masuk arena dan tangannya kosong. Setelah `weaponPresent()` masuk
(commit 1b017ab) senjatanya muncul, dan itu dikonfirmasi langsung di game.

**Dua cacat yang diperbaiki sekaligus, dan itu sebabnya penyebabnya belum
pasti:**

1. Pemeriksaan berkala cuma membandingkan id, tidak pernah melihat karakter.
   Model yang hilang setelah terpasang tidak akan pernah dibangun ulang.
2. `buildWeapon` yang gagal tidak mengosongkan `equipped`, jadi percobaan
   berikutnya bisa dilewati penjaga yang sama.

Keduanya cacat nyata, tapi karena dikirim bersama, tidak ada cara tahu yang
mana yang menyembuhkan gejalanya.

**Yang sudah pasti:** satu-satunya `:Destroy()` atas Model `Weapon` di seluruh
repo ada di `clearWeapon`, dan dia cuma dipanggil dari `buildWeapon` setelah
`handOf` berhasil. Jadi bukan kode kita yang membuangnya -- kalau model itu
memang hilang setelah terpasang, yang membuangnya ada di luar WeaponService.

**Alat untuk memastikan, sudah terpasang:** rebuild yang dipicu "model hilang"
sekarang menulis warn dengan nama pemainnya. Selama pesan itu tidak pernah
muncul di Output, berarti cacat nomor 2 yang jadi penyebabnya dan tidak ada
yang menghapus model apa pun. Kalau muncul, pesannya yang menunjukkan kapan.

### 4.ae Animasi per kemampuan masuk game (2026-12-07)

Sebelumnya game cuma punya DUA gerakan serangan, "melee" dan "ranged",
dipilih dari jenis senjata. Sejak tiap bentuk punya empat kemampuan, itu
berarti lompat-hantam palu, putaran rod, dorongan perisai, dan pukulan biasa
semuanya memakai ayunan tangan yang sama.

Sekarang ada delapan gerakan di `Poses.luau`, dipilih dari `kind` milik
kemampuan: `arc_light`, `arc_heavy`, `leap`, `spin`, `push`, `throw`,
`support`, `shoot`. `bounce` memakai gerakan lempar yang sama -- yang
membedakan keduanya terjadi sesudah benda lepas dari tangan.

**Rantainya:** `CombatService` menulis atribut `AttackMove` lalu `AttackSeq`,
isinya `Poses.moveFor(ability.kind, slot)`. Urutan itu syarat, bukan selera:
`AttackSeq` pemicunya, dan pemicu yang ditulis lebih dulu membuat client
membaca `AttackMove` yang belum sampai -- gerakan serangan SEBELUMNYA, atau
cadangan pada serangan pertama. Versi pertama (e435370) salah urutan dan
gejalanya terbaca sebagai "animasinya tidak berubah sama sekali". `CharacterAnimator-
Controller` membacanya; `WeaponKind` tinggal jadi cadangan untuk karakter yang
sudah hidup sebelum server menulis atribut itu pertama kali. Server yang
memutuskan, bukan client yang menyimpulkan: salinan kedua aturan itu yang
suatu hari akan memutar ayunan ringan untuk lompat-hantam.

**Yang ditemukan tes, bukan mata:** ayunan ringan 0,36 detik lebih panjang
dari cooldown Debug Rod yang 0,30 -- tiap pukulan rod akan dipotong sebelum
sampai ke hentakannya. Sekarang 0,28, dan ada tes yang membandingkan durasi
tiap gerakan dengan cooldown kemampuan yang memakainya.

`tests/Poses.spec.luau` baru, 10 kasus: kelengkapan, batas angka, pose parsial
(gerakan tangan tidak boleh mengunci kaki, kalau tidak langkah kaki berhenti
tiap kali pemain menyerang), dan Root yang wajib kembali ke nol.

**Yang BUKAN janji:**

- **Belum dilihat di Roblox satu kali pun.** Yang hijau stylua, selene, dua
  pass type check, dan 368 unit test. Tidak satu pun dari itu menggambar.
- **Ini bukan port dari harness.** Harness punya rig sendiri (rootPos, squat,
  hip, chest, aim, wrist) dengan sistem keyframe sendiri; game menggerakkan
  Motor6D R15. Yang diambil dari sana bentuk dan ketukannya, bukan angkanya.
- **Peredam di controller melembutkan ketukan.** Hentakan yang tajam di angka
  akan terlihat lebih landai di layar.
- **Lompat-hantam dan dorong menulis kaki,** jadi keduanya menimpa langkah
  kaki selama gerakan berjalan. Disengaja: tenaganya memang dari kaki.

### 4.af Tombol INFO IT di loadout lobby (2026-12-08)

`WeaponLore.luau` baru di Shared, berisi empat entri -- satu per bentuk --
dengan tiga bagian: apa benda ini di dunia nyata, kenapa dia dihitung sebagai
solusi, dan satu fakta. Patch Wrench menyebut patch management dan WannaCry;
Hotfix Hammer menyebut harga dari pengujian yang pendek; Debug Rod menyebut
breakpoint dan catatan ngengat 1947; Firewall Shield menyebut aturan
"tolak semuanya" lebih dulu.

Tombolnya lencana bundar oranye bertanda seru di pojok kanan atas panel
detail loadout, membuka modal 560x520.
**Di lobby, bukan arena**, dan itu yang diminta: di arena kunci bahu memaku
kursor di tengah layar, jadi tombol yang diklik tidak bisa dipakai pemain PC
sama sekali (lihat 4.ab), dan membaca tiga paragraf sambil musuh berjalan ke
Core bukan hal yang pantas diminta. Versi pertama memakai tombol keyboard I di
arena; itu dibuang seluruhnya, `WeaponInfoController.luau` ikut terhapus.

Di pojok, bukan sederet dengan tombol Pakai dan Beli: keduanya aksi yang
mengubah sesuatu, yang ini cuma membuka bacaan. Lagi pula tidak ada ruang --
antara keterangan singkat (berakhir di 250) dan baris statistik pertama (262)
cuma tersisa 12 piksel.

`tests/WeaponLore.spec.luau`, 4 kasus: keempat bentuk punya teks, panjang
paragraf dijaga (panelnya berukuran tetap, teks yang tumbuh cuma terpotong
tanpa error), dan senjata tak dikenal tidak mengarang isi.

**Dua hal yang ketahuan dari tangkapan layar pertama, dan sudah diperbaiki:**

- Tinggi modal 460 tidak memperhitungkan padding 28 di dua sisi. Ruang isinya
  cuma 404, sementara paragraf terakhir berakhir tepat di 404 dan tombol Tutup
  yang berlabuh ke dasar menempati 360..404. Fakta terakhir terpotong separuh
  di belakang tombol. Tingginya sekarang dijumlahkan dari tata letaknya, bukan
  dikira-kira.
- Tombol gaya `ghost` memakai warna kartu dengan teks redup, jadi dia menyatu
  dengan latar. Ketiga gaya MenuKit salah untuk tombol ini: `primary` biru
  seperti semua benda lain di menu, `outline` lebih samar lagi. Jadi lencana
  ini dibangun tangan.

**Yang BUKAN janji:** belum dilihat di Roblox. Tata letaknya dihitung dari
angka, bukan dilihat. Dan loadout lobby cuma menawarkan Patch Wrench, jadi
tiga teks lainnya belum punya jalan untuk dibaca pemain sama sekali -- mereka
menunggu tempat, entah di layar hasil match atau di panel bentuk saat wave 5.

### 4.ag Layar Evolusi: tiga bentuk wave 5 di lobby (2026-12-08)

Tiga bentuk wave 5 tidak pernah muncul di lobby sama sekali -- pemain tidak
punya cara tahu mereka ada, apalagi cara memilih yang mana. Sekarang ada
lencana **EVOLUSI** di pojok kiri atas panel detail loadout, membuka modal
berisi tiga kartu.

**Yang belum pernah dipegang digambar sebagai bayangan hitam**, bukan
disembunyikan: tempat kosong tidak mengundang siapa pun, siluet mengundang.
Yang dihitamkan model senjatanya yang sungguhan -- `WeaponViewport.setSilhouette`
membangun ulang model dari `WeaponVisuals` lalu menghitamkan tiap Part dan
meredupkan cahaya viewport (tanpa itu, bahan Neon tetap menyala dan
bayangannya bocor). Namanya ikut disembunyikan jadi "? ? ?".

**Petunjuknya kutipan, bukan instruksi.** Versi pertama menghitung kalimatnya
dari `FormRules`: "Pilih Damage 3 kali dari 5 pilihan yang kamu dapat sepanjang
match, sebelum wave 5" -- betul secara teknis, dan salah secara rasa. Yang
terbaca jadi daftar langkah, dan bentuk yang tadinya menunggu dibuka berubah
jadi tugas yang tinggal dikerjakan. Sekarang kartu yang terkunci menampilkan
`WeaponLore[...].quote`, kutipan yang menyebut *watak* stat pembukanya
(memukul lebih keras, lebih cepat dari bug-nya, masih berdiri waktu yang lain
kehabisan cara) tanpa satu angka pun. Tidak ada yang bisa basi karena tidak ada
yang disalin dari `FormRules`. Kartu yang sudah terbuka menampilkan istilah
IT-nya, bukan kutipannya -- yang sudah dipegang tidak perlu digoda lagi.
Subjudul modalnya ikut dilunakkan: dia menyebut bahwa pilihan pemain yang
memutuskan, tanpa menyebut berapa kali atau di wave berapa.

Satu tes menjaganya di `WeaponLore.spec`: kutipan tiap bentuk harus unik (dua
yang sama berarti dua kartu membocorkan bentuk yang sama) dan tidak boleh
memuat angka -- persisnya hal yang tadi ditinggalkan.

**Data baru:** `PlayerData.formsUsed: { [string]: boolean }`, default `{}` di
`Config.DEFAULT_DATA` -- itu sudah cukup untuk migrasi, karena
`DataSchema.reconcile` menuliskan field yang hilang ke data pemain lama.
`FormService.onFormLocked` ditembakkan saat bentuk terkunci di wave 5, dan
`init.server.luau` yang mencatatnya; service itu tidak perlu tahu ada data
tersimpan sama sekali.

Dua tes baru di `DataSchema.spec`: field terisi untuk pemain lama, dan tiap
pemain dapat tabel yang berbeda (salinan dangkal berarti bentuk yang dibuka
satu orang muncul di layar semua orang).

**Yang BUKAN janji:**

- **Belum dilihat di Roblox.** Termasuk bayangannya: apakah siluet hitam benar-
  benar terbaca di atas kartu navy belum pernah diuji mata.
- **Jalur mencatatnya belum pernah berjalan.** Bentuk baru terkunci di wave 5,
  dan tidak ada yang pernah bermain sampai sana sejak perombakan.
- **Tidak ada jalan menghapus catatan.** Sekali terbuka, selamanya terbuka.

### 4.ah Empat turet menempel di Core (2026-12-14)

Game-nya terlalu susah, dan penyebabnya struktural: musuh datang dari tiga
lane menuju satu Core, sementara pemain memegang satu senjata lebur jarak
dekat. Begitu dua lane terisi bersamaan, tidak ada pilihan yang benar -- apa
pun yang dikerjakan pemain, lane yang satunya sampai di Core.

Sekarang **empat turet menempel di Core**, satu di tiap sudut, gratis dan ada
sejak server naik. `CoreTurretService` membangunnya sebagai anak
`arena.coreServer`, jadi apa pun yang suatu hari membongkar Core ikut membawa
turetnya. Posisinya DIUKUR dari Core (`Size.X / 2 + 2.5`), bukan ditulis
sebagai angka tetap: dengan Core 7x9x7 dan pilar penyangga di offset 6, hasil
hitungnya mendarat tepat di atas pilar -- di luar cangkang kaca, tidak
menutupi neonnya, dan ikut melebar sendiri kalau Core dibuat lebih besar.

**Damage dan kecepatan tembak naik tiap wave.** HP musuh naik 15% per wave
dan jumlahnya naik 2 per wave; turet dengan angka tetap akan menentukan di
wave 1 dan jadi hiasan di wave 10, persis kebalikan dari kapan pemain
membutuhkannya. Rumusnya di `Modules/CoreTurrets.luau` -- modul murni tanpa
satu pun Vector3, jadi Lune bisa me-require-nya dan rumusnya dites di CI:
damage 16 (+5/wave), jeda 1,2 detik (-0,06/wave, lantai 0,55).

**Yang menjaganya tetap pembantu, bukan pengganti pemain:** jangkauannya 55
stud, lebih pendek dari 70 milik turet toko, jadi dia garis pertahanan
terakhir dan bukan pembersih lane. Satu tes menghitung waktu bunuh terhadap
HP musuh yang sungguhan di tiap wave dan menolak kalau turun di bawah 0,3
detik.

Angkanya sengaja dipisah dari `Balance.TURRET_*` milik turet Toko Match.
Keduanya kebetulan berbentuk sama, tapi yang satu barang dagangan 250 koin
dan yang satu bagian dari Core; menyatukannya berarti tiap penyetelan harga
ikut menggeser pertahanan dasar.

Tiap tembakan menggambar garis neon 0,07 detik dari ujung laras ke sasaran.
Tanpa itu turet cuma berputar diam, dan pemain yang sedang sibuk di lane lain
tidak punya cara tahu Core-nya sedang dibantu.

**Yang BUKAN janji:**

- **Belum dilihat di Roblox.** Termasuk penempatannya: apakah turet benar-benar
  mendarat di atas pilar dan bukan menembus cangkang kaca baru terjawab di
  layar.
- **Belum pernah diukur terhadap match sungguhan.** Apakah empat pucuk ini
  cukup untuk membuat wave 7+ bisa dilewati belum diuji oleh siapa pun.
- **Mekanik tambahannya belum ada.** Daffa menyebut masih ada rencana mekanik
  lain untuk turet ini; yang masuk sekarang baru bentuk dasarnya.

### 4.ai Game ini tidak lagi bisu (2026-12-14)

Sampai hari ini tidak ada satu pun `Instance.new("Sound")` di seluruh `src/`:
tembakan, ledakan, dan musuh semuanya bisu, sementara layar Settings sudah
punya dua slider volume yang tidak mengubah apa pun. Sekarang ada sebelas
isyarat suara yang berbunyi.

**Isyaratnya satu daftar, bukan `Sound` yang dibuat di tempat
masing-masing.** `Modules/Audio.luau` memegang seluruhnya: id, volume, rentang
nada, cooldown, dan apakah suaranya berposisi di dunia atau langsung di
telinga. Alasannya sifat suara yang tidak dimiliki efek visual, yaitu
menumpuk: empat puluh musuh yang kena di frame yang sama menghasilkan empat
puluh bunyi serentak, dan hasilnya bukan keras melainkan pecah. Tiap isyarat
punya `cooldown` sendiri, dihormati di satu tempat.

**Isinya memakai jalur `rbxasset://sounds/`, bukan aset cloud.** Berkas itu
ikut terpasang bersama klien Roblox, jadi selalu ada, tidak bisa kena aturan
privasi audio, dan tidak perlu mengunggah apa pun. Itu yang membuat game ini
berbunyi hari ini juga alih-alih menunggu seseorang memilih aset.

**Dua slot musik sengaja dibiarkan kosong.** Klien Roblox tidak membawa berkas
musik bawaan, cuma efek pendek, jadi tidak ada jalur yang bisa diisikan tanpa
mengarang. Yang sudah siap seluruh jalurnya: `AudioPlayer.setMusic` memutar
slot itu sebagai loop di SoundGroup "Music", volumenya mengikuti slider pemain,
dan pergantian trek sudah pakai fade. Mengisi dua baris di `Audio.MUSIC`
dengan `rbxassetid://<angka>` sudah cukup.

**Pemicunya sengaja disebar ke tempat yang sudah tahu kejadiannya**, bukan
dikumpulkan di satu controller yang harus mendeteksi ulang semuanya:

* `FxController` membunyikan musuh kena, musuh mati, dan Core kena. Di situ
  kejadiannya sudah diketahui lengkap dengan posisinya, dan sudah lolos dua
  penjaga yang sama-sama berlaku untuk suara: terlalu jauh untuk dilihat
  berarti terlalu jauh untuk didengar, dan jatah efek per detik menahan
  kerumunan jadi satu dua bunyi.
* `InputController` membunyikan ayunan, pada tombol yang ditekan pemain
  sendiri. Tidak menunggu balasan server: suara yang datang 80 milidetik
  setelah tangannya bergerak terasa seperti game yang berat.
* `MenuKit.button` dan `MenuKit.chip` membunyikan klik, satu kali di
  konstruktornya. Delapan belas layar yang masing-masing mengingat
  membunyikan klik berarti delapan belas kesempatan untuk lupa.
* `AudioController` yang baru memegang sisanya: wave dimulai, boss muncul,
  match selesai, dan musik.

**Yang BUKAN janji:**

- **Belum pernah didengar.** Jalur `rbxasset://` dipilih karena pasti ada, tapi
  tidak ada yang pernah memutarnya untuk memastikan karakternya cocok. Kalau
  ada yang terdengar salah, yang diganti satu baris di `Audio.SFX`.
- **Musik masih kosong.** Lihat dua paragraf di atas.
- **Tidak ada suara untuk pemain kena, langkah kaki, dan antarmuka arena.**
  Yang dipasang baru sebelas isyarat yang paling sering terjadi.

### 4.aj Tiga keluarga senjata: Pistol dan Granat (2026-12-20)

Sampai kemarin game ini punya satu keluarga senjata. Patch Wrench berevolusi
jadi palu, tongkat, atau perisai di wave 5, dan kartu Loadout di lobby cuma
berisi satu kartu karena dua senjata lamanya tidak punya kemampuan untuk sistem
itu. Sekarang ada tiga keluarga, masing-masing dengan pangkal dan tiga
evolusinya sendiri: delapan set kemampuan baru, 32 kemampuan.

**Jumlah evolusi per keluarga bukan angka yang dipilih.** Ada tiga stat, lima
pilihan, batas tiga per stat, dan hanya dua stat yang hidup, jadi tepat satu
stat selalu menyentuh tiga. Tiga bentuk per keluarga adalah AKIBAT aritmetika
itu, bukan keputusan desain. Karena itu `FormRules.luau` tidak disentuh sama
sekali dan tes 243 urutannya tetap berlaku apa adanya; yang ditambahkan cuma
`FormRules.winningStat`, yang memisahkan "stat mana yang menang" dari "stat itu
jadi senjata apa". Pertanyaan kedua pindah ke modul baru `Families.luau`,
karena jawabannya sekarang bergantung pada keluarga yang dipilih pemain.

**Pangkal ketiga keluarga memakai id senjata lama, dan itu yang membuat
seluruh perubahan ini nol migrasi.** `weapon_starter`, `weapon_ranged` (Packet
Rifle), dan `weapon_boss_a` (Fork Bomb) sudah ada di `Weapons.luau`, sudah
dimiliki tiap pemain lewat `Config.DEFAULT_DATA`, dan sudah punya model. Jadi
tidak ada entri DataStore baru, tidak ada senjata yang harus dibeli lebih
dulu, dan tidak ada `DATASTORE_NAME` yang perlu naik. Nama yang dibaca pemain
datang dari `Abilities.nameOf`, jadi id yang terdengar warisan tidak pernah
sampai ke layar.

Efek sampingnya yang paling berharga: **pilihan Loadout jadi berarti lagi.**
Sebelum ini `FormService.weaponIdFor` mengembalikan `weapon_starter` untuk
semua orang apa pun yang dipilih di lobby, jadi empat pemain dengan empat
pilihan berbeda memukul dengan kemampuan yang sama persis. Pilihan itu
sekarang memutuskan tiga bentuk mana yang menunggu di wave 5.

**Tiga jenis kemampuan baru**, dan ketiganya menumpang mesin yang sudah ada
daripada membangun yang kedua:

- `shot` tembakan seketika di sepanjang garis bidik. Tidak disimulasikan
  sebagai proyektil: peluru yang terbang 45 stud sampai dalam sepersekian
  detik, jadi menyimulasikannya cuma menambah penundaan yang terasa seperti
  lag tanpa menambah satu pun keputusan permainan.
- `lob` lemparan melengkung yang meledak di titik jatuh, dengan sumbu dan
  ledakan susulan opsional.
- `deploy` menaruh zona di titik bidik. Zonanya dititipkan ke
  `EnemyService.addZone` yang sudah menjalankan perlambatan dan damage per
  detik untuk penghalang Toko Match. Sistem zona kedua akan berarti dua aturan
  yang sedikit berbeda soal zona mana yang menang saat bertumpuk.

**Dua patokan DPS, bukan satu.** Patokan lama, 50 damage per detik terhadap
SATU musuh, ditulis untuk senjata yang mengenai satu musuh. Menurutinya apa
adanya pada granat berarti 50 DPS terhadap SETIAP musuh di radius, dan tiga
musuh berdempet di satu lane adalah keadaan normal di game ini, bukan keadaan
langka. Hasilnya 150 DPS sepanjang match tanpa satu pun angka di tabel yang
terlihat besar. Jadi keluarga granat disetel ke 50 DPS terhadap TIGA musuh,
sekitar 17 terhadap satu. `tests/Families.spec.luau` menjaga kedua patokan.

Harga keluarga Pistol ditagih lewat `falloffFrom`/`falloffMult`: damage
mengecil mulai jarak tertentu sampai lantainya di ujung jangkauan. Tanpa itu,
di peta tiga lane yang semuanya menuju satu Core, menembak dari seberang arena
tanpa kehilangan apa pun membuat keluarga jarak dekat tidak punya satu pun
alasan untuk dipilih.

Tiga bentuk bertahan sengaja memakai tiga kata kerja yang berbeda, dan ada tes
yang menolak kalau ketiganya jatuh ke mekanik yang sama: perisai MENDORONG
musuh menjauh, honeypot MENGALIHKAN musuh ke umpan, sandbox MENGURUNG musuh di
tempat.

**Yang belum selesai, dan ini terlihat di layar:** keenam bentuk evolusi baru
belum punya model 3D. Sampai ada, keduanya memakai cadangan bentuk pangkal
KELUARGANYA SENDIRI, bukan Patch Wrench, supaya yang terbaca pemain adalah
"model barunya belum jadi" dan bukan "senjataku hilang". Briefnya ada di
`docs/DESAIN_MODEL_PISTOL_GRANAT.md` dan dikerjakan terpisah.

Belum diuji di Studio sama sekali: ketiga jenis kemampuan baru lulus type
check dan unit test, tapi belum ada satu pun tembakan, lemparan, atau zona
yang pernah benar-benar dilihat bekerja di dalam match.

### 4.ak Warna aksen senjata jadi penanda peran (2026-12-20)

Dengan tiga keluarga, arena bisa berisi dua belas siluet sekaligus, dan bentuk
saja tidak cukup untuk membedakannya. `WeaponVisuals.luau` sekarang memakai tata
bahasa dua tingkat: BENTUK membawa keluarganya, WARNA AKSEN NEON membawa
perannya. Oranye `WARM` damage, biru `ACCENT` speed, hijau `GUARD` bertahan, dan
bentuk dasar tidak menyala sama sekali.

Sesi yang mengerjakan model menemukan bahwa aturan ini patah sebelum dipakai:
ketiga bentuk dasar yang sudah ada semuanya punya neon, Hotfix Hammer menyala
biru padahal dia bentuk damage, dan Firewall Shield menyala biru padahal dia
bentuk bertahan. Jadi oranye akan berarti dua hal sekaligus dan biru tiga.

**Yang dipilih: aturannya menang.** Alasannya, pilihan satunya adalah yang
terburuk dari dua dunia. Tingkat kedua yang cuma berlaku untuk enam bentuk baru
berarti warnanya tetap diperkenalkan dan tetap harus dijelaskan, tapi tidak
pernah bisa dipercaya pemain. Warna yang kadang berarti peran dan kadang tidak
bukan tata bahasa, itu dekorasi yang menyamar jadi informasi, dan informasi yang
kadang bohong lebih buruk daripada tidak ada informasi sama sekali.

Lima senjata lama dicat ulang, tujuh baris: neon Patch Wrench, Packet Rifle, dan
Fork Bomb dicabut; Hotfix Hammer jadi `WARM`; Firewall Shield jadi `GUARD`. Debug
Rod sudah benar sejak awal.

Dua hal yang membuat ini lebih dari sekadar konsisten. Pertama, mencabut neon
bentuk dasar punya arti sendiri: evolusi di wave 5 secara harfiah menyalakan
lampunya. Kedua, yang hilang cuma makna yang sudah mati lebih dulu, karena
oranye Fork Bomb dulu menandakan senjata hasil crafting material boss dan dia
sudah lama jadi senjata gratis yang dimiliki semua orang.

`GUARD` juga bukan warna baru untuk pemain, cuma baru untuk file itu: angkanya
persis `ZONE_COLOR` di CombatService, warna zona yang tertinggal di tanah, dan
`WARM` persis `BLAST_COLOR`-nya. Hijau di game ini sudah berarti "wilayah yang
dipegang" dan oranye sudah berarti "ledakan".

Belum dilihat di Studio: yang berubah cuma nilai warna dan material, tapi tiga
potongan yang tadinya Neon dengan transparansi sekarang Metal tanpa transparansi,
dan bagaimana ketiganya terbaca di tangan belum pernah diperiksa.

### 4.al Gerakan dan bentuk untuk dua belas senjata (2026-12-25)

Kerjanya di sesi terpisah, dan hasilnya ada di tiga berkas. `WeaponVisuals.luau`
sekarang memuat dua belas bentuk, jadi keenam bentuk evolusi Pistol dan Granat
tidak lagi memakai model cadangan. `Poses.luau` memuat gerakannya, dan
`FxController.luau` efek yang menyertainya.

Yang paling berubah cara berpikirnya: `moveFor` sekarang menerima `weaponId` dan
`held`, bukan cuma `kind` dan `slot`. Alasannya, `kind` di game ini menyatakan
BENTUK SASARAN dan bukan gerakan. "arc" berarti kerucut di depan pemain, dan
kerucut itu dihasilkan ayunan kalau yang dipegang wrench tapi sapuan tembakan
kalau yang dipegang senapan. Tanpa `weaponId`, senapan akan diayunkan seperti
palu. `held` memisahkan kemampuan yang berdetak beberapa detik, yang gerakannya
harus berulang dan bukan sekali jalan.

### 4.am Dua cacat waktu dan siaran di jalur efeknya (2026-12-25)

Dua hal yang baru terlihat setelah desainnya tersambung ke CombatService.

PERTAMA, efek tembakan besar meletus sebelum damage-nya mendarat. Bola isiannya
memakai satu angka tetap 0.3 detik, dan itu kebetulan benar untuk Traceroute
(windup 0.3) tapi salah untuk Zero-Day Magnum Payload (windup 0.5). Gejalanya
tidak terbaca sebagai waktu yang meleset, melainkan sebagai tembakan yang
"kadang tidak kena": pemain melihat kilatannya, musuhnya belum berkurang, dan
yang dia simpulkan senjatanya yang meleset. Server sekarang mengirim
`AttackWindup` apa adanya, seperti `AttackHold` dan `AttackMove` sebelumnya, dan
client memakainya sebagai lama isian. Angka 0.3 tinggal jadi cadangan untuk
karakter yang atributnya belum ter-replikasi, dan sengaja dipilih yang terkecil:
kalau harus meleset, lebih baik kilatannya telat daripada mendahului, karena mata
memaafkan akibat yang telat tapi tidak memaafkan akibat yang datang sebelum
sebabnya.

KEDUA, tembakan digambar dua kali. `runShot` menyiarkan `ProjectileFired` ke
semua client, dan sejak gerakannya punya efeknya sendiri siaran itu jadi salinan
kedua: client menggambar kilatan dan tracer dari nama gerakannya, lalu
menggambar sekali lagi bola biru yang terbang dari siaran itu, dengan warna tetap
yang tidak ikut aksen senjatanya. Siarannya dihapus. Yang dihemat bukan cuma satu
benda per tembakan: serangan ringan Bruteforce Repeater ber-cooldown 0.11 detik,
jadi satu pemain yang menahan tombolnya menyiarkan sembilan paket per detik ke
SEMUA client, dan empat pemain bersamaan membuat tiga puluh enam. Lemparan tetap
menyiarkan proyektilnya, karena granat yang terbang pelan memang harus bisa
dikejar mata.

Menghapus siaran itu meninggalkan satu lubang yang tidak ketahuan sampai sesi
desain membaca diff-nya. Dictionary Attack adalah SATU-SATUNYA tembakan yang
ditahan, dan loop gerakan tahan di FxController cuma menggambar kilatan moncong,
karena pelurunya selama ini memang datang dari siaran per detak itu. Jadi
kemampuan itu sempat tidak punya garis tembakan sama sekali. Sekarang loop-nya
menggambar tracer juga, seukuran serangan ringan senapan yang sama.

Pelajarannya: efek yang digambar per nama gerakan diperiksa satu per satu waktu
siarannya dihapus, tapi gerakan tahan tidak punya cabang per nama, dia punya satu
cabang `else` untuk semuanya. Yang luput dari pemeriksaan bukan kasus yang sulit,
melainkan kasus yang bentuknya berbeda dari yang lain.

Sekalian, `spawnTracer` sekarang menerima warna. Sebelumnya warnanya tetap putih
kebiruan, jadi klaim bahwa tracer mengikuti aksen senjatanya cuma berlaku untuk
sapuan kipas. Alasan dia layak ikut: garis tembakan adalah bagian tembakan yang
paling lama terlihat di layar, jadi kalau ada satu benda yang harus membawa warna
peran, dia yang paling berhak. Putih kebiruan tinggal jadi cadangan untuk ketiga
bentuk dasar, yang memang tidak punya aksen.

Belum terbukti: semuanya lulus tes dan type check, tapi semuanya soal apa yang
TERLIHAT, dan tidak satu pun bisa dinilai tanpa menjalankannya di Studio.

### 4.an Penyesuaian keseimbangan dari hitungan DPS (2026-12-25)

Tiga `damageMult` diubah sesudah damage per detik tiap senjata dihitung di atas
kertas (semua serangan kena, tanpa upgrade dan buff):

- `rifle_ping` 0.55 → 0.45. Rifle menyamai Wrench ke satu musuh dengan jangkauan
  hampir tiga kali lipat; serangan ringannya sekarang sekitar 42 DPS, Wrench 50.
- `repeater_dictionary` 0.25 → 0.4. 2,5 detik terpaku dulu memberi 131 damage,
  hampir sama dengan 125 dari menembak biasa; sekarang 210.
- `sandbox_containment` 0.55 → 0.75. Sandbox jauh di bawah bentuk lain.

Belum diuji dimainkan. Hitungannya tidak memasukkan peluang meleset (lemparan
punya jeda terbang) maupun waktu terpaku.

### 4.an Cash dan Toko Match dicabut seluruhnya (2026-12-25)

Arena punya dua mata uang: **cash** yang didapat dari membunuh musuh dan
menyelesaikan wave, dan **koin** permanen di lobby. Cash cuma bisa dibelanjakan
di Toko Match.

Yang baru ketahuan waktu mencabutnya: **cash sudah tidak bisa dibelanjakan sama
sekali, dan sudah lama.** Jejaknya tiga lapis. Kelima item Toko Match
dimatikan lewat `Config.MATCH_SHOP_ITEMS_ENABLED = false`. Sistem upgrade senjata
dalam match, yang dulu dibayar cash, sudah diganti `FormRules` yang tidak memakai
mata uang apa pun. Dan `Balance.matchUpgradePrice`, kurva harga yang
menggantikannya, tidak dipanggil satu berkas pun di seluruh `src/`.

Jadi yang berjalan selama ini: musuh menjatuhkan cash, wave membayar cash, HUD
menampilkan saldonya, server menyiarkannya per pemain tiap kali berubah, dan
tidak ada satu pun barang untuk dibeli. Angka yang naik tanpa pernah bisa
dipakai lebih buruk daripada tidak ada angka sama sekali, karena pemain
mengumpulkannya dengan asumsi dia berguna.

Yang dihapus: `ShopService.luau` (820 baris), `ShopItems.luau`, `ShopRules.luau`,
`ShopRules.spec.luau`, tiga remote (`MatchCoins`, `BuyShopItem`, `ShopState`),
label cash di HUD, `matchCoins` di tiap definisi musuh dan boss,
`Balance.waveCash` beserta `WAVE_REWARD_*`, `SHOP_PRICE_GROWTH`,
`MATCH_UPGRADE_*`, `matchUpgradePrice`, dan `Config.MATCH_SHOP_ITEMS_ENABLED`.

Ikut dicabut: pengali tim `CombatService.setModifiers`. Dia cuma punya satu
pemasok, yaitu Toko Match, dan `BuffService.multipliers()` sudah mengisi peran
yang sama dari sumber yang masih hidup.

YANG TIDAK DISENTUH, dan ini syaratnya: koin permanen, `RewardService`,
`ProgressionService`, `ProgressionRules`, serta membeli dan craft senjata di
lobby. Tidak satu pun bersinggungan dengan cash, jadi upgrade senjata persis
seperti sebelumnya.

Satu angka rancangan sengaja dicatat di sini karena kodenya hilang: kurva harga
upgrade dalam match adalah base 150 dengan pertumbuhan 1,35 per level, yaitu
150, 202, 273, 369, 498, 672, 908, 1.225, 1.654, totalnya 5.951 untuk naik dari
level 1 ke 10. Kalau level senjata dibangun lagi, kurvanya ada di sini.

### 4.ao Mekanik sandera boss Locker jadi kosong (2026-12-25)

Locker (boss wave 10, analogi ransomware) menyandera upgrade tim yang dibeli di
Toko Match: selama dia hidup, damage dan attack speed tim kembali ke nilai dasar.
Tanpa toko, tidak ada lagi yang bisa disandera, jadi yang tersisa dari Locker
cuma panggilan minion terus-menerus. Dia tetap boss yang keras, tapi tanpa
analogi.

Test `BossRules` yang memaksa `mechanic.locksShop` ikut dicabut, dan SENGAJA
tidak diganti patokan lain yang kebetulan lulus: mekanik itu memang sedang
kosong, dan test yang berpura-pura dia masih utuh lebih buruk daripada tidak ada
test sama sekali.

Usul sasaran berikutnya, ditulis di header `Locker.luau` supaya tidak hilang:
sandera bentuk senjatanya. Satu-satunya milik pemain di dalam match sekarang
adalah bentuk dari lima pilihan stat, dan mengembalikannya ke bentuk dasar
selama boss hidup justru analogi yang lebih tepat daripada yang lama, karena
yang disandera bukan barang yang dibeli melainkan bentuk yang dia bangun
sepanjang match.

### 4.ao Peluru dan lemparan tidak lagi berhenti di udara (2026-12-26)

Dilaporkan pemain: peluru terasa berhenti atau meledak sebelum kena apa pun.
Benar: tembakan adalah kerucut berjarak tetap dengan garis sepanjang angka
tetap, dan lemparan granat meledak di jarak dari lamanya tombol ditahan.

- **Pistol.** Server mencari musuh di jalur selebar `Balance.SHOT_RADIUS` (3,5)
  sampai dinding arena. Garis peluru disiarkan server lewat `ProjectileFired`
  (`tracer = true`) dan berakhir di musuh terakhir yang ditembus atau di
  dinding. `range` sekarang hanya ujung peluruhan damage; `arcCos` dicabut.
- **Granat** (semua `lob`). Meledak saat menyentuh musuh atau dinding.
  `chargeSeconds`, `minDistance`, `maxDistance` dicabut. Aturan "tidak bisa
  dijatuhkan di kaki sendiri" ikut hilang; ledakan tidak melukai pemain.
- Lemparan Wrench, Rod, Shield dan semua zona tidak berubah.
- "Tembok" berarti dinding luar arena saja. Core, turret, dan hiasan ditembus.

Siaran per peluru yang dicabut di 4.am kembali, karena sekarang hanya server
yang tahu di mana peluru berhenti. Belum diuji di Studio.

## 5. Yang menunggu tindakan di Studio

Dua hal ini tidak bisa dikerjakan dari command line dan menghalangi sebagian
test:

- ~~**`assets/Lobby.rbxmx` belum ada.**~~ **Tidak berlaku lagi sejak
  2026-10-26**: `ArenaBuilder` membangun lobby beserta `ReadyPad` dan
  `SpawnLocation`-nya saat server start, jadi tidak ada file yang perlu
  dibuat di Studio. `scripts/build_lobby.luau` dan `scripts/build_arena.luau`
  ikut jadi tidak terpakai -- keduanya masih di repo dan masih jalan, tapi yang
  mereka hasilkan bentuk lama. Jangan dijalankan untuk "memperbaiki" arena.
- **Place harus di-publish sekali** sebelum test DataStore atau persistensi apa
  pun (M5.7). DataStore tidak jalan di place yang belum pernah di-publish.
  Prosedurnya di bagian 5.1. Sejak M6 ini menghalangi satu hal lagi: papan
  wave tertinggi memakai OrderedDataStore, jadi seluruh kelompok LB ikut
  menunggu di sini. Sampai itu terjadi, papannya muncul di lobby dalam
  keadaan kosong dan server mencetak satu warn per tingkat kesulitan.

### 5.1 Publish, dan main di client Roblox alih-alih di Studio

Studio terasa berat saat F5 bukan karena game-nya berat. Di playtest Studio,
**server dan client jalan di satu proses di laptopmu**: loop `Heartbeat` yang
menggerakkan sampai 40 musuh lewat `CFrame` dan rendering 40 bar HP BillboardGui
jatuh ke CPU yang sama. Di client Roblox, server-nya jalan di mesin Roblox dan
yang tinggal di laptopmu cuma rendering. Jadi publish bukan jalan memutar untuk
menghindari lag; dia memang menghilangkan separuh bebannya.

**Publish pertama harus dari Studio**, dan itu tidak bisa dihindari: Open Cloud
API butuh universe dan place yang sudah ada, jadi tidak ada yang bisa dibuatnya
dari nol. **File -> Publish to Roblox As...**, buat experience baru. Experience
baru default-nya privat, dan itu sudah cukup untuk kamu mainkan sendiri — tidak
perlu dipublikkan. Sesudahnya centang **Game Settings -> Security -> Enable
Studio Access to API Services**, restart Studio, dan warn
`[PlayerDataService] ... data default di memori` harus hilang.

Di layar yang sama, setel **Game Settings -> Players -> Max Players = 4**.
Itu satu-satunya tempat batas pemain ditegakkan: `Config.MAX_PLAYERS` cuma
angka yang diasumsikan rancangan (jumlah musuh per wave dan hadiah koin
dihitung per pemain), dan tidak ada satu baris kode pun yang menolak pemain
kelima. Kalau langkah ini terlewat, place-nya menerima default Roblox dan
wave 1 dengan 12 pemain akan punya musuh tiga kali lipat dari yang pernah
diuji.

**Update berikutnya tidak perlu Studio lagi.** `.github/workflows/publish.yml`
sudah lengkap; yang belum ada tiga nilai, dan ketiganya baru bisa diisi setelah
place-nya ada:

| Di GitHub | Nama | Dari mana |
|---|---|---|
| Secret (environment `roblox`) | `ROBLOX_API_KEY` | Creator Dashboard -> Open Cloud API Keys, izin **Place Management** untuk universe ini |
| Variable | `ROBLOX_UNIVERSE_ID` | Creator Dashboard, halaman experience-nya |
| Variable | `ROBLOX_PLACE_ID` | URL place-nya |

Workflow-nya manual (`workflow_dispatch`) dan punya pilihan `Saved` atau
`Published`: `Saved` mengunggah tanpa mengubah yang sedang dimainkan orang,
`Published` yang membuatnya live. Pakai `Saved` dulu, cek, baru `Published`.

**Apa yang berubah untuk testing.** Di client tidak ada jendela Output. Yang
menggantikannya **F9 -> Developer Console -> tab Server**, dan print server cuma
terlihat di situ kalau kamu pemilik place-nya. Semua baris test yang bilang
"lihat Output server" dibaca dari sana.

**Yang tetap harus di Studio**, dan ini yang menentukan kamu tidak bisa pindah
seluruhnya:

- **Network Simulation cuma ada di Studio.** Dua case berkode `LAG` —
  `COMBAT-05` dan `COMBAT-06` — permanen di Studio. `COMBAT-05` itu syarat
  selesainya M1, jadi Studio tidak bisa ditinggalkan sama sekali.
- **Delapan case berkode `EDIT`** (`BOOT-03`, `BOOT-06`, `WAVE-10`, `SHOP-11`,
  `SHOP-15`, `BOSS-14`, `PROG-12`, `HUD-08`) mengubah kode atau data sementara
  dan mengandalkan sync Rojo, jadi butuh Studio yang ter-Connect.
- **Command bar** (seluruh bagian 16, SEC) cuma ada di Studio.

Dari 24 case M1 yang masih manual, **21 bisa dipindah ke client**; yang tinggal
di Studio `COMBAT-05`, `BOOT-03`, dan `BOOT-06`.

**Yang justru terbuka setelah publish:** 22 case yang sekarang terkunci. Lima
belas berkode `PUB` (`PROG-14`, `PROG-15`, `PROG-25`, `DATA-02`, `DATA-03`,
`DATA-04`, `DATA-05`, `DATA-07`, `DATA-08`, `DATA-13`, dan seluruh `LB-01`
sampai `LB-05`) dan delapan berkode `LIVE` (`MATCH-16`, `SHOP-13`, `BOSS-13`,
`MP-06`, `MP-07`, `MP-08`, `MP-11`, `DATA-04`) — `DATA-04` masuk keduanya. Yang
`LIVE` itu test rejoin, dan Studio memang tidak bisa mensimulasikan satu pemain
keluar lalu **join lagi** ke sesi yang sama.

Angka itu naik dari 15 karena dua sebab yang berbeda. Lima barisnya papan
leaderboard yang baru mendarat. Dua sisanya, `PROG-25` dan `DATA-13`, sudah
berkode `PUB` sejak rancangan ulang arena dan tidak pernah ikut dihitung di
sini — jadi angka lama memang sudah kurang dua sebelum M6 menyentuhnya.

## 6. Milestone yang belum tutup

Checklist lengkapnya ada di `docs/DEVELOPMENT_PLAN.md` bagian 4. Ringkasnya:

- **M6 — Multiplayer & leaderboard.** **Kodenya sudah lengkap** (lihat bagian
  1); yang tersisa playtest 4 client dan publish.
- **Alur upgrade diperbanyak.** Permintaan Daffa, 2026-10-25, dan satu-satunya
  bagian dari pemindahan toko yang sengaja ditunda. Yang sudah jalan tiga alur
  per senjata, sembilan seluruhnya; yang diminta lebih banyak supaya tiap run
  terasa berbeda. Belum ada angka maupun jumlahnya.

- **M7 — Polish & pengujian.** Model final dari Blender, balancing, optimasi,
  alpha test, beta test.
- **M8 — Rilis.** Icon dan thumbnail, secret `publish.yml`, publish, tag
  `v1.0.0`.

Catatan M6: `GetLeaderboard` sekarang **sudah terdaftar** di `Remotes.luau`,
dan sengaja baru didaftarkan bersama `LeaderboardService` yang memasang
`OnServerInvoke`-nya. Urutan itu syarat, bukan kerapian: `RemoteFunction` yang
ada tapi tidak punya handler membuat client yang memanggilnya menggantung
selamanya -- tanpa error, tanpa timeout, dan tanpa petunjuk apa pun di layar.
Alasan yang sama membuat `LeaderboardService.start()` dipanggil di
`init.server.luau` **sebelum** gerbang arena: kalau dia di bawah, place tanpa
`assets/Arena.rbxmx` akan punya remote tanpa handler. Lihat `LB-00`.

## 7. Utang yang diketahui

### 7.1 `core_wave` kadang gagal di waypoint pertama

Dua assertion di `tests/studio/cases/core_wave.luau` --
`waypoint.lewatDekatWaypoint1` dan `waypoint.urutan1Sampai7` -- **pernah gagal
sekali lalu lulus di run berikutnya tanpa satu baris kode pun berubah**. Yang
tercatat saat gagal: jarak terdekat ke waypoint 1 **20.42 stud** (toleransi 5),
dengan sampel PERTAMA sudah sejauh itu. Saat lulus, sampel pertama 1.52 stud.

Jadi yang gagal bukan jalur musuhnya, melainkan kapan pengambilan sampel mulai:
harness berjalan di ~8 Hz, dan kalau sampel pertama jatuh setelah musuh melewati
waypoint 1, jarak terdekat yang pernah TERLIHAT tidak pernah sekecil jarak
terdekat yang sebenarnya. Enam waypoint lain tidak kena karena musuh masih lama
di perjalanan saat sampel-sampel berikutnya jatuh.

Ini belum diperbaiki. Bahayanya bukan test yang gagal, tapi test yang gagal
TANPA sebab -- dia mengajari pembacanya mengulang run sampai hijau, dan
kebiasaan itu akan menelan kegagalan yang sungguhan juga.

### 7.2 Utang dokumentasi yang diketahui

- **`tests/studio/COVERAGE.md` persentasenya historis, dan sekarang dua kali
  basi.** Penyebutnya 126,
  dihitung sebelum `STUDIO_CHECKLIST.md` dilebur ke `TEST_CASES.md`; sekarang
  dokumennya memuat 160 case. Pembilangnya juga sudah lewat: dia ditulis untuk
  tiga case harness dengan 82 assertion, sementara sekarang ada lima case
  dengan 258 dan tiga baris M1 yang naik jadi `OK`. Rasio maupun pembilangnya
  belum dihitung ulang; `docs/TEST_CASES.md` bagian 3.2 adalah sumber yang
  benar untuk cakupan harness.

## 8. Kebiasaan kerja yang berlaku di repo ini

- Commit memakai identitas Daffa saja, tanpa trailer co-author.
- Jelaskan mekanismenya dari awal dulu, baru masalahnya.
- Modul murni di `src/shared/Modules/` memakai require string relatif
  (`require("./Types")`) supaya bisa diuji Lune. **Alias `.luaurc` kustom tidak
  diresolusi engine Roblox saat runtime** — dia lolos type check di CI lalu
  gagal di Studio. Alasannya di `DEVELOPMENT_PLAN.md` bagian 1.5.
- **Jangan pernah memanggil API web Roblox di lingkup modul**
  (`DataStoreService`, `OrderedDataStore`, `MessagingService`, `HttpService`,
  `MarketplaceService`). Kegagalan di sana menjatuhkan seluruh script yang
  me-require-nya dengan pesan menyesatkan "Requested module experienced an
  error while loading".

## 4.ap Granat melambung seperti lempar batu

Permintaan Daffa: granat jangan terbang lurus seperti peluru. Semua kemampuan
`lob` (keluarga Granat, ditambah Backdoor dan Tarpit) sekarang:

- Melambung. Tinggi lambungan 25% dari jauhnya, paling tinggi 14 stud.
- Jauhnya mengikuti bidikan: menunduk 50 derajat jatuh 4 stud, mendongak
  10 derajat jatuh 70 stud. Dinding arena tetap memotongnya.
- Meledak saat mendarat, atau lebih dulu kalau menyentuh musuh selagi setinggi
  badannya. Saat di puncak lambungan dia lewat di atas kepala musuh.
- Kecepatan datarnya 60% dari `projectileSpeed`.

Semua angkanya di `Balance.LOB_*`. **Belum dicoba di Studio**, terutama apakah
sudut bidiknya terasa pas. Lemparan Wrench, Rod, dan Shield tidak berubah.

## 4.aq Pemain tidak bisa bergerak: kunci bahu membuang kecepatan tiap frame

Playtest 2026-12-26: karakter berdiri kaku di arena. Kamera tetap berputar
normal, tidak ada error di konsol, dan tidak ada satu baris pun yang menulis
`WalkSpeed = 0` selain cabang "terpaku" di `MovementService` yang selalu
berbatas waktu.

Sebabnya kunci bahu di `InputController.stepShoulderLock`. Dia menulis
`root.CFrame` tiap RenderStepped supaya badan menghadap arah kamera, dan
menulis CFrame ke sebuah assembly MENGHAPUS kecepatannya. Jadi tiap frame
kecepatan jalan yang baru diberikan Humanoid, dorongan lompat, dan
`AssemblyLinearVelocity` yang ditulis server untuk dash sama-sama dibuang
sebelum sempat memindahkan siapa pun.

Kenapa baru ketahuan sekarang: baris itu lahir bersama kunci bahu di
`64cfdd1`, jauh sebelum playtest pertama yang benar-benar mencoba berjalan.
Gejalanya juga tidak terbaca sebagai bug gerak, melainkan seperti game yang
nge-lag, karena kameranya tetap mulus.

Perbaikannya menyimpan `AssemblyLinearVelocity` sebelum penulisan dan
mengembalikannya sesudahnya. Kecepatan PUTAR sengaja dibiarkan terhapus: arah
badan di sini ditentukan kamera, bukan fisika.

## 4.ar Modal Evolusi menampilkan keluarga yang salah

Playtest 2026-12-26: menyorot Packet Rifle di Loadout lalu menekan lencana
EVOLUSI membuka modal yang berbicara tentang Fork Bomb, lengkap dengan tiga
bentuk Granat.

`refreshEvoCards` membaca `data.equippedWeapon`, senjata yang sedang DIPAKAI,
sementara lencana EVOLUSI tinggal di panel detail, yang menggambarkan senjata
yang sedang DILIHAT. Selama keduanya sama tidak ada yang terlihat salah, dan
keduanya memang sama sampai pemain menyorot senjata lain tanpa memakainya.

Sekarang dia membaca `viewing`, variabel yang sama dengan yang sudah dipakai
modal "Apa ini di dunia nyata?" di pojok seberangnya. Jadi dua lencana di
panel yang sama kini bercerita tentang senjata yang sama.

## 4.aq Garis bidik untuk keluarga Granat

Pemegang Fork Bomb dan evolusinya sekarang melihat lintasan lemparan sebagai
titik-titik dan lingkaran seluas ledakan di titik jatuhnya, hanya di layarnya
sendiri. Lingkarannya mengikuti radius serangan ringan, atau radius serangan
jarak jauh selama klik kanan ditahan.

Rumus lintasannya pindah ke `shared/Modules/Lob.luau`, dipakai server dan
`AimGuideController`. Garisnya tidak meramal musuh yang menghadang: bom tetap
bisa meledak lebih awal. **Belum dicoba di Studio.**

## 4.as Bar kemampuan menampilkan kemampuan Wrench untuk semua keluarga

Playtest 2026-12-26: pemain yang membawa Granat membaca empat kemampuan
Wrench di bar bawah layarnya.

Yang bohong cuma layarnya. Server sudah benar sejak awal:
`FormService.weaponIdFor` mengembalikan bentuk yang terkunci, atau PANGKAL
KELUARGA yang dibawa pemain dari lobby selama belum terkunci. Client-lah yang
menebak sendiri, dan `AbilityBarController.currentWeaponId` menebak dengan
`state.formId or "weapon_starter"` -- padahal `formId` baru terisi di wave 5.
Jadi selama empat wave pertama semua orang, keluarga apa pun, jatuh ke Patch
Wrench. Tombolnya tetap berfungsi dan damage-nya tetap benar, karena yang
menjalankan kemampuan adalah server; yang salah namanya saja.

Sekarang `weaponId` ikut dikirim di muatan `FormState` dan client membacanya
apa adanya. Satu field, bukan perhitungan baru di client: client yang
menyimpulkan sendiri persis itulah sebab bug ini.

## 4.at Pilihan peningkatan bisa dengan tombol 1, 2, 3

Panel pilihan muncul lima kali per match, dan selama terbuka kursor dilepas
dari tengah layar. Harganya bukan satu klik melainkan lima kali melepas
bidikan, mencari kursor, mengklik, lalu mengunci bidikan lagi, semuanya di
tengah wave dengan hitungan mundur berjalan.

Angka 1, 2, 3 sekarang memilih HP, Kecepatan, dan Damage, dalam urutan
`FormRules.STATS`. Mouse tidak dicabut, dan angkanya ditulis di depan nama
tiap tombol supaya pintasannya ditemukan sendiri.

Kedua jalan masuk lewat satu fungsi `choose`, yang memeriksa panel sedang
terbuka DAN stat itu ada di daftar `available` dari server. Penolakan yang
tidak pernah terlihat pemain bukan penjagaan, cuma lalu lintas.

## 4.au Panel peningkatan: tombol angka saja, dan rupa baru

Dua perubahan pada panel yang sama, dan yang kedua lahir dari yang pertama.

PERTAMA, PANEL TIDAK MENERIMA KLIK SAMA SEKALI.

Dulu `InputController.uiWantsMouse` melepas kursor ke tengah layar selama
panel terbuka supaya tombolnya bisa diklik. Harganya: bidikan terlepas, badan
berhenti mengikuti kamera, lalu semuanya dikunci lagi saat panel tertutup.
Lima kali per match, tiap kali di tengah wave yang tidak ikut berhenti.

Sekarang pilihan dilakukan dengan tombol 1, 2, 3, dan cuma dengan itu.
Kartunya Frame, bukan TextButton, jadi dia tidak menelan klik yang lewat di
atasnya, dan mouse bergerak persis seperti sebelum panel muncul: menembak
tetap menembak, tangan kiri yang memilih. Cabang `uiWantsMouse` dicabut
seluruhnya, bukan disetel ke false.

KEDUA, RUPANYA MENGIKUTI RANCANGAN DAFFA.

Panel gelap dengan garis neon di empat sudut, judul lebar, bar hitung mundur
yang berubah merah empat detik terakhir, dan tiga kartu berwarna: hijau toska
untuk HP, biru untuk kecepatan, merah untuk damage. Warnanya bukan hiasan,
dia yang membuat "yang kiri" bisa dikenali tanpa dibaca, dan dalam belasan
detik membaca adalah yang pertama ditinggalkan.

Nomornya diberi kotak sendiri di puncak tiap kartu, supaya terbaca sebagai
tombol yang harus ditekan dan bukan nomor urut kartu. Kartu yang pilihannya
masuk berkilat sebentar: umpan balik untuk tombol yang tidak bisa ditekan,
karena tanpa itu satu-satunya tanda bahwa tombol 1 benar-benar sampai adalah
titik kecil yang bertambah.

Ikonnya glif teks, bukan gambar. Roblox tidak menggambar SVG, dan menunggu
tiga aset diunggah akan menahan seluruh panel ini. Bisa ditukar dengan
ImageLabel kapan saja tanpa menyentuh yang lain.

## 4.av Ikon panel peningkatan jadi aset gambar

Rakitan Frame yang sempat dipakai dicabut. Hati dan petirnya cukup terbaca,
tapi pedang silangnya tidak pernah berhenti terlihat seperti huruf X: bentuk
bergaris tipis dengan pelindung tangan dan bonggol bukan sesuatu yang bisa
disusun dari kotak-kotak di dalam ruang 56 piksel. Harness pratinjaunya
(`tools/icon-preview`) ikut dihapus karena tidak ada lagi yang dipratinjau.

Gantinya tiga gambar neon buatan Daffa, diunggah ke Roblox lewat Open Cloud
pada 26 Desember 2026 dan ketiganya lolos moderasi:

| Stat      | Asset id        |
| --------- | --------------- |
| hp        | 102811649210528 |
| speed     | 125036445714286 |
| damage    | 134181548897235 |

Ketiganya Decal milik akun pemilik universe (user 139393520). Berkas aslinya
TIDAK disimpan di repo: 2048x2048 dan 5 sampai 10 MB per gambar, jadi yang
dicatat di sini id-nya saja. Kalau suatu hari gambarnya perlu diganti,
unggahannya lewat `POST https://apis.roblox.com/assets/v1/assets` dengan kunci
Open Cloud yang punya izin aset, lalu id barunya ditulis di `ICONS` di
`FormController`.

Gambarnya berlatar kotak, bukan tembus pandang, jadi `UICorner` memotongnya
jadi lingkaran dan yang tersisa keping bundar berwarna. Ikon yang statnya
tidak boleh dipilih diredupkan dengan `ImageTransparency`, bukan ditimpa
warna abu-abu: menimpanya akan menghapus garis neon yang justru jadi isinya.

## 4.aw HUD bawah disusun ulang jadi satu tumpukan

DUA BUG DALAM SATU TANGKAPAN LAYAR.

Pertama, bar kemampuan masih menyebut kemampuan Wrench untuk pemain yang
membawa Fork Bomb, walaupun `weaponId` sudah dikirim server sejak 4.as.
Sebabnya WAKTU, bukan data: keluarga senjata dibaca dari
`data.equippedWeapon`, dan data itu datang dari DataStore yang yield,
sementara muatan teleport baru menuliskannya beberapa saat SETELAH
`PlayerAdded`. Siaran `FormState` pertama untuk pemain yang baru mendarat
karena itu hampir selalu menyebut pangkal bawaan, dan tidak ada siaran
susulan yang memperbaikinya sampai pilihan stat pertama masuk.

Perbaikannya `FormService.refresh`, disambungkan ke
`PlayerDataService.onLoaded` dan `onUpdated` di `init.server.luau`. Bukan di
dalam FormService sendiri: service itu tidak mengenal DataStore, dan keluarga
senjata pun masuk ke sana lewat `setFamilySource`.

Kedua, panel stamina dan baris petunjuk tombol tercetak menembus kartu
kemampuan. Keduanya memilih sendiri jaraknya dari tepi bawah, dan tidak ada
yang tahu tinggi yang lain. Itu tidak bisa diperbaiki dengan menggeser salah
satunya beberapa piksel, karena yang satu tidak pernah tahu kapan yang lain
berubah.

SELURUH TUMPUKAN BAWAH SEKARANG MILIK SATU FILE.

`AbilityBarController` memegang tiga baris di dalam satu bingkai induk:

1. bar HP dengan angka dan tanda KRITIS, plus bar stamina tipis di bawahnya
2. empat kartu kemampuan
3. strip tombol gerakan: WASD, Shift, C, Q, Space

Tingginya dijumlahkan di satu tempat (`STACK_HEIGHT`), jadi tidak ada lagi
yang bisa menabrak siapa pun. `StanceController` tinggal mengurus masukan:
tombol keyboard dan tombol sentuh.

Rupanya mengikuti rancangan Daffa: garis aksen tipis di puncak tiap kartu,
satu warna tetap per slot, lencana tombol di kiri atas, sisa cooldown sebagai
angka di kanan atas, dan bar HP yang berganti hijau, kuning, merah.

Lebar pil tombol tidak dihitung tangan, melainkan diserahkan ke dua
UIListLayout. Lebar yang ditulis sebagai angka akan memotong salah satu kata
suatu hari, dan yang pertama terpotong biasanya yang paling panjang.

Satu teks basi ikut dibetulkan di sini: state Intermission di HudController
masih berbunyi "toko buka", padahal Toko Match dicabut pada 25 Desember 2026.

## 4.ax Lari jadi gratis, dash jadi jauh, lemparan berhenti jatuh di kaki

TIGA KELUHAN PLAYTEST 26 DESEMBER 2026, DAN KETIGANYA SOAL ANGKA YANG
MENGHUKUM PEMAIN KARENA BERMAIN BENAR.

1. SHIFT DICABUT, PEMAIN SELALU BERLARI

Versi pertama memberi tiga sikap yang saling tukar lewat stamina. Di atas
kertas itu membuat gerak jadi keputusan. Di dalam permainan tidak: berjalan
tidak pernah punya alasan selain menunggu stamina pulih, dan "menunggu" bukan
keputusan, itu jeda. Yang tersisa cuma satu tombol yang harus ditahan terus
menerus supaya kecepatannya normal.

Sikap `walk` dicabut. Tinggal dua sikap, lari (bawaan, 25 stud/detik, gratis)
dan jongkok, dan stamina tinggal punya satu pembeli, yaitu dash.
`resolveStance` karena itu tidak lagi menerima stamina, dan `stepStamina`
tidak lagi menerima `moving` -- keduanya hanya dipakai sprint.

Nama `sprint` sengaja dipertahankan untuk sikap bawaan. Nama itu sudah dipakai
pose badan, FOV kamera, dan atribut yang direplikasi ke client lain.

Satu akibat yang perlu diurus: FOV kamera dulu melebar selama sprint, dan
sprint sekarang berlaku hampir sepanjang match. FOV yang melebar terus berhenti
terbaca sebagai kecepatan. Pelebarannya sekarang disimpan untuk dash, dan saat
berlari hanya muncul di atas 20 stud/detik.

2. DASH DIPASANG ULANG TIAP FRAME

Dash terasa seperti tersandung, dan sebabnya bukan angkanya. Humanoid punya
pengendali gerak sendiri yang menarik kecepatan badan kembali ke `WalkSpeed`
secepat mungkin, jadi satu suntikan kecepatan di awal dash habis dalam
beberapa frame. Yang dijanjikan 14 stud, yang sampai ke pemain seperempatnya.
Memperbesar angkanya saja tidak menyembuhkan, karena yang hilang bukan
besarnya melainkan waktunya.

Dorongannya sekarang dipasang ulang tiap frame selama dash berlangsung, dan
angkanya naik ke 92 stud/detik selama 0,32 detik, sekitar 29 stud. Biayanya
ikut naik ke 30 supaya dash tidak jadi cara berjalan yang lebih cepat.

3. LEMPARAN TIDAK LAGI MENGIKUTI SUDUT BIDIK

Jauh lemparan Granat dipetakan dari sudut kamera: menunduk melempar pendek,
mendongak melempar jauh. Yang terjadi di tangan pemain adalah bom yang jatuh
di kakinya sendiri, karena saat bertarung orang melihat ke arah musuh yang di
depan dan agak di bawah, bukan ke langit. Senjata yang meledak di kaki
pemiliknya setiap kali dipakai dengan benar bukan senjata yang sulit, dia
senjata yang rusak.

Sekarang lemparannya selalu sejauh `Balance.LOB_DISTANCE`, dan yang
menghentikannya adalah benda: musuh yang dihantam di tengah jalan, atau
dinding. Pemain membidik ARAH, bukan jarak. `HitTest.lobDistance` ikut dihapus
karena tidak ada lagi yang memanggilnya, dan garis bidik di client mengikuti
sendiri karena dia memakai `Lob.plan` yang sama.

## 4.ay Jarak lemparan: sudut bidik kembali, dengan lantai yang jauh

Membuang sudut bidik dari rumus lemparan (4.ax) memperbaiki satu keluhan dan
membuat keluhan lain pada playtest yang sama: "arah senjatanya jadi gabisa
diatur sama sekali". Betul. Senjata lempar yang jaraknya tetap cuma punya
satu cara dipakai, dan membidik jadi tidak ada artinya selain memilih arah
mata angin.

Dua keluhan itu tidak saling bertentangan, yang salah cuma angkanya. Sudut
bidik sekarang kembali mengatur jarak, 28 sampai 70 stud, bukan 4 sampai 70.
28 adalah lantainya: cukup jauh untuk tidak pernah mengenai pelempar walau
dia membidik ke kakinya sendiri, dan tetap cukup dekat untuk dipakai
melempar musuh yang sudah merapat.

Yang dipatok di test bukan cuma urutan "makin tinggi makin jauh", melainkan
lantainya sendiri, karena itu yang rusak dua kali.

## 4.az Lemparan jatuh ke lantai yang sebenarnya, bukan ke ketinggian pelempar

PERUMPAMAAN DAFFA: kalau saya melempar apel sambil melompat, atau sambil
berdiri di atas kursi, apelnya jatuh sampai LANTAI, bukan berhenti setinggi
kaki saya.

Itu persis yang salah, dan dua perbaikan sebelumnya (4.ax, 4.ay) tidak
menyentuhnya sama sekali, karena keduanya mengubah JAUH lemparan sementara
yang rusak TINGGINYA.

Lintasan lemparan dihitung dari rumus murni: berangkat setinggi
`LOB_START_HEIGHT` di atas tanah, melambung setinggi `apex`, lalu kembali ke
nol. Rumus itu tidak tahu apa-apa tentang lantai. "Nol" di dalamnya berarti
setinggi kaki PELEMPAR pada saat dia melempar, bukan setinggi lantai yang
ada di bawah sana.

Selama pemain berdiri di tanah datar keduanya kebetulan sama. Begitu dia
melompat, atau berdiri di atas panggung, bomnya meledak di udara pada
ketinggian kakinya sendiri. Dan karena arena ini penuh panggung, itu keadaan
yang sering, bukan kasus pinggir.

YANG BERUBAH

Proyektil lemparan sekarang menyimpan `originY`, ketinggian tangan dalam
koordinat dunia, jadi posisi dunianya benar-benar diketahui, bukan cuma
posisinya relatif terhadap pelempar. Tiap frame server meraycast dari posisi
frame lalu ke posisi sekarang. Benda pertama yang kena -- lantai, panggung,
dinding, badan musuh -- adalah tempat bomnya meledak. Karakter pemain
dikecualikan, semuanya, bukan cuma pelemparnya: granat yang meledak karena
menyerempet bahu kawan satu tim bukan senjata, itu jebakan.

`HitTest.lobHeight` karena itu tidak lagi menjepit `along` di `total`:
lintasannya BOLEH turun melewati titik mendaratnya dan terus jatuh. Yang
memutuskan kapan dia berhenti sekarang raycast, bukan rumus. Ada batas aman
supaya bola yang entah bagaimana tidak menyentuh apa pun tidak terbang
selamanya.

Uji kena musuh ikut diperbaiki: tingginya diukur terhadap ketinggian MUSUH,
bukan terhadap ketinggian pelempar.

Dua tempat lain yang menggambar lintasan yang sama ikut menyesuaikan. Bola
yang terlihat di client tidak lagi dihapus saat jarak datarnya habis,
melainkan menunggu kabar `stop` dari server. Dan garis bidik menyusuri
lintasannya ruas demi ruas dengan raycast, sehingga lingkaran ledakannya
mendarat di lantai yang benar, bukan melayang setinggi kaki pemain.

## 4.ba Mati lalu hidup lagi setelah 10 detik

PERMINTAAN DAFFA: "ketika karakter mati, buat dia hidup lagi dengan menunggu
10 detik".

LATAR

Respawn di Roblox bukan sesuatu yang harus ditulis sendiri. Players punya dua
properti yang mengaturnya: `CharacterAutoLoads`, yang menentukan apakah
karakter dimuat ulang sama sekali, dan `RespawnTime`, berapa detik jedanya.
Keduanya tinggal di PROPERTI PLACE, bukan di file mana pun di repo ini.

Di situ letak jebakannya. Place lobby memang sengaja menyetel
`CharacterAutoLoads` ke false, karena di lobby tidak ada karakter sama sekali,
cuma kamera dan menu. Kalau nilai itu pernah ikut tersimpan di place arena,
entah lewat Studio atau lewat satu build yang salah, pemain yang mati di arena
akan tinggal mati selamanya, dan tidak ada satu baris kode pun di repo ini
yang bisa ditunjuk sebagai sebabnya saat dicari.

YANG BERUBAH

`Balance.RESPAWN_SECONDS` jadi 10, dari 5.

`MatchService.start()` sekarang juga menyatakan `Players.CharacterAutoLoads =
true`, bersebelahan dengan baris yang menyetel `RespawnTime`. Arena menyatakan
kebalikannya lobby sendiri, bukan mengandalkan default, supaya angka 10 detik
itu benar-benar berarti sesuatu dan bukan jeda menuju kematian permanen.

Dua-duanya disetel sekali di `start()`, bukan per pemain di `CharacterAdded`:
ini properti layanan, dan menyetelnya per karakter berarti menyetelnya ulang
puluhan kali tanpa guna.

Belum ada hitung mundur di layar selama 10 detik itu. Roblox tidak menampilkan
apa pun sendiri, jadi yang terlihat pemain cuma layar diam.

## 4.bb Hitung mundur di layar selama menunggu hidup lagi

LATAR

Respawn dipegang server, lewat dua properti `Players` yang disetel
`MatchService.start()` (4.ba). Roblox yang menghitung mundur sepuluh detiknya,
bukan client. Yang TIDAK dilakukan Roblox adalah menampilkan hitungan itu: yang
dilihat pemain cuma kamera yang terlepas dari badannya dan layar yang diam,
tanpa satu tanda pun bahwa dia akan kembali.

YANG BERUBAH

`src/client/Controllers/DeathController.luau`, satu layar tunggu dengan tirai
gelap, judul "KONEKSI TERPUTUS", angka detik besar, dan satu baris pengingat
bahwa Core tetap diserang selama pemain tidak ada.

Angkanya CERMIN, bukan sumber kebenaran. Dia dihitung dari
`Balance.RESPAWN_SECONDS`, konstanta yang sama yang dipakai server untuk
menyetel `RespawnTime`, jadi dua-duanya bergeser bersama kalau angkanya diubah.
Yang mengakhiri layar ini tetap kedatangan karakter baru (`CharacterAdded`),
bukan hitungannya sampai nol. Kalau hitungannya habis lebih dulu, misalnya
server lag, teksnya berganti jadi "memuat ulang karakter" dan layarnya TIDAK
menghilang: layar yang hilang sementara pemain masih mati adalah kebohongan
yang lebih buruk daripada menunggu.

DisplayOrder 30: di bawah layar hasil (40), di atas tutorial (25). Kalau match
berakhir sementara pemain mati, yang harus dia baca adalah hasil match, bukan
hitung mundur yang tidak akan pernah selesai.

Dua keadaan yang gampang terlewat dan ditangani: kematian yang terkirim dua
kali tidak mengulang hitungannya dari sepuluh, dan karakter yang sudah mati
sebelum `Died` sempat disambung tetap memunculkan layarnya lewat pemeriksaan
`Health <= 0`.

## 4.bc Versi ponsel benar-benar bisa dimainkan

PERMINTAAN DAFFA: "aku mau versi mobile bisa dimainkan, cek seluruh logikanya
pastikan mereka bisa diklik dengan mode mobile", dengan satu syarat yang
ditegaskan di tengah pengerjaan: "jangan sampai karena perubahan untuk mobile,
malah membuat versi desktop hancur".

LATAR

Roblox memberi pemain ponsel tiga hal secara cuma-cuma: stik gerak di kiri
bawah, tombol lompat di kanan bawah, dan kamera yang berputar saat layar
digeser. Itu saja. Setiap tombol lain adalah tanggung jawab game-nya sendiri.

Arena ini mengikat seluruh serangannya ke perangkat yang tidak dimiliki
ponsel. Serangan ringan dan berat ke `MouseButton1`, lemparan ke
`MouseButton2`, tombol bantuan ke huruf F, dan pilihan peningkatan ke angka
1, 2, 3. Panelnya bahkan SENGAJA tidak menerima klik (lihat kepala
`FormController`), supaya kursor pemain PC tidak terlepas dari tengah layar
lima kali per match.

Akibatnya di ponsel: game terbuka, pemain berjalan, musuh datang, dan tidak
satu pun serangan bisa dikeluarkan. Lalu panel peningkatan muncul, menghitung
mundur dua puluh detik, dan tidak bisa dijawab, jadi server mengambilkan HP
setiap kali. Bukan "kurang nyaman di ponsel": tidak bisa dimainkan.

SYARAT YANG MENENTUKAN BENTUK PERBAIKANNYA

`TouchEnabled` TIDAK berarti "bukan PC". Laptop Windows berlayar sentuh
menyalakannya juga, dan pemainnya tetap punya mouse dan keyboard lengkap.
Gerbang yang dipakai karena itu `Device.isTouchOnly()`: menyentuh DAN tidak
punya keyboard. Perangkat yang punya dua-duanya tetap mendapat jalur PC apa
adanya.

YANG BERUBAH

`src/clientcommon/Device.luau`, satu tempat yang menjawab "pemain ini pakai
apa". Sebelumnya jawabannya ditulis ulang di tiap tempat yang membutuhkannya,
dan cuma satu tempat yang benar-benar menanyakannya.

Kartu kemampuan di HUD bawah JADI tombolnya. Tiap kartu mendapat satu
TextButton tembus pandang seukuran penuh kartunya, hanya di perangkat sentuh.
Bukan baris tombol baru di tempat lain: kartunya sudah ada di layar, sudah
menunjukkan nama kemampuan dan sisa cooldown-nya, dan satu-satunya yang kurang
adalah bisa ditekan.

Tombol itu tidak memanggil remote sendiri. Dia memanggil
`InputController.useSlot` dan `pressRanged`/`releaseRanged`, yang memanggil
`send` yang sama dengan jalur mouse, jadi gerbang cooldown, arah bidik, dan
bunyi ayunan tidak pernah bisa berbeda antara dua perangkat. Satu jalan ke
server, dua cara menekannya.

Pembagian tombolnya memang tidak sama dengan PC, dan itu disengaja. Di PC satu
tombol kiri melayani dua kemampuan: lepas cepat berarti ringan, tahan berarti
berat. Menyalin itu ke layar sentuh berarti menahan jari 0,22 detik di kartu
selebar jempol sambil jempol satunya menggeser layar untuk membidik. Di sentuh
tiap kartu punya tombolnya sendiri dan ambang tahan tidak dipakai. Yang tetap
butuh tahan cuma lemparan, karena lamanya tahan ITULAH jauhnya lemparan.

Jari yang terangkat di mana pun melepaskan isian lemparan, bukan cuma jari yang
terangkat tepat di atas kartunya: jari yang tergelincir keluar tidak pernah
memicu `MouseButton1Up` kartu itu, dan tanpa itu isiannya menggantung.

Kartu peningkatan di `FormController` ikut bisa diketuk, di perangkat sentuh
saja. Alasan panel itu menolak klik masih berlaku penuh, dan cuma berlaku untuk
perangkat yang PUNYA kursor untuk dilepas. Lencana angkanya berganti jadi "TAP"
di sana.

Tombol JONGKOK dan DASH dipindahkan. Tempat lamanya bertumpuk dengan tombol
lompat bawaan Roblox di pojok kanan bawah; sekarang keduanya duduk di tepi
kanan DI ATAS tumpukan HUD, dan angka posisinya diturunkan dari tinggi tumpukan
itu, bukan dikira-kira.

Lebar tumpukan HUD jadi 560 di layar sentuh, dari 700. Di ponsel yang
melaporkan 800 piksel, 700 menyisakan 50 piksel di tiap tepi dan tombol lompat
bawaan duduk tepat di salah satunya. Tiap kartu masih 140 piksel, jauh lebih
lebar daripada jempol.

Label tombol ikut menyesuaikan. Kartu menyebut "Ketuk" dan "Tahan", bukan
"Klik kanan" dan "F". Strip paling bawah menjawab pertanyaan yang berbeda:
pemain PC bertanya "tombol mana", pemain ponsel bertanya "bagian layar yang
mana", jadi isinya Stik, Geser, Kartu, Kanan.

KENAPA DESKTOP TIDAK TERSENTUH

Tiap perubahan di atas ada di balik `Device.isTouchOnly()`, yang di PC bernilai
false, jadi tombol sentuhnya TIDAK DIBUAT sama sekali. Itu bukan sekadar
kerapian: kalau dibuat, dia akan menelan klik yang jatuh di atas kartu
(`processed` jadi true, dan `InputController` sengaja mengabaikan input yang
sudah dipakai UI), dan pemain PC akan menemukan satu pita selebar 700 piksel di
bawah layar yang menolak setiap serangan.

Yang berubah di PC cuma satu baris, dan dia tidak mengubah perilaku apa pun:
penguncian kursor ke tengah layar sekarang dijaga `Device.hasMouse()`.

Satu hal yang TIDAK bisa diperiksa dari sini: tata letaknya di layar ponsel
yang sebenarnya. Angka-angkanya diturunkan dari tinggi tumpukan dan ukuran
tombol bawaan Roblox, bukan dari tangkapan layar perangkat nyata.

YANG DIPERIKSA DAN TERNYATA SUDAH BENAR

Seluruh place lobby: tiap tombolnya TextButton sungguhan, dan `MouseEnter` yang
dipakai di sana cuma mengubah warna, tidak menyembunyikan informasi apa pun di
balik hover. Angka 1 sampai 4 di menu utama cuma pintasan untuk tombol yang
memang sudah ada di layar.

Kartu info boss sudah punya tombol tutup sejak awal, justru untuk pemain
sentuh; labelnya sekarang tidak lagi menyebut huruf E di sana.

Panduan, layar hasil, dan layar tunggu respawn tidak butuh tombol apa pun:
semuanya hilang sendiri atau mengikuti state dari server.

Tidak ada satu pun ProximityPrompt atau ClickDetector di proyek ini, jadi tidak
ada interaksi dunia yang perlu tombol khusus.

4.bd HUD PONSEL DIKECILKAN MENGIKUTI UKURAN LAYAR (2026-12-30)

Tangkapan layar dari ponsel sungguhan menjawab satu-satunya hal yang tidak bisa
diperiksa di 4.bc: tombolnya memang bisa ditekan, tapi HUD-nya menelan layar.

Angkanya. Ponsel itu melaporkan kira-kira 950 x 440. Tumpukan HUD bawah
setinggi 176 piksel berarti 40 persen tinggi layar, karakter pemain tertutup
olehnya, dan tombol JONGKOK serta DASH yang ditaruh 246 piksel dari tepi bawah
melayang di atas separuh tinggi layar, jauh dari jempol.

Sebabnya bukan satu angka yang salah, melainkan satuannya: seluruh tata letak
ditulis sebagai piksel tetap, dan piksel tetap baru terasa salah di ponsel.
Layar PC yang paling kecil pun masih 1366 x 768. Angka yang mengambil
seperempat layar PC mengambil setengah layar ponsel.

Jadi yang ditambahkan adalah satu skala, bukan tabel angka kedua:
`Device.hudScale()` membandingkan layar sekarang dengan layar acuan 1000 x 540,
mengambil sisi yang paling mepet, dan membatasinya di 0.55 supaya tombol tidak
pernah mengecil di bawah ukuran jempol. `Device.bindHudScale()` memanggil ulang
pemakainya saat ponsel diputar.

Pemakainya tiga: tumpukan HUD bawah dan dua panel di puncak layar memakai
`UIScale`, yang mengecilkan bingkainya beserta seluruh isinya sekaligus --
termasuk tombol tembus pandang di tiap kartu, yang karena itu tidak pernah bisa
meleset dari gambarnya. Tombol JONGKOK dan DASH diletakkan ulang dengan angka,
bukan dengan `UIScale`, karena jarak 246 piksel di sana bukan bagian dari
tombolnya melainkan jarak aman terhadap tombol lompat bawaan Roblox:
mengecilkannya dengan `UIScale` justru akan menarik keduanya turun ke atas
tombol lompat itu.

Dua hal lain ikut berubah di layar sentuh. Lebar tumpukan dikembalikan ke 700
seperti PC -- angka 560 dari 4.bc mempersempit kartu tanpa memendekkan
tumpukannya, dan nama "Lempar Fork" jadi terpotong di layar yang tetap sesak.
Dan strip pil di baris paling bawah tidak dipasang sama sekali: isinya sudah
dikatakan di tempat lain (tiap kartu menuliskan "Ketuk" atau "Tahan" di
badannya, tombol JONGKOK dan DASH bertuliskan namanya), sementara harganya 36
piksel tinggi di layar yang tingginya cuma 440.

KENAPA DESKTOP TIDAK TERSENTUH, LAGI

`hudScale()` menjawab 1 di perangkat yang punya keyboard, apa pun ukuran
jendelanya. Bukan karena jendela PC tidak pernah sempit, tapi karena tata letak
PC sudah dipakai dan dibiasakan; mengecilkannya atas nama ponsel berarti
memperbaiki layar yang tidak pernah dikeluhkan sambil merusak yang sudah benar.
Titik jangkar tengah-atas yang menggantikan offset -170 dan -200 di
`HudController` menghasilkan posisi yang sama persis pada skala 1 -- angka itu
memang setengah lebar panelnya.

Hasil skala di ponsel tangkapan layar tadi: 0.81. Tumpukan bawah turun dari 40
persen tinggi layar menjadi sekitar 22 persen.
