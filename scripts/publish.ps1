<#
.SYNOPSIS
Bangun dua place lalu publish keduanya lewat Roblox Open Cloud, tanpa Studio.

.DESCRIPTION
Studio tidak dibutuhkan untuk publish. Yang dilakukan tombol "Publish to
Roblox" di Studio adalah mengunggah file place ke endpoint Open Cloud; skrip
ini melakukan hal yang sama persis, dan karenanya memakan belasan detik alih-
alih "buka Studio, buka file, tunggu, publish, ulangi untuk place kedua".

ID PLACE DIBACA DARI Config.luau, BUKAN DITULIS DI SINI

Dua place di game ini hampir identik isinya dan bedanya tidak terlihat dari
nama file. Mengunggah `codeverse.rbxl` (arena) ke place lobby menghasilkan
kerusakan yang sulit dilacak: pemain masuk game dan langsung berada di arena
publik tanpa room, lalu dilempar kembali ke lobby yang ternyata juga arena.

Jadi ID-nya tidak boleh ada dua kali di repo ini. Skrip ini membaca
`src/shared/Config.luau` -- sumber yang sama yang dipakai game saat runtime --
sehingga skrip dan game tidak pernah bisa berbeda pendapat soal place mana yang
mana.

KUNCI API TIDAK PERNAH DISIMPAN DI REPO

Kunci dibaca dari environment variable `ROBLOX_API_KEY`. Dia tidak ditulis ke
file mana pun, tidak masuk git, dan tidak tercetak ke layar. Cara membuatnya
ada di pesan error kalau variabelnya belum ada.

.PARAMETER VersionType
`Published` (default) membuat versi baru dan LANGSUNG menjadikannya versi yang
dimainkan orang. `Saved` mengunggahnya sebagai draft yang tidak live -- dipakai
kalau kamu ingin memeriksanya di Studio lebih dulu.

.PARAMETER SkipBuild
Lewati `rojo build` dan unggah file yang sudah ada di `build/`. Hanya aman
kalau kamu baru saja build dan tidak mengubah apa pun sesudahnya.

.EXAMPLE
$env:ROBLOX_API_KEY = "<kunci dari Creator Dashboard>"
.\scripts\publish.ps1

.EXAMPLE
.\scripts\publish.ps1 -VersionType Saved
#>

