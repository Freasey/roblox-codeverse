--!strict
-- Device.luau: satu-satunya tempat yang menjawab "pemain ini pakai apa".
--
-- Sebelum file ini ada, jawabannya ditulis ulang di tiap tempat yang
-- membutuhkannya, dan cuma satu tempat yang benar-benar menanyakannya
-- (`StanceController`). Akibatnya seluruh arena diam-diam mengandaikan ada
-- mouse dan keyboard: empat kemampuan terikat ke tombol mouse, pilihan
-- peningkatan terikat ke angka 1, 2, 3, dan tidak ada satu pun yang bisa
-- disentuh. Di ponsel, game-nya bisa dibuka, pemainnya bisa berjalan, dan
-- tidak satu pun serangan bisa dikeluarkan.
--
-- YANG PENTING DI SINI: `TouchEnabled` TIDAK BERARTI "BUKAN PC".
--
-- Laptop Windows berlayar sentuh menyalakan `TouchEnabled` juga, dan pemainnya
-- tetap punya mouse dan keyboard lengkap. Kalau tombol sentuh dipasang hanya
-- karena layarnya bisa disentuh, pemain PC itu akan kehilangan sebagian
-- arenanya di balik tombol yang tidak pernah dia butuhkan.
--
-- Jadi yang dipakai sebagai gerbang adalah `isTouchOnly()`: menyentuh DAN
-- tidak punya keyboard. Perangkat yang punya dua-duanya tetap mendapat jalur
-- PC apa adanya, persis seperti sebelum file ini ada.

local UserInputService = game:GetService("UserInputService")

local Device = {}

-- Perangkat ini punya layar sentuh, apa pun yang lain yang dia punya.
function Device.isTouch(): boolean
	return UserInputService.TouchEnabled
end

-- Perangkat ini HANYA punya layar sentuh. Inilah gerbang untuk semua tombol
-- sentuh dan label bergaya sentuh: ponsel dan tablet tanpa keyboard.
function Device.isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Ada penunjuk yang bisa dikunci ke tengah layar. Dipakai `InputController`
-- sebelum menyetel `MouseBehavior`: menyetelnya di perangkat tanpa mouse tidak
-- menjelaskan apa pun kepada pembaca berikutnya tentang kenapa baris itu ada.
function Device.hasMouse(): boolean
	return UserInputService.MouseEnabled
end

return Device
