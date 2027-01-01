# Peta bersih (tanpa tulisan)

`lib/secops/widgets/region_map.dart`: peta kini **tanpa tulisan** secara bawaan (`_showText = false`).

Disembunyikan: nama wilayah dan nomor pada pin, nama kota (hub), nama benua, angka utama (kiri atas), legenda INTENSITAS, total serangan, banner "GESER AKTIF", dan strip atribusi di bawah peta. Banner "Peta tidak tersedia" menjadi ikon awan-coret. Ubin peta sudah tanpa label (`dark_nolabels`).

Tetap ada:
- **Tombol ⓘ** di pojok kanan bawah peta menampilkan atribusi (© OpenStreetMap contributors © CARTO, Natural Earth). Atribusi tidak dihapus karena syarat penyedia tile; ikon yang terlihat jelas dan bisa diketuk umumnya diterima, tetapi periksa ketentuan penyedia yang kamu pakai.
- Mengetuk pin tetap membuka kartu detail wilayah (berisi teks, karena atas permintaan pengguna).
- Daftar wilayah di bawah peta tidak berubah.

Tombol baru di kolom kontrol peta (di bawah "tampilkan seluruh dunia"): **Tampilkan/Sembunyikan tulisan**, untuk membuka kembali semua tulisan.

Belum dikompilasi atau dilihat di layar.
