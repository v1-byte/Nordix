import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../state/rekam.dart';
import '../state/signal.dart';

/// Globe satelit online (MapLibre GL JS): citra bumi asli, nama kota, dan jalan.
class SatGlobe extends StatefulWidget {
  final List<(double, double)> pins;
  final (double, double)? me;
  final int? selected;
  final Sinyal? sinyal;
  final Rekaman? jejak;
  final double zoom;
  final int viewSeq;
  final bool drag, waves;
  final List<(double, double, double, double)> flows;
  final ValueChanged<int> onSelect;

  /// Nomor urut balasan ping dan apakah dibalas.
  final int pingSeq;
  final bool pingOk;

  /// Dipanggil bila peta tidak bisa dimuat (offline / CDN diblokir).
  final VoidCallback onFail;

  const SatGlobe(
      {super.key,
      required this.pins,
      required this.me,
      required this.selected,
      this.sinyal,
      this.jejak,
      required this.zoom,
      required this.viewSeq,
      required this.drag,
      required this.waves,
      required this.flows,
      required this.onSelect,
      required this.onFail,
      this.pingSeq = 0,
      this.pingOk = false});

  @override
  State<SatGlobe> createState() => _SatGlobeState();
}

class _SatGlobeState extends State<SatGlobe> {
  late final WebViewController _web;
  Timer? _timeout;
  bool _ready = false;
  String _sent = '';

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF01060D))
      ..addJavaScriptChannel('N', onMessageReceived: (m) {
        if (!mounted) return;
        if (m.message == 'ready') {
          _timeout?.cancel();
          _ready = true;
          _push();
        } else if (m.message == 'fail') {
          _fail();
        } else if (m.message.startsWith('pin:')) {
          widget.onSelect(int.parse(m.message.substring(4)));
        }
      })
      ..loadHtmlString(_html, baseUrl: 'https://nordix.local/');
    _timeout = Timer(const Duration(seconds: 15), _fail);
  }

  void _fail() {
    _timeout?.cancel();
    if (mounted) widget.onFail();
  }

  void _push() {
    if (!_ready) return;
    final g = widget.sinyal;
    final j = widget.jejak;
    // Warna titik mengikuti mutu: 0 sangat kuat ... 3 sangat lemah.
    const mutu = ['SANGAT KUAT', 'BAGUS', 'LEMAH', 'SANGAT LEMAH'];
    final s = jsonEncode({
      'trk': [
        if (j != null)
          for (final t in j.titik) [t.lon, t.lat, mutu.indexOf(mutuSinyal(t.dbm, wifi: j.wifi))]
      ],
      'sig': g?.saya == null
          ? null
          : {
              'n': g!.seq,
              'me': [g.saya!.lon, g.saya!.lat],
              'tw': g.menara == null ? null : [g.menara!.titik.lon, g.menara!.titik.lat],
              'brg': g.arah,
              'acc': g.akurasi,
            },
      'pins': [for (final p in widget.pins) [p.$2, p.$1]],
      'me': widget.me == null ? null : [widget.me!.$2, widget.me!.$1],
      'sel': widget.selected,
      'zoom': widget.zoom,
      'seq': widget.viewSeq,
      'drag': widget.drag,
      'waves': widget.waves,
      'ping': widget.pingSeq,
      'ok': widget.pingOk,
      'flows': [
        for (final f in widget.flows.take(40)) [f.$2, f.$1, f.$4, f.$3]
      ],
    });
    if (s == _sent) return;
    _sent = s;
    _web.runJavaScript('setState($s)');
  }

  @override
  void didUpdateWidget(SatGlobe old) {
    super.didUpdateWidget(old);
    _push();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(
        controller: _web,
        // Geser aktif: semua sentuhan untuk globe. Mati: halaman tetap bisa digulir.
        gestureRecognizers: widget.drag
            ? {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())}
            : const {},
      );
}

