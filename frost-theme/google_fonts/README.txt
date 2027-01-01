Taruh file font statis di sini agar tidak diunduh saat runtime.
Nama file wajib mengikuti pola google_fonts: <Keluarga>-<Varian>.ttf

  BarlowCondensed-SemiBold.ttf   (w600)
  BarlowCondensed-Bold.ttf       (w700)
  JetBrainsMono-Regular.ttf      (w400)
  JetBrainsMono-Bold.ttf         (w700)
  JetBrainsMono-ExtraBold.ttf    (w800)
  OFL.txt                        (lisensi SIL OFL, wajib ikut didistribusikan)

Otomatis: bash tool/fetch_assets.sh

Jika ada bobot lain dipakai di kode, tambahkan filenya. Begitu ada file .ttf di
sini, aplikasi mematikan pengunduhan font (lihat lib/core/fonts.dart), dan bobot
yang tidak ada akan melempar error — jadi lengkapi semua bobot yang dipakai.
