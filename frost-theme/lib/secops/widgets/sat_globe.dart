import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Nama tema globe; warnanya ada di THEMES pada skrip di bawah (urutan sama).
const globeThemes = ['Frost', 'Matrix', 'Magma', 'Neon'];

/// Globe satelit online (MapLibre GL JS): citra bumi asli, nama kota, dan jalan,
/// dengan animasi pancaran sinyal di atasnya.
class SatGlobe extends StatefulWidget {
  final List<(double, double)> pins;
  final (double, double)? me;
  final int? selected;
  final double zoom;
  final int viewSeq;

  /// Indeks pada [globeThemes].
  final int theme;
  final bool drag, waves;
  final List<(double, double, double, double)> flows;
  final ValueChanged<int> onSelect;

  /// Nomor urut balasan ping dan apakah dibalas.
  final int pingSeq;
  final bool pingOk;
  /// Panel teks intel; dimatikan saat overlay Flutter tampil.
  final bool hudText;

  /// Dipanggil bila peta tidak bisa dimuat (offline / CDN diblokir).
  final VoidCallback onFail;

  const SatGlobe(
      {super.key,
      required this.pins,
      required this.me,
      required this.selected,
      required this.zoom,
      required this.viewSeq,
      required this.drag,
      required this.waves,
      required this.flows,
      required this.onSelect,
      required this.onFail,
      this.theme = 0,
      this.pingSeq = 0,
      this.pingOk = false,
      this.hudText = true});

  @override
  State<SatGlobe> createState() => _SatGlobeState();
}

class _SatGlobeState extends State<SatGlobe> {
  late final WebViewController _web;
  Timer? _timeout;
  bool _ready = false;
  String _sent = '';

