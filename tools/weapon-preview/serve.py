"""Server lokal untuk harness pratinjau senjata.

Bukan sekadar pembungkus `python -m http.server`: yang penting di sini header
Cache-Control. Alurnya mengedit WeaponVisuals.luau lalu refresh, berkali-kali,
dan browser yang menyimpan index.html atau weapons.js di cache akan
menampilkan senjata versi sebelumnya tanpa memberi tahu siapa pun. Satu sore
sudah pernah terbuang untuk menilai bentuk yang ternyata sudah tidak ada.

Jalankan dari akar repo:
    python tools/weapon-preview/serve.py
"""

import functools
import http.server
import os
import sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8777
ROOT = os.path.dirname(os.path.abspath(__file__))


class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store, must-revalidate")
        super().end_headers()

    def log_message(self, fmt, *args):
        pass  # permintaan aset tiap refresh bikin terminalnya tidak terbaca


def main() -> None:
    if not os.path.exists(os.path.join(ROOT, "weapons.js")):
        print("weapons.js belum ada. Jalankan dulu dari akar repo:")
        print("    lune run tools/weapon-preview/dump_weapons")
        print()
    handler = functools.partial(NoCacheHandler, directory=ROOT)
    with http.server.ThreadingHTTPServer(("127.0.0.1", PORT), handler) as httpd:
        print(f"Harness pratinjau senjata: http://127.0.0.1:{PORT}/gerakan.html")
        print("Ctrl+C untuk berhenti.")
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\nberhenti.")


if __name__ == "__main__":
    main()
