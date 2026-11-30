<#
.SYNOPSIS
Unggah ikon menu ke Roblox lewat Open Cloud, lalu tulis ID-nya ke Icons.luau.

.DESCRIPTION
Asset Manager di Studio bisa mengunggah 20 gambar sekaligus dengan rapi, tapi
dia tidak pernah memberi tahu ID-nya: untuk memakainya di kode kamu harus klik
kanan tiap gambar -> Copy ID, 20 kali, lalu menempelkannya satu per satu dan
berharap tidak ada yang tertukar.

Open Cloud mengembalikan ID sebagai JAWABAN dari unggahannya. Jadi skrip ini
mengunggah lalu menuliskan sendiri hasilnya ke `src/clientcommon/Icons.luau` --
tidak ada angka yang berpindah lewat tangan manusia, jadi tidak ada angka yang
bisa tertukar.

DAFTAR IKON DIBACA DARI Icons.luau, BUKAN DARI ISI FOLDER

Yang menentukan ikon apa saja yang dibutuhkan game adalah `ENTRIES` di
`Icons.luau`. Skrip ini membacanya, lalu mencari file `<kunci>.png` untuk tiap
entri. Akibatnya dua kesalahan yang sering terjadi jadi terlihat sebagai pesan,
bukan sebagai kotak kosong di layar berbulan-bulan kemudian:
  * entri yang tidak punya file -> disebut namanya sebelum apa pun diunggah
  * file yang tidak dipakai entri mana pun -> disebut juga, tidak diunggah

MODERASI

Gambar yang baru diunggah harus lolos moderasi Roblox dulu, biasanya beberapa
menit. Sebelum lolos, ID-nya sudah ada tapi gambarnya belum tampil -- dan di
game yang terlihat sebagai cadangan teks, bukan sebagai lubang kosong. Jadi
aman dipublish sebelum moderasinya selesai.

.PARAMETER Source
Folder berisi PNG. Default `assets/icons` di repo ini.

.PARAMETER DryRun
Periksa kunci, file, dan kunci API tanpa mengunggah apa pun.

.EXAMPLE
.\scripts\upload-icons.ps1 -DryRun

.EXAMPLE
.\scripts\upload-icons.ps1
#>

