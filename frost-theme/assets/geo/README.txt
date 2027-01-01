Taruh file GeoJSON batas negara di sini dengan nama: countries.geojson
(Natural Earth 50m, sekitar 3 MB; mencakup Singapore), misalnya:

curl -L https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_50m_admin_0_countries.geojson -o assets/geo/countries.geojson

Tanpa file ini peta tetap jalan (negara tidak diwarnai, diganti lingkaran intensitas).
