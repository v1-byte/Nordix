import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';

const _ua = {'User-Agent': 'PetaIntel/1.0 (tech.frostbyte.frosttheme)'};

Future<dynamic> getJson(String host, String path, Map<String, String> q) async {
  final r = await http
      .get(Uri.https(host, path, q), headers: _ua)
      .timeout(const Duration(seconds: 35));
  if (r.statusCode != 200) throw Exception('$host: ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes));
}

Future<dynamic> address(LatLng p, double zoom) =>
    getJson('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2', 'lat': '${p.latitude}', 'lon': '${p.longitude}',
      'zoom': '${zoom.round().clamp(3, 18)}', 'accept-language': 'en',
      'extratags': '1',
    });

Future<dynamic> search(String text) => getJson('nominatim.openstreetmap.org',
    '/search', {'format': 'jsonv2', 'q': text, 'limit': '1'});

Future<dynamic> weather(LatLng p) =>
    getJson('api.open-meteo.com', '/v1/forecast', {
      'latitude': '${p.latitude}', 'longitude': '${p.longitude}',
      'current':
          'temperature_2m,relative_humidity_2m,precipitation,wind_speed_10m,is_day,'
          'apparent_temperature,cloud_cover,surface_pressure,wind_direction_10m,wind_gusts_10m',
      'daily': 'precipitation_sum,sunrise,sunset,temperature_2m_max,temperature_2m_min,uv_index_max',
      'past_days': '30', 'forecast_days': '1', 'timezone': 'auto',
    });

const _label = {
  'building': 'Building type', 'building:levels': 'Floors',
  'building:levels:underground': 'Underground floors', 'roof:shape': 'Roof',
  'building:material': 'Material', 'start_date': 'Built',
  'highway': 'Road type', 'lanes': 'Lanes', 'surface': 'Surface',
  'maxspeed': 'Speed limit', 'oneway': 'One way', 'bridge': 'Bridge',
  'tunnel': 'Tunnel', 'lit': 'Street lighting', 'waterway': 'Waterway type',
  'water': 'Water type', 'width': 'Width (m)', 'intermittent': 'Seasonal',
  'amenity': 'Facility', 'shop': 'Shop', 'opening_hours': 'Opening hours',
  'operator': 'Operator', 'addr:street': 'Street',
  'addr:housenumber': 'Number', 'ele': 'Elevation (m)',
  'leaf_type': 'Leaf type',
};

String describe(Map t) {
  final lines = <String>['${t['name'] ?? '(unnamed)'}'];
  if (t['building'] != null) {
    final n = num.tryParse('${t['building:levels']}');
    lines.add(t['height'] != null
        ? 'Height: ${'${t['height']}'.replaceAll(' m', '')} m (recorded)'
        : n != null
            ? 'Height: ±${(n * 3.2).round()} m (estimated from floors)'
            : 'Height: not recorded');
  }
  if (t['waterway'] != null || t['depth'] != null) {
    lines.add('Depth (m): ${t['depth'] ?? 'not recorded'}');
  }
  for (final k in _label.keys) {
    if (t[k] != null) lines.add('${_label[k]}: ${t[k]}');
  }
  // Semua tag lain yang tercatat.
  for (final k in t.keys) {
    if (!_label.containsKey(k) &&
        !RegExp(r'^(name|height|depth|source|ref:|note|fixme)').hasMatch('$k')) {
      lines.add('$k: ${t[k]}');
    }
  }
  return lines.join('\n   ');
}

/// Jenis lokasi menurut objek OpenStreetMap terdekat.
String placeType(dynamic j) {
  final String t = '${j['type'] ?? ''}', c = '${j['category'] ?? ''}';
  if (t.isEmpty) return 'not recorded';
  return (t == 'yes' ? c : t).replaceAll('_', ' ');
}

/// Objek OpenStreetMap di titik dan sekitarnya, per kelompok.
Future<Map<String, Set<String>>> nearby(LatLng p) async {
  final at = '${p.latitude},${p.longitude}';
  final j = await getJson('overpass-api.de', '/api/interpreter', {
    'data': '[out:json][timeout:25];'
        '(nwr(around:30,$at)[building];way(around:30,$at)[highway];'
        'nwr(around:60,$at)[amenity];nwr(around:60,$at)[shop];);out tags 60;'
        '(way(around:1500,$at)[waterway];'
        'nwr(around:1500,$at)[natural~"^(water|wood|peak)\$"];'
        'nwr(around:1500,$at)[landuse=forest];);out tags 150;'
        'way(around:250,$at)[highway][name];out tags 80;'
  });
  const b = 'BUILDINGS (30 m)', w = 'RIVERS & WATER (1.5 km)';
  const r = 'STREETS & ALLEYS (250 m)', f = 'FACILITIES (60 m)';
  const h = 'FORESTS & PEAKS (1.5 km)';
  final out = <String, Set<String>>{b: {}, w: {}, r: {}, f: {}, h: {}};
  for (final e in j['elements']) {
    final Map t = e['tags'] ?? {};
    final k = t['waterway'] != null || t['natural'] == 'water'
        ? w
        : t['natural'] == 'wood' ||
                t['natural'] == 'peak' ||
                t['landuse'] == 'forest'
            ? h
            : t['highway'] != null
                ? r
                : t['building'] != null
                    ? b
                    : f;
    out[k]!.add(describe(t));
  }
  return out;
}

