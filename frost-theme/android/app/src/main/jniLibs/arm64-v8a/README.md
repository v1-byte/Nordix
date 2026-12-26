# Biner proot (arm64) — sudah terpasang

| Berkas | Asal | Dipakai |
|---|---|---|
| `libproot.so` | `root/bin/proot` | ya (`LinuxEnv.kt`) |
| `libproot_loader.so` | `root/libexec/proot/loader` | ya (`PROOT_LOADER`) |
| `libproot_userland.so` | `root/bin/proot-userland` (tanpa ptrace) | cadangan, belum dipakai |

Sumber: https://github.com/green-green-avk/build-proot-android (paket
`packages/proot-android-aarch64.tar.gz`, commit 01f83b8, 23 Jun 2023). Skrip build: lisensi MIT
(`LICENSE-build-proot-android.txt`). PRoot sendiri berlisensi GPL-2.0; kode sumber fork:
https://github.com/green-green-avk/proot. Dinamai `lib*.so` agar dikemas ke `nativeLibraryDir`
(Android 10+ melarang exec dari filesDir).

Catatan: belum diuji di perangkat. Jika shell gagal memulai di Android 10+ (ptrace/SELinux),
coba `libproot_userland.so` (ubah `'proot'` di `LinuxEnv.kt` -> `libproot_userland.so`).
Ganti biner dengan: `bash tool/install-proot.sh libproot.so libproot_loader.so`.