[CmdletBinding()]
param(
    [string]$Source,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$iconsPath = Join-Path $repoRoot "src\clientcommon\Icons.luau"
$configPath = Join-Path $repoRoot "src\shared\Config.luau"

if ([string]::IsNullOrWhiteSpace($Source)) {
    $Source = Join-Path $repoRoot "assets\icons"
}

$apiKey = $env:ROBLOX_API_KEY
if ([string]::IsNullOrWhiteSpace($apiKey)) {
    throw @"
ROBLOX_API_KEY belum diisi di terminal ini.

Kunci yang sama dengan publish BISA dipakai, tapi dia butuh satu izin lagi:
  https://create.roblox.com/dashboard/credentials -> kunci kamu -> EDIT
  ADD API SYSTEM -> "assets"
  Experience: Malware Invasion
  Permission: centang "write" (dan "read", untuk membaca status unggahan)
  SAVE.

Izin baru berlaku untuk kunci yang sama, jadi kuncinya tidak berubah.
"@
}

# --------------------------------------------------------------------------
# Kunci ikon yang dibutuhkan game
# --------------------------------------------------------------------------

$iconsSource = Get-Content -Raw -Path $iconsPath
$entryMatches = [regex]::Matches($iconsSource, '(?m)^\s*([a-z_]+) = \{ assetId = "([^"]*)"')
if ($entryMatches.Count -eq 0) {
    throw "Tidak menemukan satu pun entri ikon di $iconsPath"
}

$keys = @()
foreach ($match in $entryMatches) {
    $keys += $match.Groups[1].Value
}
Write-Host "$($keys.Count) ikon dibutuhkan menurut Icons.luau." -ForegroundColor DarkGray

# File yang ada, dan dua arah ketidakcocokannya.
$missing = @()
$files = @{}
foreach ($key in $keys) {
    $path = Join-Path $Source "$key.png"
    if (Test-Path $path) {
        $files[$key] = $path
    }
    else {
        $missing += $key
    }
}

if ($missing.Count -gt 0) {
    throw "PNG tidak ada untuk: $($missing -join ', ') (dicari di $Source)"
}

$extra = @()
foreach ($file in Get-ChildItem -Path $Source -Filter *.png) {
    $name = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
    if ($keys -notcontains $name) {
        $extra += $name
    }
}
if ($extra.Count -gt 0) {
    Write-Host "PNG yang tidak dipakai entri mana pun (dilewati): $($extra -join ', ')" `
        -ForegroundColor Yellow
}

# --------------------------------------------------------------------------
# Siapa pemilik asetnya
# --------------------------------------------------------------------------

# Aset diunggah atas nama pemilik experience, bukan atas nama kunci API. Dan
# ID itu tidak perlu kamu cari: dia ditanyakan dari place lobby -> universe ->
# creator, rantai yang sama yang dipakai publish.ps1.
$creatorId = $env:ROBLOX_CREATOR_ID
if ([string]::IsNullOrWhiteSpace($creatorId)) {
    $configSource = Get-Content -Raw -Path $configPath
    $placeMatch = [regex]::Match($configSource, 'Config\.LOBBY_PLACE_ID\s*=\s*(\d+)')
    if (-not $placeMatch.Success) {
        throw "Tidak menemukan Config.LOBBY_PLACE_ID di $configPath"
    }
    $placeId = $placeMatch.Groups[1].Value

    $universe = (Invoke-RestMethod -Method Get `
            -Uri "https://apis.roblox.com/universes/v1/places/$placeId/universe").universeId
    $game = (Invoke-RestMethod -Method Get `
            -Uri "https://games.roblox.com/v1/games?universeIds=$universe").data[0]
    $creatorId = $game.creator.id
    Write-Host "Pemilik aset: $($game.creator.name) ($creatorId)" -ForegroundColor DarkGray
}

if ($DryRun) {
    Write-Host ""
    Write-Host "DryRun: $($files.Count) file siap diunggah, tidak ada yang dikirim." `
        -ForegroundColor Green
    return
}

# --------------------------------------------------------------------------
# Unggah
# --------------------------------------------------------------------------

# curl.exe, bukan Invoke-RestMethod: unggahan ini multipart/form-data, dan
# `-Form` baru ada di PowerShell 7 sementara yang terpasang di Windows ini 5.1.
# Merakit multipart byte demi byte di 5.1 bisa, tapi itu 40 baris kode yang
# salah satunya pasti salah -- curl.exe sudah ada di Windows sejak lama.
$curl = "$env:SystemRoot\System32\curl.exe"
if (-not (Test-Path $curl)) {
    throw "curl.exe tidak ditemukan di $curl"
}

# Satu file sementara dipakai ulang untuk semua unggahan. Isinya ditimpa tiap
# kali, dan dihapus di akhir.
$requestPath = Join-Path $env:TEMP "malware-invasion-icon-request.json"

function Invoke-IconUpload {
    param(
        [string]$Key,
        [string]$Path
    )

    $request = '{"assetType":"Decal","displayName":"' + $Key +
    '","description":"Ikon menu Malware Invasion","creationContext":{"creator":{"userId":"' +
    $creatorId + '"}}}'

    # JSON-nya DITULIS KE FILE, lalu curl yang membacanya (`request=<file`).
    #
    # Mengirimnya sebagai argumen langsung tidak bekerja di PowerShell 5.1:
    # saat argumen diserahkan ke program eksternal, tanda kutip di dalamnya
    # hilang, dan yang sampai ke Roblox adalah `{"assetType":Decal"` -- JSON
    # rusak yang ditolak dengan "Unexpected character encountered while
    # parsing value: D". Lewat file, tidak ada satu pun karakter yang melewati
    # pengutipan PowerShell.
    Set-Content -Path $requestPath -Value $request -Encoding ASCII -NoNewline

    $raw = & $curl -s -X POST "https://apis.roblox.com/assets/v1/assets" `
        -H "x-api-key: $apiKey" `
        -F "request=<$requestPath;type=application/json" `
        -F "fileContent=@$Path;type=image/png"

    if ([string]::IsNullOrWhiteSpace($raw)) {
        throw "Roblox tidak menjawab apa pun untuk $Key"
    }

    $response = $null
    try {
        $response = $raw | ConvertFrom-Json
    }
    catch {
        throw "Jawaban Roblox untuk $Key tidak bisa dibaca: $raw"
    }

    if ($null -ne $response.message) {
        throw "Unggah $Key ditolak: $($response.message)"
    }
    if ($null -ne $response.errors) {
        throw "Unggah $Key ditolak: $raw"
    }

    # Jawabannya "operation", bukan aset. Unggahan diproses Roblox di
    # belakang layar, jadi ID-nya baru ada setelah operasinya selesai.
    $operationId = $response.operationId
    if ([string]::IsNullOrWhiteSpace($operationId) -and $null -ne $response.path) {
        $operationId = ($response.path -split "/")[-1]
    }
    if ([string]::IsNullOrWhiteSpace($operationId)) {
        throw "Tidak ada operationId untuk ${Key}: $raw"
    }

    for ($attempt = 1; $attempt -le 30; $attempt++) {
        Start-Sleep -Milliseconds 700
        $status = Invoke-RestMethod -Method Get `
            -Uri "https://apis.roblox.com/assets/v1/operations/$operationId" `
            -Headers @{ "x-api-key" = $apiKey }
        if ($status.done -eq $true) {
            $assetId = $status.response.assetId
            if ([string]::IsNullOrWhiteSpace($assetId)) {
                throw "Operasi $Key selesai tanpa assetId: $($status | ConvertTo-Json -Depth 5)"
            }
            return $assetId
        }
    }
    throw "Operasi unggah $Key tidak selesai dalam 21 detik"
}

$ids = @{}
$index = 0
foreach ($key in $keys) {
    $index++
    Write-Host ("[{0,2}/{1}] {2}" -f $index, $keys.Count, $key) -NoNewline
    $assetId = Invoke-IconUpload -Key $key -Path $files[$key]
    $ids[$key] = $assetId
    Write-Host "  -> $assetId" -ForegroundColor Green
}

# --------------------------------------------------------------------------
# Tulis hasilnya ke Icons.luau
# --------------------------------------------------------------------------

$updated = $iconsSource
foreach ($key in $keys) {
    $assetId = $ids[$key]
    $pattern = "(?m)^(\s*$key = \{ assetId = "")[^""]*("")"
    $updated = [regex]::Replace($updated, $pattern, "`${1}rbxassetid://$assetId`${2}")
}

# Mode ditukar ke "id" di langkah yang sama dengan pengisian ID-nya. Dua
# langkah terpisah berarti ada keadaan antara -- ID sudah terisi tapi mode
# masih "name" -- yang terlihat seperti "ID-nya salah semua".
$updated = $updated -replace '(?m)^local MODE: "name" \| "id" = "name"$', 'local MODE: "name" | "id" = "id"'

# Ditulis tanpa BOM.
#
# `Set-Content -Encoding UTF8` di PowerShell 5.1 menyisipkan tiga byte BOM di
# awal file, dan Luau menolaknya: "unexpected character (1:1)". Jadi file yang
# isinya benar gagal diparse, dan pesannya tidak menyebut BOM sama sekali.
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($iconsPath, $updated, $utf8NoBom)

if (Test-Path $requestPath) {
    Remove-Item $requestPath -Force
}

Write-Host ""
Write-Host "$($ids.Count) ID ditulis ke src\clientcommon\Icons.luau, MODE = id." -ForegroundColor Green
Write-Host "Gambar baru butuh beberapa menit lolos moderasi. Sebelum itu, slotnya"
Write-Host "tetap menampilkan teks cadangan -- jadi aman dipublish sekarang:"
Write-Host "  .\scripts\publish.ps1" -ForegroundColor Cyan
