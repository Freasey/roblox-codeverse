# Teks siap tempel untuk Google Form (Pengujian Alpha, SUS)

Berkas ini bukan laporan. Isinya teks mentah untuk disalin satu per satu ke
Google Form, supaya tidak perlu mengetik ulang. Instrumen resminya ada di
`Instrumen_Pengujian_CodeVerse.docx`, dan hasil jawabannya dipindahkan ke
`Lembar_Hitung_SUS_UAT.xlsx`.

Satu hal yang menentukan: **setel setiap pertanyaan SUS sebagai "Linear scale"
dengan rentang 1 sampai 4**, bukan 1 sampai 5. Label kiri `Sangat Tidak Setuju`,
label kanan `Sangat Setuju`. Kalau rentangnya terlanjur 1 sampai 5, rumus di
lembar hitung akan salah dan harus diganti seluruhnya.

Tandai semua pertanyaan sebagai **wajib diisi (Required)**. Satu butir kosong
membuat skor satu responden tidak bisa dihitung, dan responden itu terbuang.

---

## Judul formulir

```
Kuesioner Pengujian Kebergunaan Game "Malware Invasion"
```

## Deskripsi formulir

```
Kuesioner ini digunakan untuk mengukur tingkat kebergunaan game "Malware Invasion" yang dibuat pada platform Roblox. Mohon mengisi kuesioner ini setelah Anda memainkan game minimal sampai gelombang kelima. Tidak ada jawaban benar atau salah, isilah sesuai pendapat Anda sendiri. Jawaban Anda hanya digunakan untuk keperluan tugas akhir mata kuliah dan tidak disebarluaskan. Pengisian memakan waktu sekitar tiga menit. Terima kasih atas kesediaan Anda.
```

---

## Bagian 1: Data Demografi Responden

Judul bagian:

```
Bagian 1 dari 2: Data Diri Responden
```

### Pertanyaan demografi

**1. Inisial Nama** (Short answer, Required)

```
Inisial nama Anda (contoh: DAP)
```

**2. Usia** (Short answer, Required)

```
Usia Anda saat ini, ditulis angka saja (contoh: 17)
```

Setel **Response validation** ke `Number` > `Between` > `13` dan `24`, dengan
pesan galat `Kriteria responden adalah 13 sampai 24 tahun`.

Usia dikumpulkan sebagai angka pasti, bukan rentang, karena kolom usia di
lembar hitung menampung angka lalu mengelompokkannya sendiri menjadi 13-15,
16-18, 19-21, dan 22-24. Mengumpulkannya sebagai rentang justru membuat angka
itu harus diterjemahkan dua kali dan kehilangan ketelitiannya.

**3. Jenis Kelamin** (Multiple choice, Required)

```
Jenis kelamin
```

Pilihan:

```
Laki-laki
Perempuan
```

**4. Jenjang Pendidikan** (Multiple choice, Required)

```
Jenjang pendidikan yang sedang atau terakhir Anda tempuh
```

Pilihan:

```
SMP
SMA atau SMK
D3 atau S1
Lainnya
```

**5. Pengalaman Bermain Roblox** (Multiple choice, Required)

```
Sudah berapa lama Anda mengenal dan memainkan game di platform Roblox?
```

Pilihan:

```
Kurang dari 1 tahun
1-3 tahun
Lebih dari 3 tahun
```

**6. Frekuensi Bermain Game** (Multiple choice, Required)

```
Dalam seminggu terakhir, berapa hari Anda bermain game?
```

Pilihan:

```
Kurang dari 1 hari
1-2 hari
3-5 hari
6-7 hari
```

**7. Pengalaman Pemrograman** (Multiple choice, Required)

```
Bagaimana tingkat pengalaman Anda dalam mempelajari bahasa pemrograman?
```

Pilihan:

```
Belum pernah
Dasar
Menengah
Mahir
```

**8. Pengetahuan Keamanan Siber** (Multiple choice, Required)

```
Seberapa akrab Anda dengan istilah keamanan siber seperti malware, firewall, dan patch?
```

Pilihan:

```
Tidak tahu
Pernah dengar
Paham
Paham mendalam
```

