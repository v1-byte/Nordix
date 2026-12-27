# FORGE SEC-OPS (modul `lib/secops/`)

Port dari dashboard HTML/React "FORGE SEC-OPS" ke Dart/Flutter. Data tetap simulasi.

> Modul ini sekarang bagian dari aplikasi Frost Theme (tab **S-Terminal** membuka SEC-OPS lebih dulu). Langkah `flutter create`,
> izin INTERNET/POST_NOTIFICATIONS dan `queries` sudah diurus di proyek Frost (lihat `docs/SETUP.md`).
> Path di bawah relatif terhadap `lib/secops/` (kode) dan akar proyek (aset, `tool/`, `test/secops/`).

## Struktur
- `lib/data/` — lapisan data, tanpa dependensi UI
  - `models.dart` — `ThreatSnapshot` (immutable), `Stats`, `LogEntry`, `NamedVal`
  - `threat_data_source.dart` — antarmuka `ThreatDataSource`
  - `simulated_data_source.dart` — simulator (tick 1,2 dtk; `random`/`clock` bisa disuntik, `tick()` bisa dipanggil manual untuk test)
  - `remote_data_source.dart` — klien WebSocket (JSON parsial, reconnect backoff); kontrak pesan ada di komentar kelasnya
- `lib/state/` — Riverpod: `providers.dart` (sumber data + provider per-panel), `ui_state.dart` (panel/kolom/zoom peta)
- `lib/core/palette.dart` — warna, gaya teks, format angka id-ID
- `lib/widgets/` — `common`, `charts`, `region_map`, `terminal`
- `lib/secops/secops_bootstrap.dart` — `bootstrapSecOps()` (font, cache tile, prefs, notifikasi) + `SecOpsScreen`
- `lib/secops/dashboard_page.dart` — tata letak; tiap panel membaca provider sendiri

## Memilih sumber data
```bash
flutter run                                              # simulator (default)
flutter run --dart-define=FORGE_WS_URL=wss://host/stream # WebSocket sungguhan
```
Panel memakai `ref.watch(provider.select(...))`, jadi tick 1,2 dtk hanya membangun ulang
widget yang datanya berubah (log hanya tiap 4 tick, grafik tiap 2 tick), bukan seluruh halaman.

## Peta untuk produksi

**1. Aset offline (sekali, dengan internet):**
```bash
bash tool/fetch_assets.sh   # GeoJSON negara + font -> assets/geo/ dan google_fonts/
```
Commit hasilnya. Begitu ada `.ttf` di `google_fonts/`, aplikasi otomatis memakai font itu dan
mematikan pengunduhan font saat runtime (`lib/secops/core/fonts.dart`). `test/secops/geo_asset_test.dart`
memeriksa kelengkapan aset (dilewati jika belum diunduh). Lisensi font (SIL OFL) ikut terdaftar
di halaman lisensi aplikasi; GeoJSON Natural Earth domain publik.

**2. Penyedia tile berlisensi.** CARTO (default) hanya untuk pengembangan: ada batas pemakaian
gratis dan atribusi wajib. Untuk rilis, buat akun dan pilih salah satu:
```bash
flutter run --dart-define=FORGE_TILE_PROVIDER=maptiler --dart-define=FORGE_TILE_KEY=...
flutter run --dart-define=FORGE_TILE_PROVIDER=stadia   --dart-define=FORGE_TILE_KEY=...
flutter run --dart-define=FORGE_TILE_PROVIDER=custom \
  --dart-define=FORGE_TILE_URL='https://host/{z}/{x}/{y}.png?key={key}' \
  --dart-define=FORGE_TILE_KEY=... --dart-define=FORGE_TILE_ATTRIBUTION='© Penyedia © OpenStreetMap contributors'
```
Atribusi tampil permanen di strip tepat di bawah peta dan di dialog info. Konfigurasi yang salah jatuh ke CARTO
dengan peringatan di log. Periksa syarat layanan penyedia (pratinjau/caching/biaya) sebelum rilis.

**3. Cache tile offline.** Tile yang pernah dilihat disimpan di penyimpanan aplikasi (30 hari,
dibersihkan saat start). Saat pertama jalan, peta dunia zoom 0–3 (85 tile) diunduh di latar
belakang agar tampilan awal ada tanpa internet; matikan dengan `--dart-define=FORGE_TILE_PREFETCH_ZOOM=0`.
Cache tidak mendukung web (memakai `dart:io`).

**4. Kinerja.** Peta, HUD, dan garis serangan beranimasi tiap-tiapnya dibungkus `RepaintBoundary`,
sehingga animasi tidak membuat tile/poligon/panel lain digambar ulang.