  // Animasi dijeda saat aplikasi tersembunyi atau peta tergulir keluar layar.
  late final AppLifecycleListener _life;
  ScrollPosition? _scroll;
  double _screenH = 0;
  bool _hidden = false, _running = true;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onHide: () {
      _hidden = true;
      _syncRun();
    }, onShow: () {
      _hidden = false;
      _syncRun();
    });
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF01060D))
      ..addJavaScriptChannel('N', onMessageReceived: (m) {
        if (!mounted) return;
        if (m.message == 'ready') {
          _timeout?.cancel();
          _ready = true;
          _push();
          _running = true;
          _syncRun();
        } else if (m.message == 'fail') {
          _fail();
        } else if (m.message.startsWith('pin:')) {
          widget.onSelect(int.parse(m.message.substring(4)));
        }
      })
      ..loadHtmlString(_html, baseUrl: 'https://nordix.local/');
    _timeout = Timer(const Duration(seconds: 15), _fail);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screenH = MediaQuery.sizeOf(context).height;
    final next = Scrollable.maybeOf(context)?.position;
    if (next != _scroll) {
      _scroll?.removeListener(_syncRun);
      _scroll = next?..addListener(_syncRun);
    }
  }

  void _syncRun() {
    if (!_ready || !mounted) return;
    var run = !_hidden;
    final box = context.findRenderObject();
    if (run && box is RenderBox && box.attached && box.hasSize) {
      final top = box.localToGlobal(Offset.zero).dy;
      run = top < _screenH && top + box.size.height > 0;
    }
    if (run == _running) return;
    _running = run;
    _web.runJavaScript('setRun($run)');
  }

  void _fail() {
    _timeout?.cancel();
    if (mounted) widget.onFail();
  }

  void _push() {
    if (!_ready) return;
    final s = jsonEncode({
      'pins': [for (final p in widget.pins) [p.$2, p.$1]],
      'me': widget.me == null ? null : [widget.me!.$2, widget.me!.$1],
      'sel': widget.selected,
      'zoom': widget.zoom,
      'seq': widget.viewSeq,
      'drag': widget.drag,
      'waves': widget.waves,
      'theme': widget.theme,
      'ping': widget.pingSeq,
      'ok': widget.pingOk,
      'text': widget.hudText,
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
    _life.dispose();
    _scroll?.removeListener(_syncRun);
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
.pin{width:14px;height:14px;border-radius:50%;background:#fff;border:3px solid var(--sig,#35c8ff);box-sizing:border-box}
.me{width:14px;height:14px;border-radius:50%;background:#27e58a;border:2px solid #fff;box-sizing:border-box}
.hit{width:20px;height:20px}.hit i{display:block;width:100%;height:100%;border-radius:50%;border:2px solid var(--sig,#35c8ff);box-sizing:border-box;animation:h 1.6s ease-out forwards}
.hit.no i{border-color:#ff3b4e}
@keyframes h{to{transform:scale(8);opacity:0}}
#hud{position:fixed;inset:0;pointer-events:none;overflow:hidden;font:9px monospace;color:#8feaff}
.c{position:absolute;width:22px;height:22px;border:0 solid #27c4ff}
#ret{position:absolute;left:50%;top:50%;width:44px;height:44px;margin:-22px;border:1px solid #27c4ff66;border-radius:50%}
#ret:before,#ret:after{content:'';position:absolute;left:21px;top:-10px;width:1px;height:64px;background:#27c4ff44}
#ret:after{transform:rotate(90deg)}
#sweep{position:absolute;left:50%;top:50%;width:94vmin;height:94vmin;margin:-47vmin;border-radius:50%;border:1px solid #27c4ff26;background:conic-gradient(#27c4ff26,transparent 70deg,transparent);animation:r 7s linear infinite}
@keyframes r{to{transform:rotate(360deg)}}
#info{position:absolute;left:50%;bottom:6px;transform:translateX(-50%);white-space:pre;text-align:center;line-height:1.5;padding:4px 8px;background:#02080ecc;border:1px solid #27c4ff59}
#mode{position:fixed;right:8px;top:46%;min-width:52px;min-height:36px;font:bold 9px monospace;color:#8feaff;background:#02080ecc;border:1px solid #27c4ff80;z-index:10}
</style></head><body><canvas id="stars"></canvas><div id="m"></div><div id="hud"><div id="sweep"></div><div id="ret"></div>
<div class="c" style="left:4px;top:4px;border-width:2px 0 0 2px"></div><div class="c" style="right:4px;top:4px;border-width:2px 2px 0 0"></div>
<div class="c" style="left:4px;bottom:4px;border-width:0 0 2px 2px"></div><div class="c" style="right:4px;bottom:4px;border-width:0 2px 2px 0"></div>
<div id="info">MEMUAT…</div></div><button id="mode">SAT</button><script>
function stars(){const c=document.getElementById('stars'),w=c.width=innerWidth,h=c.height=innerHeight,x=c.getContext('2d');
 for(let i=0;i<w*h/900;i++){x.fillStyle='rgba(215,230,255,'+(.15+Math.random()*.75)+')';
  const r=Math.random()<.04?1.3:.6;x.beginPath();x.arc(Math.random()*w,Math.random()*h,r,0,7);x.fill()}}
stars();addEventListener('resize',stars);
if(!window.maplibregl){N.postMessage('fail')}else{
const esri=n=>({type:'raster',tileSize:256,maxzoom:18,attribution:'Tiles © Esri, Maxar, and others',
 tiles:['https://server.arcgisonline.com/ArcGIS/rest/services/'+n+'/MapServer/tile/{z}/{y}/{x}']});
const RAD=Math.PI/180,TAU=2*Math.PI;
// zoom saat seluruh bola muat di layar, dengan ruang untuk atmosfer
const base=()=>Math.log2(Math.max(64,Math.min(innerWidth,innerHeight))*.39*TAU/512);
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
const map=new maplibregl.Map({container:'m',center:[110,0],zoom:base(),attributionControl:{compact:true},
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
let S=null,pins=[],me=null,touched=0,lines=[];
const $=i=>document.getElementById(i);
const ll=(lat,lng)=>{const x=(lng%360+540)%360-180;return Math.abs(lat).toFixed(2)+(lat<0?'S':'N')+' '+Math.abs(x).toFixed(2)+(x<0?'W':'E')};
function hud(){if(!S)return;$('info').style.display=S.text?'':'none';
 const f=S.flows,c=map.getCenter(),src=new Set(f.map(x=>x[0]+','+x[1])).size;
 $('info').textContent=(f.length?'JALUR SERANGAN '+f.length+' · SUMBER '+src:'TIDAK ADA JALUR SERANGAN')+
  f.slice(0,2).map(x=>'\n'+ll(x[1],x[0])+' → '+ll(x[3],x[2])).join('')+
  '\n'+ll(c.lat,c.lng)+' · Z'+map.getZoom().toFixed(1)+' · '+new Date().toISOString().slice(11,19)+' UTC'}
const MODES=[['SAT',''],['TAKTIS','saturate(.2) brightness(.65) contrast(1.3)'],['MALAM','sepia(1) hue-rotate(60deg) saturate(2.5) brightness(.75)']];
let mode=0;
$('mode').onclick=()=>{mode=(mode+1)%MODES.length;$('mode').textContent=MODES[mode][0];map.getCanvas().style.filter=MODES[mode][1]};
function grid(){const L=[],line=(c,e)=>L.push({type:'Feature',properties:{e},geometry:{type:'LineString',coordinates:c}});
 for(let x=-180;x<180;x+=30)line(Array.from({length:33},(_,i)=>[x,i*5-80]),0);
 for(let y=-60;y<=60;y+=30)line(Array.from({length:73},(_,i)=>[i*5-180,y]),y===0?1:0);
 return{type:'FeatureCollection',features:L}}
const world=()=>base()+Math.log2(S?S.zoom:1);
// ---- animasi sinyal di atas bumi ----
// warna tema: [sinyal, inti]. Urutan sama dengan globeThemes di Dart.
const THEMES=[['#35c8ff','#eafcff'],['#12ff6e','#e0ffec'],['#ff5a24','#ffe2b0'],['#ff3df2','#5ffbff']];
// titik sejauh d radian dari p=[lng,lat] ke arah b
function dest(p,d,b){const a=p[1]*RAD,sa=Math.sin(a),ca=Math.cos(a),sd=Math.sin(d),cd=Math.cos(d),
 lat=Math.asin(sa*cd+ca*sd*Math.cos(b)),lng=p[0]*RAD+Math.atan2(Math.sin(b)*sd*ca,cd-sa*Math.sin(lat));
 return[lng/RAD,lat/RAD]}
// true bila titik berada di balik bumi
function hidden(p){const t=map.transform;
 if(t.isLocationOccluded)return t.isLocationOccluded(new maplibregl.LngLat(p[0],p[1]));
 const c=map.getCenter(),a=p[1]*RAD,b=c.lat*RAD;
 return Math.sin(a)*Math.sin(b)+Math.cos(a)*Math.cos(b)*Math.cos((p[0]-c.lng)*RAD)<.25}
// kanvas di dalam wadah peta, dibuat sebelum penanda sehingga penanda tetap di atas
const cv=document.createElement('canvas'),g=cv.getContext('2d');
cv.style.cssText='position:absolute;left:0;top:0;pointer-events:none';
map.getCanvasContainer().appendChild(cv);
let W=0,H=0,run=true,last=0,arcs=[];
window.setRun=v=>{run=v};
function fit(){const c=map.getContainer();if(c.clientWidth===W&&c.clientHeight===H)return;
 W=c.clientWidth;H=c.clientHeight;const d=Math.min(devicePixelRatio||1,1.5);
 cv.width=W*d;cv.height=H*d;cv.style.width=W+'px';cv.style.height=H+'px';g.setTransform(d,0,0,d,0,0)}
// pusat dan jari-jari bola di layar
function disc(){const c=map.getCenter(),o=map.project(c);let r=0;
 for(let a=30;a<=90;a+=2){const p=dest([c.lng,c.lat],a*RAD,Math.PI/2);if(hidden(p))break;
  const q=map.project(p);r=Math.max(r,Math.hypot(q.x-o.x,q.y-o.y))}
 return{x:o.x,y:o.y,r}}
const at=p=>hidden(p)?null:map.project(p);
// garis bercahaya; titik null (di balik bumi) memutus garis
function stroke(pts,col,w,al){g.strokeStyle=col;g.lineCap=g.lineJoin='round';
 for(const[m,a]of[[4,.22],[1,1]]){g.globalAlpha=al*a;g.lineWidth=w*m;g.beginPath();let pen=false;
  for(const q of pts){if(q){pen?g.lineTo(q.x,q.y):g.moveTo(q.x,q.y);pen=true}else pen=false}g.stroke()}
 g.globalAlpha=1}
function glow(q,r,col){const f=g.createRadialGradient(q.x,q.y,0,q.x,q.y,r);f.addColorStop(0,col);f.addColorStop(1,col+'00');
 g.fillStyle=f;g.beginPath();g.arc(q.x,q.y,r,0,TAU);g.fill()}
function dot(x,y,r,col){g.fillStyle=col;g.beginPath();g.arc(x,y,r,0,TAU);g.fill()}
// atmosfer berwarna, cincin instrumen, dan sapuan radar
function halo(o,col,t){let f=g.createRadialGradient(o.x,o.y,o.r*.93,o.x,o.y,o.r*1.2);
 f.addColorStop(0,col+'00');f.addColorStop(.28,col+'99');f.addColorStop(1,col+'00');
 g.fillStyle=f;g.beginPath();g.arc(o.x,o.y,o.r*1.2,0,TAU);g.arc(o.x,o.y,o.r*.93,0,TAU,true);g.fill();
 for(let i=0;i<72;i++){const a=i*Math.PI/36+t*.15,k=i%6?1.14:1.18;
  g.strokeStyle=col;g.globalAlpha=i%6?.3:.8;g.lineWidth=1;g.beginPath();
  g.moveTo(o.x+Math.cos(a)*o.r*1.11,o.y+Math.sin(a)*o.r*1.11);g.lineTo(o.x+Math.cos(a)*o.r*k,o.y+Math.sin(a)*o.r*k);g.stroke()}
 g.globalAlpha=1;
 if(g.createConicGradient){f=g.createConicGradient(t*1.6,o.x,o.y);
  f.addColorStop(0,col+'00');f.addColorStop(.82,col+'00');f.addColorStop(1,col+'66');
  g.fillStyle=f;g.beginPath();g.arc(o.x,o.y,o.r,0,TAU);g.fill()}}
// titik pancar: GPS asli (hijau), wilayah (warna tema), asal serangan dari server (merah)
function sources(th){const o=[],seen=new Set();
 if(S.me)o.push({p:S.me,c:'#27e58a',h:'#e5fff3',big:true});
 for(const p of S.pins)o.push({p,c:th[0],h:th[1]});
 for(const f of S.flows){const k=f[0]+','+f[1];if(seen.size<6&&!seen.has(k)){seen.add(k);o.push({p:[f[0],f[1]],c:'#ff3b4e',h:'#ffd0d5'})}}
 return o}
function waves(s,i,t,max){const n=s.big?4:3;
 for(let k=0;k<n;k++){const f=(t*.38+i*.13+k/n)%1,d=(.008+f*(s.big?1.5:1))*max,pts=[];
  for(let j=0;j<=36;j++)pts.push(at(dest(s.p,d,j*Math.PI/18)));
  stroke(pts,k%2?s.h:s.c,(s.big?3:2.1)*(1-f)+.5,1-f)}}
// tiang pancaran menjauhi pusat bumi; saat diperbesar tegak lurus ke atas
function beam(s,i,t,o,flat){const q=at(s.p);if(!q)return;
 const k=s.big?.42:.24,e=flat?{x:q.x,y:q.y-(s.big?64:36)}:{x:q.x+(q.x-o.x)*k,y:q.y+(q.y-o.y)*k-(s.big?22:12)};
 stroke([q,e],s.c,s.big?3.4:2,.85);stroke([q,e],s.h,.9,1);
 for(let j=0;j<3;j++){const f=(t*.9+j/3+i*.2)%1;g.globalAlpha=1-f;dot(q.x+(e.x-q.x)*f,q.y+(e.y-q.y)*f,s.big?3:2,s.h)}
 g.globalAlpha=1;glow(e,s.big?15:9,s.c);glow(q,(s.big?20:12)+3*Math.sin(t*5+i),s.c);dot(q.x,q.y,s.big?3.5:2.5,s.h)}
// komet dari asal serangan ke server, berkilat saat sampai
function comets(t,o,flat,th){arcs.forEach((a,i)=>{
 const pt=f=>{const x=f*48,j=Math.min(47,Math.floor(x)),u=x-j,A=a[j],B=a[j+1],q=at([A[0]+(B[0]-A[0])*u,A[1]+(B[1]-A[1])*u]);
  if(!q||flat)return q;const k=.28*Math.sin(Math.PI*f);return{x:q.x+(q.x-o.x)*k,y:q.y+(q.y-o.y)*k}};
 if(!S.waves){const all=[];for(let j=0;j<=48;j++)all.push(pt(j/48));stroke(all,th[0],.8,.45)}
 const head=((t*.32+i*.17)%1)*1.35,tail=[];
 for(let j=0;j<12;j++)tail.push(pt(Math.max(0,Math.min(1,head-.3+j*.3/11))));
 stroke(tail,th[0],2.4,.95);
 if(head<1){const q=tail[11];if(q){glow(q,11,th[1]);dot(q.x,q.y,2.2,'#ffffff')}}
 else{const h=at(a[48]);if(h){g.globalAlpha=Math.max(0,1-(head-1)/.35);glow(h,8+(head-1)*90,th[0]);g.globalAlpha=1}}})}
// 30 gambar per detik cukup dan hemat baterai
function frame(ms){requestAnimationFrame(frame);if(!run||!S||ms-last<32)return;last=ms;fit();
 const t=ms/1000,z=map.getZoom(),o=disc(),th=THEMES[S.theme]||THEMES[0],flat=z>=5;
 g.clearRect(0,0,W,H);g.globalCompositeOperation='source-over';
 if(z<3.5)halo(o,th[0],t);
 g.globalCompositeOperation='lighter';
 const src=sources(th),max=.26/2**Math.max(0,z-base());
 if(S.waves)src.forEach((s,i)=>waves(s,i,t,max));
 comets(t,o,flat,th);
 src.forEach((s,i)=>beam(s,i,t,o,flat));
 g.globalCompositeOperation='source-over'}
requestAnimationFrame(frame);
// busur lingkaran besar antara dua titik [lng,lat]
function arc(a,b){const R=Math.PI/180,v=p=>[Math.cos(p[1]*R)*Math.cos(p[0]*R),Math.cos(p[1]*R)*Math.sin(p[0]*R),Math.sin(p[1]*R)],
 u=v(a),w=v(b),o=[];let prev=a[0];
 for(let i=0;i<=48;i++){const f=i/48,m=u.map((x,k)=>x+(w[k]-x)*f),l=Math.hypot(...m)||1;
  let lng=Math.atan2(m[1],m[0])/R;while(lng-prev>180)lng-=360;while(prev-lng>180)lng+=360;prev=lng;
  o.push([lng,Math.asin(m[2]/l)/R])}return o}
window.setState=n=>{const o=S;S=n;
 document.documentElement.style.setProperty('--sig',(THEMES[n.theme]||THEMES[0])[0]);
 if(!pins.length)pins=n.pins.map((p,i)=>{if(i===0)return null;const d=el('pin');
  d.onclick=()=>N.postMessage('pin:'+i);return new maplibregl.Marker({element:d}).setLngLat(p).addTo(map)});
 const here=n.me||n.pins[0];
 // penanda lokasi saya hanya ada bila GPS asli terbaca; tidak ada posisi tebakan
 if(n.me){if(!me){const d=el('me');me=new maplibregl.Marker({element:d}).setLngLat(n.me).addTo(map)}
  me.setLngLat(n.me)}else if(me){me.remove();me=null}
 if(o&&n.me&&n.ping>o.ping){const d=el('hit'+(n.ok?'':' no'));d.innerHTML='<i></i>';
  const hit=new maplibregl.Marker({element:d}).setLngLat(n.me).addTo(map);setTimeout(()=>hit.remove(),1600)}
 arcs=n.flows.slice(0,20).map(f=>arc([f[0],f[1]],[f[2],f[3]]));
 const flowSource=map.getSource('flow');if(flowSource)flowSource.setData({type:'FeatureCollection',features:arcs.map(c=>({type:'Feature',properties:{},geometry:{type:'LineString',coordinates:c}}))});
 hud();
 if(n.sel!==null&&(!o||o.sel!==n.sel))map.flyTo({center:n.sel===0?here:n.pins[n.sel],zoom:n.sel===0&&n.me?14:5});
 else if(o&&o.sel!==null&&n.sel===null)map.flyTo({center:[110,0],zoom:world()});
 else if(o&&o.seq!==n.seq)map.easeTo(n.zoom===1?{center:[110,0],zoom:world()}:{zoom:world()});
};
let loaded=false;
map.on('load',()=>{loaded=true;
 map.addSource('flow',{type:'geojson',data:{type:'FeatureCollection',features:[]}});
 map.addLayer({id:'flow',type:'line',source:'flow',paint:{'line-color':'#ff6a2a','line-width':1.3,'line-opacity':.9}});
 map.addLayer({id:'glow',type:'line',source:'flow',paint:{'line-color':'#ff3b1f','line-width':6,'line-blur':5,'line-opacity':.5}},'flow');
 map.addSource('grid',{type:'geojson',data:grid()});
 map.addLayer({id:'grid',type:'line',source:'grid',paint:{'line-color':'#27c4ff','line-width':['case',['==',['get','e'],1],1.2,.5],'line-opacity':.28}},'glow');
 map.addSource('dot',{type:'geojson',data:{type:'FeatureCollection',features:[]}});
 map.addLayer({id:'dot',type:'circle',source:'dot',paint:{'circle-radius':3,'circle-color':'#fff','circle-stroke-color':'#ff6a2a','circle-stroke-width':2}});
 let t=0;setInterval(()=>{if(document.hidden||!S)return;t++;
  const source=map.getSource('dot');if(!source)return;
  source.setData({type:'FeatureCollection',features:arcs.map((c,i)=>({type:'Feature',properties:{},geometry:{type:'Point',coordinates:c[(t+i*7)%c.length]}}))})},100);
 setInterval(hud,1000);map.on('moveend',hud);
 N.postMessage('ready');
 // orbit pelan saat globe tidak disentuh
 setInterval(()=>{if(S&&!S.drag&&S.sel===null&&map.getZoom()<3&&!map.isMoving()&&Date.now()-touched>5000){
  const c=map.getCenter();map.easeTo({center:[c.lng+3,c.lat],duration:1000,easing:t=>t})}},1050);
});
// relief hanya saat cukup dekat agar HP tidak berat
let relief=false;
map.on('moveend',()=>{const on=map.getZoom()>=8;if(on===relief||!loaded)return;relief=on;
 map.setTerrain(on?{source:'dem',exaggeration:1.4}:null);
 if(on&&map.getPitch()<30)map.easeTo({pitch:60,duration:900});
 else if(!on&&map.getPitch()>0)map.easeTo({pitch:0,duration:600})});
// garis siang-malam mengikuti jam
setInterval(()=>{const n=map.getSource('night');if(n)n.setTiles(['night://{z}/{y}/{x}?t='+Date.now()])},600000);
map.on('touchstart',()=>touched=Date.now());
}
</script></body></html>
''';