const _html = r'''
<!DOCTYPE html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/maplibre-gl@5.6.0/dist/maplibre-gl.css">
<script src="https://cdn.jsdelivr.net/npm/maplibre-gl@5.6.0/dist/maplibre-gl.js"></script>
<style>
html,body{margin:0;height:100%;background:#01040a}
#stars,#m{position:fixed;inset:0;width:100%;height:100%}
.pin{width:14px;height:14px;border-radius:50%;background:#fff;border:3px solid #27c4ff;box-sizing:border-box}
.me{width:14px;height:14px;--c:#ff9500}
.me.gps{--c:#27e58a}
.tower{width:18px;height:18px;background:#b46bff;border:2px solid #fff;box-sizing:border-box;transform-origin:center;border-radius:4px}
.mine{width:16px;height:16px;border-radius:50%;background:#27e58a;border:3px solid #fff;box-sizing:border-box}
.src{width:10px;height:10px}
.src i{position:absolute;inset:0;border-radius:50%;border:2px solid #ff4d4d;animation:p 1.8s linear infinite}
.src i+i{animation-delay:.9s}
.src b{position:absolute;inset:0;border-radius:50%;background:#ff4d4d;border:1px solid #fff;box-sizing:border-box}
.me i{position:absolute;inset:0;border-radius:50%;border:2px solid var(--c);animation:p 1.8s linear infinite}
.me i:nth-child(2){animation-delay:.6s}.me i:nth-child(3){animation-delay:1.2s}
.me b{position:absolute;inset:0;border-radius:50%;background:var(--c);border:2px solid #fff;box-sizing:border-box}
.hit{width:20px;height:20px}.hit i{display:block;width:100%;height:100%;border-radius:50%;border:2px solid #27c4ff;box-sizing:border-box;animation:h 1.6s ease-out forwards}
.hit.no i{border-color:#ff3b4e}
@keyframes h{to{transform:scale(8);opacity:0}}
@keyframes p{from{transform:scale(1);opacity:1}to{transform:scale(4);opacity:0}}
</style></head><body><canvas id="stars"></canvas><div id="m"></div><script>
function stars(){const c=document.getElementById('stars'),w=c.width=innerWidth,h=c.height=innerHeight,x=c.getContext('2d');
 for(let i=0;i<w*h/900;i++){x.fillStyle='rgba(215,230,255,'+(.15+Math.random()*.75)+')';
  const r=Math.random()<.04?1.3:.6;x.beginPath();x.arc(Math.random()*w,Math.random()*h,r,0,7);x.fill()}}
stars();addEventListener('resize',stars);
if(!window.maplibregl){N.postMessage('fail')}else{
const esri=n=>({type:'raster',tileSize:256,maxzoom:18,attribution:'Tiles © Esri, Maxar, and others',
 tiles:['https://server.arcgisonline.com/ArcGIS/rest/services/'+n+'/MapServer/tile/{z}/{y}/{x}']});
const RAD=Math.PI/180;
// titik bumi tempat matahari tepat di atas kepala
function sun(){const d=Date.now()/86400000+2440587.5-2451545,g=(357.529+.98560028*d)*RAD,
 L=(280.459+.98564736*d+1.915*Math.sin(g)+.02*Math.sin(2*g))*RAD,e=23.439*RAD,
 ra=Math.atan2(Math.cos(e)*Math.sin(L),Math.cos(L))/RAD,gmst=280.46061837+360.98564736629*d;
 return{dec:Math.asin(Math.sin(e)*Math.sin(L)),lng:((ra-gmst)%360+540)%360-180}}
// lampu kota NASA, hanya tampak di sisi malam
maplibregl.addProtocol('night',async(req,abort)=>{
 const[z,y,x]=req.url.slice(8).split('?')[0].split('/').map(Number);
 const res=await fetch('https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Black_Marble/default/2016-01-01/GoogleMapsCompatible_Level8/'+z+'/'+y+'/'+x+'.png',{signal:abort.signal});
 if(!res.ok)throw new Error('night '+res.status);
 const img=await createImageBitmap(await res.blob()),c=document.createElement('canvas');c.width=c.height=256;
 const k=c.getContext('2d');k.drawImage(img,0,0,256,256);
 const px=k.getImageData(0,0,256,256),s=sun(),n=2**z,cosH=[];
 for(let i=0;i<256;i++)cosH.push(Math.cos(((x+(i+.5)/256)/n*360-180-s.lng)*RAD));
 for(let j=0;j<256;j++){const lat=Math.atan(Math.sinh(Math.PI*(1-2*(y+(j+.5)/256)/n))),
  a=Math.sin(lat)*Math.sin(s.dec),b=Math.cos(lat)*Math.cos(s.dec);
  for(let i=0;i<256;i++){const night=Math.min(1,Math.max(0,(.08-(a+b*cosH[i]))/.2));px.data[(j*256+i)*4+3]=235*night}}
 k.putImageData(px,0,0);
 const blob=await new Promise(r=>c.toBlob(r));return{data:await blob.arrayBuffer()}});
const map=new maplibregl.Map({container:'m',center:[110,0],zoom:1.3,attributionControl:{compact:true},
 style:{version:8,projection:{type:'globe'},
  sources:{sat:esri('World_Imagery'),
   night:{type:'raster',tileSize:256,maxzoom:8,tiles:['night://{z}/{y}/{x}'],attribution:'NASA GIBS'},
   dem:{type:'raster-dem',tileSize:256,maxzoom:14,encoding:'terrarium',attribution:'Terrain Tiles',
    tiles:['https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png']},road:esri('Reference/World_Transportation'),
   name:esri('Reference/World_Boundaries_and_Places')},
  layers:[{id:'sat',type:'raster',source:'sat'},
   {id:'night',type:'raster',source:'night',paint:{'raster-opacity':['interpolate',['linear'],['zoom'],5,1,8,0]}},{id:'road',type:'raster',source:'road',minzoom:8},
   {id:'name',type:'raster',source:'name'}],
  sky:{'atmosphere-blend':['interpolate',['linear'],['zoom'],0,1,5,1,7,0]}}});
const el=c=>{const d=document.createElement('div');d.className=c;return d};
let S=null,pins=[],me=null,srcs=[],srcKey='',touched=0;
const world=()=>1.3+Math.log2(S?S.zoom:1);
// busur lingkaran besar antara dua titik [lng,lat]
function arc(a,b){const R=Math.PI/180,v=p=>[Math.cos(p[1]*R)*Math.cos(p[0]*R),Math.cos(p[1]*R)*Math.sin(p[0]*R),Math.sin(p[1]*R)],
 u=v(a),w=v(b),o=[];let prev=a[0];
 for(let i=0;i<=48;i++){const f=i/48,m=u.map((x,k)=>x+(w[k]-x)*f),l=Math.hypot(...m)||1;
  let lng=Math.atan2(m[1],m[0])/R;while(lng-prev>180)lng-=360;while(prev-lng>180)lng+=360;prev=lng;
  o.push([lng,Math.asin(m[2]/l)/R])}return o}
// penanda & auto zoom hasil perintah "sinyal"
let sigMarks=[],sigN=null;
// titik sejauh d meter ke arah brg derajat dari p=[lng,lat]
function geser(p,d,brg){const a=d/6371000,b=brg*RAD,la=p[1]*RAD,
 la2=Math.asin(Math.sin(la)*Math.cos(a)+Math.cos(la)*Math.sin(a)*Math.cos(b)),
 lo2=p[0]*RAD+Math.atan2(Math.sin(b)*Math.sin(a)*Math.cos(la),Math.cos(a)-Math.sin(la)*Math.sin(la2));
 return[lo2/RAD,la2/RAD]}
function sinyal(g){const k=g?g.n:null;if(k===sigN)return false;sigN=k;
 sigMarks.forEach(m=>m.remove());sigMarks=[];const f=[];
 const garis=(c,t)=>f.push({type:'Feature',properties:{t},geometry:{type:'LineString',coordinates:c}});
 if(g){const mark=(c,p)=>sigMarks.push(new maplibregl.Marker({element:el(c)}).setLngLat(p).addTo(map));
  mark('mine',g.me);const b=new maplibregl.LngLatBounds(g.me,g.me);
  if(g.acc){const c=[];for(let i=0;i<=360;i+=10)c.push(geser(g.me,g.acc,i));garis(c,'acc')}
  if(g.tw){mark('tower',g.tw);garis([g.me,g.tw],'tw');b.extend(g.tw)}
  if(g.brg!==null){const u=geser(g.me,500,g.brg);garis([g.me,u],'brg');b.extend(u)}
  touched=Date.now();
  if(g.tw||g.brg!==null)map.fitBounds(b,{padding:{top:50,bottom:110,left:60,right:60},maxZoom:17,duration:2000});
  else map.flyTo({center:g.me,zoom:16,duration:2000})}
 map.getSource('sig').setData({type:'FeatureCollection',features:f});return !!g}
// titik rekaman sinyal, diwarnai menurut kuatnya
let trkN=0;
function jejak(t){if(t.length===trkN)return;const awal=trkN===0;trkN=t.length;
 map.getSource('trk').setData({type:'FeatureCollection',features:t.map(p=>({type:'Feature',properties:{q:p[2]},geometry:{type:'Point',coordinates:[p[0],p[1]]}}))});
 if(t.length&&(awal||t.length%5===0)){const b=new maplibregl.LngLatBounds(t[0],t[0]);t.forEach(p=>b.extend([p[0],p[1]]));
  touched=Date.now();map.fitBounds(b,{padding:60,maxZoom:18,duration:1500})}}
window.setState=n=>{const o=S;S=n;jejak(n.trk);
 if(!pins.length)pins=n.pins.map((p,i)=>{if(i===0)return null;const d=el('pin');
  d.onclick=()=>N.postMessage('pin:'+i);return new maplibregl.Marker({element:d}).setLngLat(p).addTo(map)});
 const here=n.me||n.pins[0];
 // penanda lokasi saya hanya ada bila GPS asli terbaca; tidak ada posisi tebakan
 if(n.me){if(!me){const d=el('me gps');d.innerHTML='<i></i><i></i><i></i><b></b>';me=new maplibregl.Marker({element:d}).setLngLat(n.me).addTo(map)}
  me.setLngLat(n.me)}else if(me){me.remove();me=null}
 if(o&&n.me&&n.ping>o.ping){const d=el('hit'+(n.ok?'':' no'));d.innerHTML='<i></i>';
  const hit=new maplibregl.Marker({element:d}).setLngLat(n.me).addTo(map);setTimeout(()=>hit.remove(),1600)}
 // titik pancar di lokasi asal serangan (hanya data server)
 const key=[...new Set(n.flows.map(f=>f[0]+','+f[1]))].join(';');
 if(key!==srcKey){srcKey=key;srcs.forEach(m=>m.remove());
  srcs=(key?key.split(';'):[]).map(k=>{const d=el('src');d.innerHTML='<i></i><i></i><b></b>';
   return new maplibregl.Marker({element:d}).setLngLat(k.split(',').map(Number)).addTo(map)})}
 const lines=n.flows.map(f=>arc([f[0],f[1]],[f[2],f[3]]));
 map.getSource('flow').setData({type:'FeatureCollection',features:lines.map(c=>({type:'Feature',properties:{},geometry:{type:'LineString',coordinates:c}}))});
 map.setLayoutProperty('flow','visibility',n.waves?'none':'visible');
 if(sinyal(n.sig))return;
 if(o&&o.trk.length!==n.trk.length)return;
 if(n.sel!==null&&(!o||o.sel!==n.sel))map.flyTo({center:n.sel===0?here:n.pins[n.sel],zoom:n.sel===0&&n.me?14:5});
 else if(o&&o.sel!==null&&n.sel===null)map.flyTo({center:[110,0],zoom:world()});
 else if(o&&o.seq!==n.seq)map.easeTo(n.zoom===1?{center:[110,0],zoom:world()}:{zoom:world()});
};
map.on('load',()=>{map.addSource('flow',{type:'geojson',data:{type:'FeatureCollection',features:[]}});
 map.addLayer({id:'flow',type:'line',source:'flow',paint:{'line-color':'#ff9500','line-width':1.2,'line-opacity':.8,'line-dasharray':[2,2]}});
 map.addSource('sig',{type:'geojson',data:{type:'FeatureCollection',features:[]}});
 map.addLayer({id:'sig',type:'line',source:'sig',paint:{'line-width':2.5,
  'line-color':['match',['get','t'],'tw','#b46bff','brg','#ffe14d','#27e58a']}});
 map.addSource('trk',{type:'geojson',data:{type:'FeatureCollection',features:[]}});
 map.addLayer({id:'trk',type:'circle',source:'trk',paint:{'circle-radius':6,'circle-stroke-width':1,'circle-stroke-color':'#fff',
  'circle-color':['match',['get','q'],0,'#27e58a',1,'#ffe14d',2,'#ff9500','#ff3b4e']}});
 N.postMessage('ready');
 // orbit pelan saat globe tidak disentuh
 setInterval(()=>{if(S&&!S.drag&&!S.sig&&!S.trk.length&&S.sel===null&&map.getZoom()<3&&!map.isMoving()&&Date.now()-touched>5000){
  const c=map.getCenter();map.easeTo({center:[c.lng+3,c.lat],duration:1000,easing:t=>t})}},1050);
});
// relief hanya saat cukup dekat agar HP tidak berat
let relief=false;
map.on('moveend',()=>{const on=map.getZoom()>=8;if(on===relief||!map.getSource('flow'))return;relief=on;
 map.setTerrain(on?{source:'dem',exaggeration:1.4}:null);
 if(on&&map.getPitch()<30)map.easeTo({pitch:60,duration:900});
 else if(!on&&map.getPitch()>0)map.easeTo({pitch:0,duration:600})});
// garis siang-malam mengikuti jam
setInterval(()=>{const n=map.getSource('night');if(n)n.setTiles(['night://{z}/{y}/{x}?t='+Date.now()])},600000);
map.on('touchstart',()=>touched=Date.now());
}
</script></body></html>
''';
