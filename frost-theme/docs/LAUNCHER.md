# Launcher

Frost masih terdaftar sebagai aplikasi beranda (home) Android, tetapi tema, dock, dan laci aplikasi sudah dihapus.
Belum ada layar di Frost untuk membuka aplikasi lain.

Untuk kembali ke launcher bawaan HP: **Pengaturan > Matikan launcher**, lalu pilih launcher lain.

## File
- `android/.../AppsController.kt`: daftar aplikasi, buka aplikasi, pengaturan beranda.
- `AndroidManifest.xml`: kategori HOME, `<queries>`, `launchMode=singleTask`.
- `lib/launcher/apps_repository.dart`: data dock dan pin (belum dipakai layar mana pun).