Tanpa `countries.geojson` peta tetap jalan (negara tidak diwarnai, diganti lingkaran intensitas).
Efek yang selalu aktif: garis putus-putus oranye (wilayah → Jakarta) dan cyan (kota → wilayah),
titik node, label beroutline, grid, vignet, bingkai sudut, dan garis pindai.

## Mengikuti tema aktif
Warna S-Terminal (dashboard SEC-OPS, konsol, dan shell xterm) mengikuti tema yang terakhir **Diterapkan** di tab Tema.
- `lib/theme/active_theme.dart` — `ActiveTheme`: tema aktif (id disimpan di prefs, dipulihkan di `main()` sebelum `runApp`).
  Hanya hasil overlay yang tidak berawalan "Gagal" yang menjadikan tema aktif; "Kembalikan ke bawaan" menghapusnya.
- `lib/secops/core/palette.dart` — `PaletteData.fromSeeds()` menurunkan palet dari `accent1/accent2/neutral1`; `P.*` kini
  *getter*. `P.tone(Color)` menyesuaikan warna literal desain asli (gradasi oranye/cyan, bayangan, tepi) ke tema, dan
  mengembalikan warna yang sama persis bila tidak ada tema aktif.
- `lib/theme/palette_refresh.dart` — membungkus `TerminalHub`; saat tema berganti menandai seluruh subpohon kotor
  (build **dan** paint) tanpa membuat ulang State, jadi shell proot tidak terputus.

Aturan pemetaan: `accent1` -> `P.orange`/`P.teal` (aksen utama), `accent2` -> `P.cyan`; latar selalu gelap (tema terang
memakai nuansa `accent2`); teks dan aksen dinaikkan terangnya sampai kontras >= 4,5:1; **warna status tetap**
(`P.green` aman, `P.red` blokir, `P.warn` waspada).

Konsekuensi untuk kode: `P.*` **tidak boleh** dipakai di konteks `const` atau sebagai nilai bawaan parameter, dan jangan
menyimpannya di `static final`/field yang dihitung sekali. Tile peta (CARTO dark) tidak ikut diwarnai.

## Fitur produk
- **Pilihan tersimpan** (`shared_preferences`): panel (Wilayah/Grafik/Terminal), kolom data, rentang waktu, saklar notifikasi,
  dan riwayat terminal dipulihkan saat aplikasi dibuka lagi. Data tersimpan yang rusak diabaikan (kembali ke default);
  kolom baru yang ditambahkan di versi berikutnya otomatis terbuka.
- **Rentang waktu** 6J / 12J / 24J di panel Grafik. Berlaku untuk **grafik batang** (data batang mewakili 24 jam terakhir;
  rentang pendek menampilkan bagian terbaru) dan sumbu waktu relatif. Donut, pie, dan kolom angka adalah nilai terkini
  sehingga tidak ikut difilter (model data belum menyimpan riwayat untuk itu).
- **Riwayat terminal**: 50 perintah terakhir, tombol **riwayat** (daftar, ketuk untuk mengisi input, "Hapus semua"),
  dan panah atas/bawah pada papan ketik fisik.
- **Status ancaman** diturunkan dari skor aman: `< 82` WASPADA, `< 70` ANCAMAN TINGGI (`lib/core/threat_level.dart`),
  dengan histeresis 3 poin agar skor yang naik-turun di sekitar batas tidak berkedip. Label gauge mengikuti status ini.
- **Notifikasi ancaman tinggi**: tombol lonceng di header (default mati; mengaktifkan akan meminta izin sistem). Peringatan hanya
  dipicu saat status *berubah* menjadi tinggi, dengan jeda minimal 2 menit. Di layar tampil snackbar; saat aplikasi di
  background dipakai notifikasi sistem. Catatan: ini notifikasi lokal selama proses aplikasi hidup. Untuk peringatan saat
  aplikasi tertutup sepenuhnya perlu push dari server (FCM/APNs).
- **Tarik-untuk-segarkan**: simulator memajukan satu langkah (juga saat dijeda); sumber WebSocket menyambung ulang dan menunggu
  potret baru (maks. 4 detik).

### Konfigurasi platform notifikasi
`POST_NOTIFICATIONS` sudah ada di AndroidManifest proyek. Yang tersisa: aktifkan core library desugaring
(lihat langkah di `docs/SETUP.md`). Tanpa itu aplikasi tetap berjalan; peringatan hanya muncul di dalam aplikasi.

## Keterbacaan & aksesibilitas
- **Ukuran teks.** Semua teks lewat `tx()/cond()/mono()` di `lib/core/palette.dart`, yang memakai `rs()`:
  ukuran desain 6,5–13 px dipetakan linear ke 11–13 px (hierarki tetap, tidak ada teks < 11 px). Ukuran ≥ 13 tidak berubah.
