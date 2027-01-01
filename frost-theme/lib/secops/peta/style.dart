import 'dart:convert';

/// Gaya neon intelijen di atas data vektor OpenStreetMap (OpenFreeMap).
Map<String, dynamic> _l(String id, String type, String src,
        Map<String, dynamic> paint,
        {List? filter, Map<String, dynamic>? layout, double? min}) =>
    {
      'id': id, 'type': type, 'source': 'o', 'source-layer': src, 'paint': paint,
      if (filter != null) 'filter': filter,
      if (layout != null) 'layout': layout,
      if (min != null) 'minzoom': min,
    };

Map<String, dynamic> _text(String id, String src, String color, double size,
        {List? filter, double? min, bool line = false}) =>
    _l(id, 'symbol', src,
        {'text-color': color, 'text-halo-color': '#050b18', 'text-halo-width': 1.5},
        filter: filter, min: min, layout: {
      'text-field': ['coalesce', ['get', 'name:id'], ['get', 'name']],
      'text-font': ['Noto Sans Regular'],
      'text-size': size,
      if (line) 'symbol-placement': 'line',
    });

List _cls(List<String> v) => ['match', ['get', 'class'], v, true, false];

// Garis hiasan dari London ke kota lain, bukan data jaringan nyata.
const _hubs = [
  [-74.0, 40.71], [-46.63, -23.55], [3.38, 6.52], [55.27, 25.2],
  [119.43, -5.14], [139.69, 35.68], [151.21, -33.87],
];
List _arc(List<double> b) => [
      for (var i = 0; i <= 32; i++)
        [
          -0.13 + (b[0] + 0.13) * i / 32,
          51.51 + (b[1] - 51.51) * i / 32 + 72 * (i / 32) * (1 - i / 32),
        ]
    ];

final String intelStyle = jsonEncode({
  'version': 8,
  'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
  'sources': {
    'o': {'type': 'vector', 'url': 'https://tiles.openfreemap.org/planet'},
    'dem': {
      'type': 'raster-dem', 'encoding': 'terrarium', 'tileSize': 256,
      'maxzoom': 14,
      'tiles': [
        'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'
      ],
    },
    'sat': {
      'type': 'raster', 'tileSize': 256, 'maxzoom': 18,
      'tiles': [
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
      ],
    },
    'net': {
      'type': 'geojson',
      'data': {
        'type': 'FeatureCollection',
        'features': [
          for (final h in _hubs)
            {
              'type': 'Feature',
              'properties': {},
              'geometry': {'type': 'LineString', 'coordinates': _arc(h)},
            }
        ],
      },
    },
  },
  'layers': [
    {'id': 'bg', 'type': 'background', 'paint': {'background-color': '#0c1c33'}},
    _l('wood', 'fill', 'landcover', {'fill-color': '#0f4a45', 'fill-opacity': .7},
        filter: _cls(['wood'])),
    _l('landuse', 'fill', 'landuse', {
      'fill-color': ['match', ['get', 'class'], 'residential', '#112443',
        'industrial', '#241f3d', 'commercial', '#2a1e36', 'cemetery', '#14302f',
        'school', '#1a2a48', 'hospital', '#3a1e30', '#0f2038']
    }),
    _l('green', 'fill', 'landcover', {
      'fill-color': ['match', ['get', 'class'], 'grass', '#12463b', 'farmland',
        '#1d3b2e', 'wetland', '#0e3a4a', 'sand', '#3a3526', 'ice', '#9fd8ee',
        '#102a3a'],
      'fill-opacity': .6
    }, filter: ['!=', ['get', 'class'], 'wood']),
    {
      'id': 'hill', 'type': 'hillshade', 'source': 'dem',
      'paint': {
        'hillshade-shadow-color': '#000610',
        'hillshade-highlight-color': '#2a5b7a',
        'hillshade-exaggeration': .5,
      },
    },
    _l('water', 'fill', 'water', {'fill-color': '#050b18'}),
    _l('coast', 'line', 'water', {'line-color': '#39d5ff', 'line-width': 1}),
    _l('river', 'line', 'waterway', {'line-color': '#1f7fb5', 'line-width': 1.2}),
    {
      'id': 'sat', 'type': 'raster', 'source': 'sat',
    },
    _l('road', 'line', 'transportation', {
      'line-color': '#3b7ea8',
      'line-width': ['interpolate', ['linear'], ['zoom'], 11, .4, 18, 5]
    }, min: 11),
    _l('major', 'line', 'transportation', {
      'line-color': '#ff5470',
      'line-width': ['interpolate', ['linear'], ['zoom'], 5, .5, 18, 8]
    }, filter: _cls(['motorway', 'trunk', 'primary'])),
    _l('path', 'line', 'transportation',
        {'line-color': '#ffd27f', 'line-width': 1, 'line-dasharray': [2, 2]},
        filter: _cls(['path', 'track']), min: 14),
    _l('rail', 'line', 'transportation',
        {'line-color': '#c9a6ff', 'line-width': 1.5, 'line-dasharray': [4, 2]},
        filter: _cls(['rail', 'transit'])),
    _l('park', 'line', 'park',
        {'line-color': '#2fd18b', 'line-width': 1, 'line-dasharray': [3, 2]}),
    _l('border', 'line', 'boundary', {'line-color': '#ff6b8b', 'line-width': 1},
        filter: ['<=', ['get', 'admin_level'], 4]),
    {
      'id': 'arcs', 'type': 'line', 'source': 'net', 'maxzoom': 5,
      'paint': {'line-color': '#ff5470', 'line-width': 1, 'line-opacity': .6},
    },
    _l('b3d', 'fill-extrusion', 'building', {
      'fill-extrusion-color': ['interpolate', ['linear'],
        ['coalesce', ['get', 'render_height'], 5],
        5, '#7fbfff', 30, '#a9d8ff', 80, '#ffb36b', 200, '#ff5470'],
      'fill-extrusion-base': ['coalesce', ['get', 'render_min_height'], 0],
      'fill-extrusion-opacity': .65,
      'fill-extrusion-height': ['coalesce', ['get', 'render_height'], 6],
    }, min: 14),
    _text('roadname', 'transportation_name', '#bfe9ff', 11, min: 13, line: true),
    _text('watername', 'water_name', '#4fc3f7', 11),
    _text('rivername', 'waterway', '#4fc3f7', 11, min: 12, line: true),
    _text('peak', 'mountain_peak', '#ffd27f', 11, min: 9)
      ..['layout']['text-field'] = [
        'concat', ['coalesce', ['get', 'name'], 'Puncak'], '\n',
        ['to-string', ['get', 'ele']], ' m'
      ],
    _text('bheight', 'building', '#ffd27f', 10, min: 16, filter: [
      'all', ['has', 'render_height'], ['!=', ['get', 'render_height'], 5]
    ])
      ..['layout']['text-field'] = [
        'concat', '±', ['to-string', ['get', 'render_height']], ' m'
      ],
    _text('poi', 'poi', '#ffb36b', 10, min: 15),
    _text('house', 'housenumber', '#7f9bb8', 9, min: 17)
      ..['layout']['text-field'] = ['get', 'housenumber'],
    _text('village', 'place', '#cfe8ff', 11,
        filter: _cls(['village', 'hamlet', 'suburb', 'neighbourhood']), min: 10),
    _text('city', 'place', '#ffffff', 14, filter: _cls(['city', 'town']), min: 4),
    _text('state', 'place', '#ff9db0', 12,
        filter: _cls(['state', 'province']), min: 4),
    _text('country', 'place', '#7ee8ff', 15, filter: _cls(['country'])),
  ],
});