**9. Perangkat yang Digunakan** (Multiple choice, Required)

```
Perangkat apa yang Anda pakai saat memainkan game ini?
```

Pilihan:

```
PC
Laptop
Lainnya
```

---

## Bagian 2: Kuesioner System Usability Scale

Judul bagian:

```
Bagian 2 dari 2: Penilaian Kebergunaan Game
```

Deskripsi bagian:

```
Berikut sepuluh pernyataan mengenai game yang baru Anda mainkan. Pilihlah satu angka yang paling sesuai dengan pendapat Anda, dengan ketentuan 1 berarti Sangat Tidak Setuju dan 4 berarti Sangat Setuju. Mohon membaca setiap pernyataan dengan teliti, karena ada pernyataan yang bernada positif dan ada yang bernada negatif.
```

### Sepuluh butir SUS

Semua butir memakai **Linear scale 1 sampai 4**, label kiri
`Sangat Tidak Setuju`, label kanan `Sangat Setuju`, dan **Required**.

Urutan butir tidak boleh diacak, karena lembar hitung membedakan butir ganjil
dan genap berdasarkan nomor urutnya.

```
1. Saya rasa saya ingin sering memainkan game ini.
```

```
2. Saya merasa game ini terlalu rumit, padahal bisa dibuat lebih sederhana.
```

```
3. Saya merasa game ini mudah dimainkan.
```

```
4. Saya rasa saya membutuhkan bantuan orang lain untuk dapat memainkan game ini.
```

```
5. Saya merasa fitur-fitur di dalam game ini berjalan sebagaimana mestinya.
```

```
6. Saya merasa ada banyak hal yang tidak konsisten di dalam game ini.
```

```
7. Saya rasa kebanyakan orang akan cepat belajar memainkan game ini.
```

```
8. Saya merasa game ini membingungkan saat dimainkan.
```

```
9. Saya merasa tidak menemui hambatan berarti saat memainkan game ini.
```

```
10. Saya perlu membiasakan diri terlebih dahulu sebelum dapat memainkan game ini dengan lancar.
```

### Pertanyaan penutup (opsional, tidak masuk perhitungan)

**Saran** (Paragraph, tidak wajib)

```
Jika ada bagian dari game ini yang menurut Anda perlu diperbaiki, mohon tuliskan di sini.
```

Butir ini tidak ikut dihitung dalam skor SUS, tetapi sangat berguna sebagai
bahan pembahasan di laporan.

---

## Sesudah jawaban terkumpul

1. Buka tab **Responses**, klik ikon Sheets untuk mengekspor ke spreadsheet.
2. Salin kolom jawaban sepuluh butir SUS ke sheet **SUS** pada
   `Lembar_Hitung_SUS_UAT.xlsx`, kolom P1 sampai P10, mulai baris 4.
3. Salin jawaban demografi ke sheet **Data Responden**. Kolom selain usia diisi
   dengan memilih dari daftar, dan ejaannya harus sama persis dengan pilihan di
   formulir. Karena itulah label di dua tempat ini disamakan.
4. Skor, grade, kategori penerimaan, dan adjective rating akan muncul sendiri di
   bawah tabel SUS.
5. Buka sheet **Rekap Demografi**. Frekuensi dan persentase tiap kategori sudah
   terhitung sendiri, tinggal disalin ke tabel Karakteristik Demografi Responden
   pada dokumen tugas. Perhatikan kolom Pemeriksaan: bila tertulis selain OK,
   ada jawaban yang ejaannya meleset dan tidak ikut terhitung.

Google Form menyimpan jawaban Linear scale sebagai angka, jadi hasil ekspornya
bisa langsung disalin tanpa diterjemahkan lebih dulu.

## Yang tidak dikerjakan lewat formulir

Pengujian beta (UAT) **tidak boleh** dijadikan Google Form. Dosen meminta
wawancara dan asesmen langsung ke pengguna akhir dengan foto sebagai bukti, jadi
kelima narasumber harus didampingi secara langsung. Lembar isian dan panduan
wawancaranya ada di bagian 6 dokumen instrumen.