- **Pengaturan ukuran teks sistem** dihormati 100%–200% (`MaterialApp.builder` di `main.dart`, batas `kMaxTextScale`).
  Teks di atas kanvas peta dibatasi 125–130% karena posisinya tetap; daftar wilayah di bawahnya memakai skala penuh.
  Angka di tengah gauge/donut memakai `FittedBox` agar tidak keluar dari lubangnya.
- **Tata letak adaptif** (`lib/core/responsive.dart`): `< 600` ponsel potret, `600–899` medium, `≥ 900` tablet/landscape
  dengan dua panel (peta + grafik di kiri, kolom data + terminal di kanan). Kolom data per baris mengikuti lebar dan skala
  teks (`columnsFor`: 2 di ponsel, 1 pada teks besar, 3 di layar lebar). Panel grafik menumpuk vertikal di layar sempit.
  Tinggi peta dibatasi tinggi layar sehingga tidak melebihi layar pada landscape ponsel.
- **Area sentuh** tombol: ikon 40×44, chip utama 44, chip kolom/terminal 40, tombol peta 44×44 (tampilan visual tetap ringkas).
- **Kontras.** `P.mute` dan `P.faint` dinaikkan agar ≥ 4,5:1 (WCAG AA) di atas panel; dijaga oleh `test/secops/responsive_test.dart`.
- **Semantik.** Judul kolom/panel bertanda `header`, tombol memakai label + `onTap` semantik.
- Belum dikerjakan: mode "kurangi gerakan" (animasi HUD/ping tetap jalan) dan pengujian dengan pembaca layar sungguhan.

## Catatan perbedaan dari versi web
- Peta memakai `flutter_map` + tile gelap (default CARTO, bisa diganti; versi web memakai peta bawaan platform). Pin 1–5 sama; legenda intensitas tetap hanya legenda seperti aslinya.
- Peta: lingkaran intensitas per wilayah (warna mengikuti legenda & data live), garis serangan beranimasi ke Jakarta, cincin denyut, label kota, kartu detail saat pin/baris diketuk. Geser 1 jari dimatikan agar halaman bisa di-scroll; nyalakan lewat tombol tangan di sisi kiri peta. Tombol di bawahnya mengembalikan tampilan dunia, dan tombol terjemah menyalakan/mematikan nama negara & kota pada peta. Ada 23 kota pemantau tambahan (daftar di `hubs`, `region_map.dart`) dengan titik berwarna intensitas; namanya muncul saat zoom mendekat.
- Riwayat perintah terminal ke server (`records.*`) dihapus karena bergantung backend; terminal tetap berjalan lokal.
- Font Barlow Condensed & JetBrains Mono diunduh lewat `google_fonts`; untuk offline jalankan `tool/fetch_assets.sh` (lihat bagian Peta untuk produksi).

## Test & CI
```bash
flutter test                                        # unit test + golden
flutter test --update-goldens test/secops/golden_test.dart # buat/perbarui gambar acuan, lalu commit test/secops/goldens/
flutter analyze
```
- `test/secops/simulated_data_source_test.dart`, `remote_data_source_test.dart` — sumber data
- `test/secops/terminal_engine_test.dart` — perintah terminal (logika murni di `lib/secops/core/terminal_engine.dart`)
- `test/secops/providers_test.dart` — rebuild per panel & state UI
- `test/secops/product_features_test.dart` — penyimpanan pilihan, rentang waktu, riwayat terminal, refresh, status & peringatan ancaman tinggi
- `test/secops/responsive_test.dart` — skala teks `rs()`, kelas layar, jumlah kolom, tinggi peta, kontras warna, area sentuh
- `test/secops/golden_test.dart` — gauge, bar, donut, pie (font Ahem, toleransi 0,5% di `flutter_test_config.dart`)
- `.github/workflows/ci.yml` — `flutter analyze` + `flutter test` pada tiap push/PR

## Titik serangan asli (bukan simulasi)
Titik pancar di peta hanya berasal dari server `tool/threat_server.py`, yang membaca log blokir UFW.
Server harus punya IP publik, sertifikat TLS, dan berkas GeoLite2-City.mmdb (akun gratis MaxMind).

```bash
pip install 'websockets>=13' geoip2
export SECOPS_TOKEN=$(openssl rand -hex 24); echo $SECOPS_TOKEN
sudo ufw logging on
sudo -E python3 tool/threat_server.py --log /var/log/ufw.log --db GeoLite2-City.mmdb \
    --lat <lintang server> --lng <bujur server> --cert fullchain.pem --key privkey.pem
```
Lalu di konsol SEC-OPS: `server wss://nama-host:8765/?token=TOKEN` (`server off` untuk memutus).

Lokasi IP adalah perkiraan GeoIP: negara umumnya benar, kota bisa meleset, dan VPN/proxy menyembunyikan asal asli.
Penanda lokasi Anda hanya muncul bila GPS asli terbaca; posisi dari aplikasi fake GPS diabaikan.