[CmdletBinding()]
param(
    [ValidateSet("Published", "Saved")]
    [string]$VersionType = "Published",

    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"

# Akar repo dihitung dari lokasi skrip, bukan dari direktori kerja: skrip yang
# mengandalkan cwd akan membangun place dari folder yang salah kalau dijalankan
# dari mana pun selain akar repo.
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$configPath = Join-Path $repoRoot "src\shared\Config.luau"
$buildDir = Join-Path $repoRoot "build"

function Read-PlaceId {
    param(
        [string]$Name
    )

    $source = Get-Content -Raw -Path $configPath
    $match = [regex]::Match($source, "Config\.$Name\s*=\s*(\d+)")
    if (-not $match.Success) {
        throw "Tidak menemukan Config.$Name di $configPath"
    }
    $value = [uint64]$match.Groups[1].Value
    if ($value -le 0) {
        throw "Config.$Name masih 0. Isi ID place-nya dulu."
    }
    return $value
}

$apiKey = $env:ROBLOX_API_KEY
if ([string]::IsNullOrWhiteSpace($apiKey)) {
    throw @"
ROBLOX_API_KEY belum diisi.

Buat sekali saja:
  1. Buka https://create.roblox.com/dashboard/credentials
  2. CREATE API KEY. Namanya bebas, misal "publish dari laptop".
  3. ADD API SYSTEM -> pilih "universe-places".
     (Dulu namanya "Place Management". BUKAN "universe-place-instances",
     yang mengurus server yang sedang berjalan, dan bukan "marketplace".)
  4. Di kolom Experience, tambahkan experience Malware Invasion.
  5. Permission: centang "write". "read" tidak dibutuhkan untuk publish.
  6. Security -> Accepted IP Addresses: isi 0.0.0.0/0 (atau IP-mu sendiri).
  7. Expiration: pilih sesukamu. SAVE & GENERATE KEY, lalu salin kuncinya.

Kuncinya cuma tampil sekali. Di PowerShell:
  `$env:ROBLOX_API_KEY = "kunci-yang-kamu-salin"

Itu berlaku selama jendela terminal ini terbuka. Supaya tidak hilang:
  setx ROBLOX_API_KEY "kunci-yang-kamu-salin"
lalu buka terminal baru.
"@
}

$lobbyPlaceId = Read-PlaceId -Name "LOBBY_PLACE_ID"
$arenaPlaceId = Read-PlaceId -Name "ARENA_PLACE_ID"

if ($lobbyPlaceId -eq $arenaPlaceId) {
    throw "LOBBY_PLACE_ID dan ARENA_PLACE_ID sama ($lobbyPlaceId). Salah satu salah isi."
}

# Universe ID bukan place ID, dan keduanya gampang tertukar karena sama-sama
# angka panjang. Kalau belum diisi, dia DITANYAKAN ke Roblox dari place lobby
# -- endpoint ini mengembalikan universe pemilik sebuah place, jadi tidak ada
# angka keempat yang harus kamu cari sendiri di dashboard.
$universeId = $env:ROBLOX_UNIVERSE_ID
if ([string]::IsNullOrWhiteSpace($universeId)) {
    Write-Host "Mencari universe dari place lobby..." -ForegroundColor DarkGray
    $lookup = Invoke-RestMethod -Method Get `
        -Uri "https://apis.roblox.com/universes/v1/places/$lobbyPlaceId/universe"
    $universeId = $lookup.universeId
    if ([string]::IsNullOrWhiteSpace($universeId)) {
        throw "Universe tidak ketemu untuk place $lobbyPlaceId. Isi `$env:ROBLOX_UNIVERSE_ID manual."
    }
}

# Kedua place WAJIB satu universe, dan itu diperiksa di sini sebelum apa pun
# diunggah.
#
# Masalah ini sudah pernah terjadi (30 November 2026): arena dan lobby dibuat
# sebagai dua experience terpisah, dan akibatnya `TeleportService:ReserveServer`
# menolak memesan server arena -- dia cuma boleh memesan place di universe-nya
# sendiri. Yang terlihat pemain waktu itu cuma tombol "Buat room" yang gagal
# tanpa sebab.
#
# Tanpa pemeriksaan ini, kesalahan yang sama akan muncul sebagai HTTP 403 dari
# endpoint publish -- pesan yang sama sekali tidak menyebut universe.
$arenaUniverse = (Invoke-RestMethod -Method Get `
        -Uri "https://apis.roblox.com/universes/v1/places/$arenaPlaceId/universe").universeId
if ("$arenaUniverse" -ne "$universeId") {
    throw @"
Place arena ($arenaPlaceId) ada di universe $arenaUniverse, sementara lobby
($lobbyPlaceId) di universe $universeId.

Dua place di universe berbeda TIDAK bisa saling teleport: ReserveServer hanya
boleh memesan place di universe-nya sendiri. Arena harus dibuat ulang sebagai
place di dalam experience milik lobby (Creator Dashboard -> experience lobby ->
Places -> Create Place), lalu ID barunya diisi ke Config.ARENA_PLACE_ID.
"@
}

Write-Host ""
Write-Host "Universe   : $universeId"
Write-Host "Lobby      : $lobbyPlaceId  <- build\codeverse-lobby.rbxl"
Write-Host "Arena      : $arenaPlaceId  <- build\codeverse.rbxl"
Write-Host "VersionType: $VersionType"
Write-Host ""

if (-not $SkipBuild) {
    Push-Location $repoRoot
    try {
        if (-not (Test-Path $buildDir)) {
            New-Item -ItemType Directory -Path $buildDir | Out-Null
        }
        # Dibangun ulang SETIAP KALI, bukan memakai file lama. File .rbxl di
        # build/ tidak punya cara memberi tahu bahwa dia dibuat sebelum
        # perubahan terakhir, dan publish yang mengunggah build basi terlihat
        # persis seperti publish yang berhasil -- kecuali perbaikanmu tidak ada
        # di dalamnya.
        Write-Host "Membangun dua place..." -ForegroundColor Cyan
        rojo build default.project.json --output build/codeverse.rbxl
        if ($LASTEXITCODE -ne 0) { throw "rojo build arena gagal" }
        rojo build lobby.project.json --output build/codeverse-lobby.rbxl
        if ($LASTEXITCODE -ne 0) { throw "rojo build lobby gagal" }
    }
    finally {
        Pop-Location
    }
}

function Publish-Place {
    param(
        [uint64]$PlaceId,
        [string]$FileName,
        [string]$Label
    )

    $path = Join-Path $buildDir $FileName
    if (-not (Test-Path $path)) {
        throw "$path tidak ada. Jalankan tanpa -SkipBuild."
    }

    $sizeKb = [math]::Round((Get-Item $path).Length / 1KB)
    Write-Host "Publish $Label ($sizeKb KB) ke place $PlaceId..." -ForegroundColor Cyan

    $uri = "https://apis.roblox.com/universes/v1/$universeId/places/$PlaceId/versions?versionType=$VersionType"
    try {
        $response = Invoke-RestMethod -Method Post -Uri $uri `
            -Headers @{ "x-api-key" = $apiKey } `
            -ContentType "application/octet-stream" `
            -InFile $path
        Write-Host "  OK, versi $($response.versionNumber)" -ForegroundColor Green
    }
    catch {
        # Pesan Roblox dibaca dari body, bukan cuma status code: 403 bisa
        # berarti kunci tanpa izin Place Management, IP yang tidak masuk daftar,
        # ATAU place yang bukan milik universe ini. Ketiganya butuh tindakan
        # yang berbeda, dan hanya body-nya yang membedakannya.
        $detail = $_.Exception.Message
        $result = $_.Exception.Response
        if ($null -ne $result) {
            try {
                $reader = New-Object System.IO.StreamReader($result.GetResponseStream())
                $body = $reader.ReadToEnd()
                if (-not [string]::IsNullOrWhiteSpace($body)) {
                    $detail = $body
                }
            }
            catch {
                # Body tidak terbaca; pesan exception saja yang dipakai.
            }
        }
        throw "Publish $Label GAGAL: $detail"
    }
}

Publish-Place -PlaceId $lobbyPlaceId -FileName "codeverse-lobby.rbxl" -Label "LOBBY"
Publish-Place -PlaceId $arenaPlaceId -FileName "codeverse.rbxl" -Label "ARENA"

Write-Host ""
Write-Host "Dua place sudah ter-publish." -ForegroundColor Green
if ($VersionType -eq "Published") {
    Write-Host "Versi ini yang dimainkan sekarang. Keluar-masuk game untuk memuatnya."
}
else {
    Write-Host "Diunggah sebagai Saved (draft). Belum dimainkan siapa pun."
}
