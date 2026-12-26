#!/usr/bin/env bash
# Mengunduh aset peta & font ke dalam proyek agar aplikasi tidak bergantung
# pada server pihak ketiga saat runtime. Jalankan SEKALI dengan internet, lalu
# commit hasilnya (assets/geo/countries.geojson dan google_fonts/*.ttf).
#
#   bash tool/fetch_assets.sh
#
# Periksa tiap URL terbuka di browser jika ada yang gagal; lokasi file di
# repositori sumber bisa berubah.
set -euo pipefail
cd "$(dirname "$0")/.."

GEO_URL="https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_50m_admin_0_countries.geojson"
FONT_BASE="https://raw.githubusercontent.com/google/fonts/main/ofl"
JB_ZIP="https://github.com/JetBrains/JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip"

echo "→ GeoJSON negara (Natural Earth 50m, domain publik; termasuk Singapore)"
mkdir -p assets/geo
curl -fL "$GEO_URL" -o assets/geo/countries.geojson

echo "→ Barlow Condensed (SemiBold, Bold) — dipakai w600 & w700"
mkdir -p google_fonts
for v in SemiBold Bold; do
  curl -fL "$FONT_BASE/barlowcondensed/BarlowCondensed-$v.ttf" -o "google_fonts/BarlowCondensed-$v.ttf"
done
curl -fL "$FONT_BASE/barlowcondensed/OFL.txt" -o google_fonts/OFL.txt

echo "→ JetBrains Mono (Regular, Bold, ExtraBold) — dipakai w400, w700, w800"
tmp="$(mktemp -d)"
curl -fL "$JB_ZIP" -o "$tmp/jb.zip"
unzip -q -o "$tmp/jb.zip" -d "$tmp"
for v in Regular Bold ExtraBold; do
  cp "$tmp"/fonts/ttf/JetBrainsMono-$v.ttf "google_fonts/JetBrainsMono-$v.ttf"
done
rm -rf "$tmp"

echo
echo "Selesai. Ukuran:"
du -h assets/geo/countries.geojson google_fonts/*.ttf
echo "Jalankan: flutter test && flutter run  (font otomatis dipakai dari assets)"