/// Relief darat atau kedalaman laut (grid ±450 m), bukan dasar sungai.
Future<String> relief(LatLng p) async {
  final j = await getJson('api.opentopodata.org', '/v1/gebco2020',
      {'locations': '${p.latitude},${p.longitude}'});
  final num? e = j['results'][0]['elevation'];
  if (e == null) return 'Terrain data unavailable';
  return e < 0
      ? 'Seabed depth (GEBCO, ±450 m grid): ${-e} m below sea level'
      : 'Terrain (GEBCO, ±450 m grid): $e m above sea level';
}

Future<String> discharge(LatLng p) async {
  final j = await getJson('flood-api.open-meteo.com', '/v1/flood', {
    'latitude': '${p.latitude}',
    'longitude': '${p.longitude}',
    'daily': 'river_discharge',
    'forecast_days': '1',
  });
  final List v = j['daily']['river_discharge'];
  return v.isEmpty || v.first == null
      ? 'River discharge: not available at this point'
      : 'River discharge today: ${v.first} m³/s\n'
          '(GloFAS model, largest river within a ±5 km cell; this is not depth)';
}

/// Server FOSSGIS: profil mobil, sepeda, dan jalan kaki (pemakaian ringan).
Future<dynamic> routes(LatLng a, LatLng b, String mode) => getJson(
    'routing.openstreetmap.de',
    '/routed-$mode/route/v1/driving/${a.longitude},${a.latitude};${b.longitude},${b.latitude}',
    {
      'overview': 'full', 'geometries': 'geojson', 'steps': 'true',
      'alternatives': 'true',
    });

/// Perkiraan musim: tropis dari curah hujan 30 hari, lainnya dari bulan.
String season(double lat, double? rain30) {
  if (lat.abs() < 23.5) {
    if (rain30 == null) return 'Tropis';
    final kind = rain30 >= 150 ? 'hujan' : rain30 >= 60 ? 'peralihan' : 'kemarau';
    return 'Cenderung $kind (${rain30.round()} mm / 30 hari)';
  }
  var i = (DateTime.now().month % 12) ~/ 3;
  if (lat < 0) i = (i + 2) % 4;
  return ['Musim dingin', 'Musim semi', 'Musim panas', 'Musim gugur'][i];
}

/// Ibu kota, penduduk, dan luas negara dari Wikidata.
Future<String> country(String? code) async {
  if (code == null) return 'Outside any country';
  final j = await getJson('query.wikidata.org', '/sparql', {
    'format': 'json',
    'query': 'SELECT ?nLabel ?kLabel ?p ?l WHERE{'
        '?n wdt:P297 "${code.toUpperCase()}".'
        'OPTIONAL{?n wdt:P36 ?k}'
        'OPTIONAL{?n wdt:P1082 ?p}OPTIONAL{?n wdt:P2046 ?l}'
        'SERVICE wikibase:label{bd:serviceParam wikibase:language "en".}}',
  });
  final List b = j['results']['bindings'];
  if (b.isEmpty) return 'No country data recorded';
  String v(String k) => '${b.first[k]?['value'] ?? '-'}';
  final capitals = {for (final r in b)
      if (r['kLabel'] != null) r['kLabel']['value']
  };
  return 'Country: ${v('nLabel')}\nCapital: ${capitals.isEmpty ? '-' : capitals.join(', ')}\n'
      'Population: ${v('p')}\nArea: ${v('l')} km²';
}

const _id = {
  'tree': 'pohon', 'street_lamp': 'lampu jalan', 'crossing': 'penyeberangan',
  'bus_stop': 'halte', 'traffic_signals': 'lampu merah', 'pole': 'tiang',
  'tower': 'menara', 'gate': 'gerbang', 'fence': 'pagar', 'wall': 'tembok',
  'bench': 'bangku', 'parking': 'parkir', 'fuel': 'SPBU',
  'place_of_worship': 'tempat ibadah', 'school': 'sekolah',
  'waste_basket': 'tempat sampah', 'footway': 'trotoar', 'steps': 'tangga',
  'path': 'setapak', 'service': '',
};

const _kinds = {
  'building': ('gedung', '#ffffff'), 'amenity': ('fasilitas', '#ffb36b'),
  'shop': ('toko', '#ff5470'), 'natural': ('alam', '#46e08a'),
  'barrier': ('pagar', '#c9a66b'), 'power': ('listrik', '#c9a6ff'),
  'highway': ('jalan', '#39d5ff'),
};

/// Objek kecil di sekitar titik tengah (±450 m): pohon, pagar, tiang, toko.
Future<(Map<String, dynamic>, String)> osmDetail(LatLng c) async {
  final area = '${c.latitude - .004},${c.longitude - .004},'
      '${c.latitude + .004},${c.longitude + .004}';
  final j = await getJson('overpass-api.de', '/api/interpreter', {
    'data': '[out:json][timeout:25][bbox:$area];'
        '(node[~"^(amenity|shop|natural|highway|office|tourism|leisure|public_transport|emergency|power|man_made|barrier|historic|craft|healthcare)\$"~"."];'
        'way[barrier];way[power=line];way[leisure];way[building][name];'
        'way[highway~"^(footway|steps|path|service|pedestrian|cycleway)\$"];);'
        'out geom 2000;'
  });
  final features = <Map<String, dynamic>>[];
  final count = <String, int>{};
  for (final e in j['elements']) {
    final Map t = e['tags'] ?? {};
    final key = _kinds.keys.firstWhere((k) => t[k] != null, orElse: () => '');
    final (kind, color) = _kinds[key] ?? ('lainnya', '#e8f4ff');
    final raw = t['name'] ?? (key.isEmpty || key == 'building' ? '' : t[key]);
    var label = _id[raw] ?? '$raw'.replaceAll('_', ' ');
    if (t['height'] != null) {
      label = '$label ${'${t['height']}'.replaceAll(' m', '')} m';
    }
    count[kind] = (count[kind] ?? 0) + 1;
    final line = e['geometry'] as List?;
    features.add({
      'type': 'Feature',
      'properties': {'n': label, 'c': color},
      'geometry': line == null
          ? {'type': 'Point', 'coordinates': [e['lon'], e['lat']]}
          : {
              'type': 'LineString',
              'coordinates': [for (final p in line) [p['lon'], p['lat']]]
            },
    });
  }
  return (
    {'type': 'FeatureCollection', 'features': features},
    '${features.length} objek: ${count.entries.map((e) => '${e.value} ${e.key}').join(' · ')}'
  );
}

const agent = _ua;

/// Foto Wikimedia Commons dalam radius 10 km.
Future<List<({String url, String credit})>> photos(LatLng p) async {
  final j = await getJson('commons.wikimedia.org', '/w/api.php', {
    'action': 'query', 'format': 'json', 'generator': 'geosearch',
    'ggscoord': '${p.latitude}|${p.longitude}', 'ggsradius': '10000',
    'ggslimit': '8', 'ggsnamespace': '6', 'prop': 'imageinfo',
    'iiprop': 'url|extmetadata', 'iiurlwidth': '400',
  });
  String meta(dynamic i, String k) => '${i['extmetadata']?[k]?['value'] ?? ''}'
      .replaceAll(RegExp('<[^>]*>'), '')
      .trim();
  return [
    for (final x in ((j['query']?['pages'] ?? {}) as Map).values)
      if (x['imageinfo']?[0]?['thumburl'] != null)
        (
          url: '${x['imageinfo'][0]['thumburl']}',
          credit:
              '${meta(x['imageinfo'][0], 'Artist')} · ${meta(x['imageinfo'][0], 'LicenseShortName')}'
        )
  ];
}

/// Nama laut, selat, atau teluk untuk titik di air.
Future<String?> sea(LatLng p) async {
  try {
    final List j = await getJson('www.marineregions.org',
        '/rest/getGazetteerRecordsByLatLong.json/${p.latitude}/${p.longitude}/', {});
    for (final r in j) {
      if (RegExp('Sea|Ocean|Strait|Gulf|Bay').hasMatch('${r['placeType']}')) {
        return '${r['preferredGazetteerName']}';
      }
    }
  } catch (_) {/* tanpa nama laut */}
  return null;
}

/// Artikel Wikipedia di sekitar titik: desa, gunung, sungai, gedung.
Future<String> wiki(LatLng p) async {
  final j = await getJson('id.wikipedia.org', '/w/api.php', {
    'action': 'query', 'format': 'json', 'generator': 'geosearch',
    'ggscoord': '${p.latitude}|${p.longitude}', 'ggsradius': '10000',
    'ggslimit': '8', 'prop': 'extracts', 'exintro': '1',
    'explaintext': '1', 'exlimit': '8',
  });
  final Map pages = j['query']?['pages'] ?? {};
  if (pages.isEmpty) return 'Tidak ada artikel Wikipedia dalam 10 km.';
  final l = pages.values.toList()
    ..sort((a, b) => (a['index'] as num).compareTo(b['index'] as num));
  return l.map((e) => '■ ${e['title']}\n${e['extract'] ?? ''}').join('\n\n');
}
