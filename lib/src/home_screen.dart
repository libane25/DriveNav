import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'car_image.dart';

class Place{final String name,detail;final double lat,lon;const Place(this.name,this.detail,this.lat,this.lon);
Map<String,dynamic> toJson()=>{'n':name,'d':detail,'a':lat,'o':lon};
factory Place.fromJson(Map<String,dynamic>j)=>Place(j['n'],j['d']??'',(j['a']as num).toDouble(),(j['o']as num).toDouble());}
class RouteOpt{final List<LatLng>points;final List<Map<String,dynamic>>steps;final double dist,dur;final String via;RouteOpt(this.points,this.steps,this.dist,this.dur,[this.via='']);}

class HomeScreen extends StatefulWidget{const HomeScreen({super.key});@override State<HomeScreen>createState()=>_S();}
class _S extends State<HomeScreen> with WidgetsBindingObserver{
MapLibreMapController?_map;StreamSubscription<Position>?_gps;Position?_pos;bool _loaded=false,_busy=false,_nav=false,_voice=true,_miles=false;
String _themeMode='auto',_lang='sv',_followMode='tilted',_status='GPS…',_instr='';int _styleKey=0;double? _dLat,_dLon,_dHead,_tLat,_tLon,_tHead;Timer?_smooth,_styleTimer;Symbol?_car;bool _carReady=false;
Place?_dest;List<Place>_stops=[];String _mode='car';bool _addingStop=false;List<RouteOpt>_routes=[];int _sel=0,_stepIdx=0;List<Place>_recents=[],_favs=[];List<Place>_results=[];
final _search=TextEditingController();Timer?_deb;final _tts=FlutterTts();DateTime _lastReroute=DateTime(2000),_lastUi=DateTime(2000);String _lastSpoken='',_offline='';bool _downloading=false,_searching=false,_centered=false;int _searchSeq=0;final _catCache=<String,(DateTime,double,double,List<Place>)>{};final _addrCache=<String,(DateTime,List<Place>)>{};Circle?_userDot;Fill?_cone;IconData _resultIcon=Icons.place;String _homeTab='explore';bool _gpsReady=false;
bool get _sv=>_lang=='sv';String get _photonLang=>_sv?'en':_lang; // Photon rejects lang=sv (HTTP 400)
String _t(String sv,String en)=>_sv?sv:en;
bool get _night=>_themeMode=='night'||(_themeMode=='auto'&&(DateTime.now().hour<7||DateTime.now().hour>=19));
String get _style=>_night?'https://tiles.openfreemap.org/styles/dark':'https://tiles.openfreemap.org/styles/liberty';
@override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);_load();_startGps();_armStyleTimer();_smooth=Timer.periodic(const Duration(milliseconds:80),(_)=>_smoothTick());}
void _armStyleTimer(){_styleTimer?.cancel();_styleTimer=Timer(const Duration(seconds:6),(){if(mounted&&!_loaded)setState(()=>_styleKey++);});}
@override void didChangeAppLifecycleState(AppLifecycleState st){if(st==AppLifecycleState.paused||st==AppLifecycleState.inactive){_gps?.pause();}else if(st==AppLifecycleState.resumed){_gps?.resume();}}
@override void dispose(){WidgetsBinding.instance.removeObserver(this);_gps?.cancel();_deb?.cancel();_smooth?.cancel();_styleTimer?.cancel();_tts.stop();super.dispose();}
Future<void>_load()async{final p=await SharedPreferences.getInstance();
_recents=(p.getStringList('recents')??[]).map((e)=>Place.fromJson(jsonDecode(e))).toList();
_favs=(p.getStringList('favs')??[]).map((e)=>Place.fromJson(jsonDecode(e))).toList();
_voice=p.getBool('voice')??true;_miles=p.getBool('miles')??false;_themeMode=p.getString('themeMode')??'auto';_lang=p.getString('lang')??'sv';_tts.setLanguage(_sv?'sv-SE':'en-US');if(mounted)setState((){});}
Future<void>_save()async{final p=await SharedPreferences.getInstance();
await p.setStringList('recents',_recents.map((e)=>jsonEncode(e.toJson())).toList());
await p.setStringList('favs',_favs.map((e)=>jsonEncode(e.toJson())).toList());
await p.setBool('voice',_voice);await p.setBool('miles',_miles);await p.setString('themeMode',_themeMode);await p.setString('lang',_lang);}
Future<void>_startGps()async{try{
if(!await Geolocator.isLocationServiceEnabled()){setState(()=>_status=_t('Slå på plats','Turn on location'));return;}
var perm=await Geolocator.checkPermission();if(perm==LocationPermission.denied)perm=await Geolocator.requestPermission();
if(perm==LocationPermission.denied||perm==LocationPermission.deniedForever){setState(()=>_status=_t('Platsbehörighet krävs','Location permission required'));return;}
final last=await Geolocator.getLastKnownPosition();if(last!=null&&mounted)setState(()=>_pos=last);
_gps=Geolocator.getPositionStream(locationSettings:const LocationSettings(accuracy:LocationAccuracy.bestForNavigation,distanceFilter:0)).listen((p){
if(!mounted)return;_pos=p;_setTarget(p);if(!_nav)_updateDot(p);if(!_centered&&_loaded){_centered=true;_recenter();}final now=DateTime.now();if(now.difference(_lastUi).inMilliseconds>900||!_gpsReady){_lastUi=now;setState((){_gpsReady=true;_status=_t('GPS redo','GPS ready');});}
if(_nav)_navTick(p);});
}catch(e){if(mounted)setState(()=>_status=_t('GPS-fel','GPS error'));}}
Future<void>_updateDot(Position p)async{final map=_map;if(map==null||!_loaded)return;
try{if(p.heading>=0){final h=p.heading*pi/180,cl=cos(p.latitude*pi/180),len=0.0006;
LatLng pt(double a)=>LatLng(p.latitude+cos(a)*len,p.longitude+sin(a)*len/cl);
final fo=FillOptions(geometry:[[LatLng(p.latitude,p.longitude),pt(h-0.45),pt(h+0.45)]],fillColor:'#0A84FF',fillOpacity:0.28);
if(_cone==null)_cone=await map.addFill(fo);else await map.updateFill(_cone!,fo);}}catch(_){_cone=null;}
final opt=CircleOptions(geometry:LatLng(p.latitude,p.longitude),circleRadius:9,circleColor:'#0A84FF',circleStrokeColor:'#FFFFFF',circleStrokeWidth:3);
try{if(_userDot==null)_userDot=await map.addCircle(opt);else await map.updateCircle(_userDot!,opt);}catch(_){_userDot=null;}}
void _setTarget(Position p){double la=p.latitude,lo=p.longitude;double? hd=p.heading>=0?p.heading:null;
if(_nav&&_routes.isNotEmpty){final pts=_routes[_sel].points;double best=1e18;LatLng? bp;double? bh;
for(int i=0;i<pts.length-1;i++){final a=pts[i],b=pts[i+1];final dx=b.longitude-a.longitude,dy=b.latitude-a.latitude;final len2=dx*dx+dy*dy;
double t=len2==0?0:((lo-a.longitude)*dx+(la-a.latitude)*dy)/len2;t=t.clamp(0,1);
final q=LatLng(a.latitude+dy*t,a.longitude+dx*t);final d=Geolocator.distanceBetween(la,lo,q.latitude,q.longitude);
if(d<best){best=d;bp=q;bh=(atan2(dx,dy)*180/pi+360)%360;}}
if(bp!=null&&best<60){la=bp.latitude;lo=bp.longitude;if(p.speed>2&&bh!=null)hd=bh;}}
_tLat=la;_tLon=lo;if(hd!=null)_tHead=hd;_dLat??=la;_dLon??=lo;_dHead??=_tHead??0;}
double _angLerp(double a,double b,double t){double d=(b-a+540)%360-180;return (a+d*t+360)%360;}
void _smoothTick(){if(!mounted||!_loaded||_tLat==null)return;
_dLat=_dLat!+(_tLat!-_dLat!)*0.30;_dLon=_dLon!+(_tLon!-_dLon!)*0.30;
if(_tHead!=null)_dHead=_angLerp(_dHead??_tHead!,_tHead!,0.25);
if(_nav){_updateCar();if(_followMode!='overview')_followCam();}}
Future<void>_updateCar()async{final map=_map;if(map==null||!_loaded||!_carReady||_dLat==null)return;
final opt=SymbolOptions(geometry:LatLng(_dLat!,_dLon!),iconImage:'car',iconSize:1.0,iconRotate:_dHead??0,zIndex:10);
try{if(_car==null)_car=await map.addSymbol(opt);else await map.updateSymbol(_car!,opt);}catch(_){_car=null;}}
void _followCam(){final map=_map;if(map==null||_dLat==null)return;
final tilted=_followMode=='tilted';
map.moveCamera(CameraUpdate.newCameraPosition(CameraPosition(target:LatLng(_dLat!,_dLon!),zoom:tilted?17.5:17,bearing:_dHead??0,tilt:tilted?60:0)));}
Future<void>_setInsets()async{final map=_map;if(map==null)return;final h=MediaQuery.of(context).size.height;
try{await map.setPadding(bottom:_nav&&_followMode=='tilted'?h*0.34:_nav?120:0,top:_nav?90:0,animated:true);}catch(_){}}
Future<void>_overview()async{setState(()=>_followMode='overview');await _setInsets();await _draw();}
Future<void>_recenterNav(String mode)async{setState(()=>_followMode=mode);await _setInsets();_followCam();}
void _navTick(Position p){
if(_routes.isEmpty)return;final r=_routes[_sel];
double nearest=1e9;final stride=max(1,r.points.length~/300);for(int i=0;i<r.points.length;i+=stride){final pt=r.points[i];nearest=min(nearest,Geolocator.distanceBetween(p.latitude,p.longitude,pt.latitude,pt.longitude));}
if(nearest>80&&DateTime.now().difference(_lastReroute).inSeconds>20){_lastReroute=DateTime.now();_speak(_t('Räknar om rutten','Rerouting'));if(_dest!=null)_route(_dest!,keepNav:true);return;}
while(_stepIdx<r.steps.length-1){final m=r.steps[_stepIdx]['maneuver']as Map?;final loc=m?['location']as List?;
if(loc==null)break;final d=Geolocator.distanceBetween(p.latitude,p.longitude,(loc[1]as num).toDouble(),(loc[0]as num).toDouble());
if(d<40)_stepIdx++;else break;}
final ins=_stepIdx<r.steps.length?_describe(r.steps[_stepIdx]):'Arrive';
if(ins!=_instr){setState(()=>_instr=ins);_speak(ins);}
}
void _speak(String t){if(_voice&&t!=_lastSpoken){_lastSpoken=t;_tts.speak(t);}}
Future<void>_downloadOffline()async{if(_pos==null||_downloading)return;setState((){_downloading=true;_offline='Downloading offline area…';});
try{final d=0.22;final region=await downloadOfflineRegion(OfflineRegionDefinition(bounds:LatLngBounds(southwest:LatLng(_pos!.latitude-d,_pos!.longitude-d),northeast:LatLng(_pos!.latitude+d,_pos!.longitude+d)),mapStyleUrl:_style,minZoom:10,maxZoom:15),metadata:{'name':'DriveNav area ${DateTime.now().toIso8601String()}'},onEvent:(e){if(e is InProgress){if(mounted)setState(()=>_offline='Offline ${(e.progress).round()}%');}});
if(mounted)setState(()=>_offline='Offline area saved (#${region.id})');}catch(e){if(mounted)setState(()=>_offline='Offline download failed');}
finally{if(mounted)setState(()=>_downloading=false);}}
Future<void>_offlineList()async{try{final regions=await getListOfRegions();if(!mounted)return;
showModalBottomSheet(context:context,builder:(c)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
const ListTile(title:Text('Offline maps'),subtitle:Text('Downloaded areas work without internet. Search/routing still need connection.')),
if(regions.isEmpty)const ListTile(title:Text('No offline areas yet')),
...regions.map((r)=>ListTile(leading:const Icon(Icons.download_done),title:Text('${r.metadata['name']??'Area'}'),subtitle:Text('Zoom ${r.definition.minZoom.round()}–${r.definition.maxZoom.round()}'),trailing:IconButton(icon:const Icon(Icons.delete),onPressed:()async{await deleteOfflineRegion(r.id);if(c.mounted)Navigator.pop(c);setState(()=>_offline='Offline area deleted');}))),
ListTile(leading:_downloading?const CircularProgressIndicator():const Icon(Icons.download),title:Text(_downloading?'Downloading…':'Download area around me'),subtitle:Text(_offline.isEmpty?'About 50 × 50 km, zoom 10–15':_offline),onTap:_downloading?null:(){Navigator.pop(c);_downloadOffline();})])));}catch(_){setState(()=>_offline='Offline maps unavailable');}}
Future<void>_clearRoute()async{if(_routes.isEmpty&&_dest==null)return;setState((){_dest=null;_routes=[];_stops=[];_status=_t('GPS redo','GPS ready');});await _map?.clearLines();await _map?.clearCircles();await _map?.clearSymbols();_userDot=null;_car=null;_cone=null;if(_pos!=null){_updateDot(_pos!);_recenter();}}
Future<void>_searchPlaces(String q)async{final seq=++_searchSeq;_resultIcon=Icons.place;final query=q.trim();if(query.length<2){if(mounted)setState((){_results=[];_searching=false;});return;}
final biasLat=_pos?.latitude??59.33,biasLon=_pos?.longitude??18.07;
final cacheKey='${query.toLowerCase()}|${biasLat.toStringAsFixed(1)}|${biasLon.toStringAsFixed(1)}';
final cached=_addrCache[cacheKey];
if(cached!=null&&DateTime.now().difference(cached.$1).inMinutes<10){
if(mounted)setState((){_results=cached.$2;_searching=false;});return;}
if(mounted)setState(()=>_searching=true);
// Hard watchdog: spinner can never hang past 2.5s.
Timer(const Duration(milliseconds:2500),(){if(seq==_searchSeq&&mounted&&_searching)setState(()=>_searching=false);});
final short=query.length<=3;
final found=<Place>[];
// Progressive: Photon (fast) publishes first, Nominatim merges in after.
// Stale queries are cancelled via seq checks in publish().
void publish(){
if(seq!=_searchSeq||!mounted)return;
final seen=<String>{};
final list=found.where((e)=>seen.add('${e.name}|${e.detail}|${e.lat.toStringAsFixed(3)}|${e.lon.toStringAsFixed(3)}')).toList()
..sort((a,b)=>Geolocator.distanceBetween(biasLat,biasLon,a.lat,a.lon).compareTo(Geolocator.distanceBetween(biasLat,biasLon,b.lat,b.lon)));
found..clear()..addAll(list);
if(list.isNotEmpty)setState(()=>_results=list.take(8).toList());}
void merge(List<Place>part){if(part.isEmpty)return;found.addAll(part);publish();}
Future<void>photon()async{try{final uri=Uri.https('photon.komoot.io','/api/',{'q':query,'limit':'10','lang':_photonLang,'lat':'$biasLat','lon':'$biasLon','zoom':'12','location_bias_scale':'0.2'});
final res=await http.get(uri).timeout(Duration(milliseconds:short?2000:2500));
if(res.statusCode!=200)return;
merge(((jsonDecode(res.body)['features']as List?)??[]).map((f){final pr=f['properties']as Map;final co=f['geometry']['coordinates']as List;
final street=[pr['street'],pr['housenumber']].where((e)=>e!=null&&'$e'.isNotEmpty).join(' ');
final name=(pr['name']??(street.isNotEmpty?street:null)??pr['city']??'Place').toString();
final detail=[if(street.isNotEmpty&&street!=name)street,pr['district'],pr['city'],pr['county'],pr['postcode'],pr['country']].where((e)=>e!=null&&'$e'.isNotEmpty&&'$e'!=name).join(', ');
return Place(name,detail,(co[1]as num).toDouble(),(co[0]as num).toDouble());}).toList());}catch(_){}}
Future<void>nominatim()async{try{final uri=Uri.https('nominatim.openstreetmap.org','/search',{'q':query,'format':'jsonv2','limit':'10','addressdetails':'1','accept-language':_lang,'viewbox':short?'${biasLon-0.35},${biasLat+0.2},${biasLon+0.35},${biasLat-0.2}':'${biasLon-1},${biasLat+0.6},${biasLon+1},${biasLat-0.6}','bounded':short?'1':'0',if(short)'countrycodes':'se'});
final res=await http.get(uri,headers:{'User-Agent':'DriveNav/1.0.9 (libane25/DriveNav)'}).timeout(const Duration(milliseconds:2500));
if(res.statusCode!=200)return;
merge((jsonDecode(res.body)as List).map((f){final disp='${f['display_name']??''}';final addr=f['address']as Map? ??{};
final street=[addr['road'],addr['house_number']].where((e)=>e!=null&&'$e'.isNotEmpty).join(' ');
final name='${f['name']??''}'.isNotEmpty?'${f['name']}':(street.isNotEmpty?street:disp.split(',').first);
final detail=disp.split(',').skip(1).take(4).join(',').trim();
return Place(name,detail,double.parse('${f['lat']}'),double.parse('${f['lon']}'));}).toList());}catch(_){}}
if(short){
await photon().timeout(const Duration(milliseconds:2200),onTimeout:(){});
if(found.isEmpty&&seq==_searchSeq)await nominatim().timeout(const Duration(milliseconds:2000),onTimeout:(){});
}else{
final jobs=[photon(),nominatim()];var pending=2;
final tracked=jobs.map((j)=>j.whenComplete(()=>pending--)).toList();
final deadline=DateTime.now().add(const Duration(milliseconds:2600));
while(pending>0&&seq==_searchSeq&&DateTime.now().isBefore(deadline)){
if(found.length>=5&&pending==1){
await Future.any([tracked.last,Future.delayed(const Duration(milliseconds:600))]);break;}
await Future.any([...tracked,Future.delayed(const Duration(milliseconds:100))]);}}
if(seq!=_searchSeq||!mounted)return;
publish();
if(_results.isNotEmpty){
if(_addrCache.length>=50)_addrCache.remove(_addrCache.keys.first);
_addrCache[cacheKey]=(DateTime.now(),List.of(_results));}
setState(()=>_searching=false);}

Future<void>_searchCategory(String key,String label,IconData icon)async{
if(_pos==null){setState(()=>_status=_t('Väntar på GPS','Waiting for GPS'));return;}
final seq=++_searchSeq;_search.text=label;_resultIcon=icon;_clearRoute();
final lat=_pos!.latitude,lon=_pos!.longitude;
// Cache: repeat tap near same spot is instant.
final cached=_catCache[key];
if(cached!=null&&DateTime.now().difference(cached.$1).inMinutes<10&&
Geolocator.distanceBetween(lat,lon,cached.$2,cached.$3)<500){
setState((){_results=cached.$4;_searching=false;});return;}
setState((){_searching=true;_results=[];});
final sel=switch(key){'fuel'=>'"amenity"="fuel"','food'=>'"amenity"~"^(restaurant|fast_food|cafe)\$"',
'parking'=>'"amenity"="parking"','charging'=>'"amenity"="charging_station"',
_=>'"tourism"~"^(hotel|motel|hostel|guest_house)\$"'};
final nomQ=switch(key){'fuel'=>['fuel'],'food'=>['restaurant','fast food','cafe'],
'parking'=>['parking'],'charging'=>['charging station'],_=>['hotel']};
final phoQs=switch(key){'fuel'=>['OKQ8','Circle K','Preem','St1','Ingo','Shell'],
'food'=>['somali',"McDonald's",'KFC','MAX Burgers','Burger King'],
'parking'=>['parking'],'charging'=>['charging station'],_=>['hotel']};
final phoTag=switch(key){'fuel'=>'amenity:fuel','food'=>'amenity:restaurant','parking'=>'amenity:parking',
'charging'=>'amenity:charging_station',_=>'tourism:hotel'};
double dist(Place e)=>Geolocator.distanceBetween(lat,lon,e.lat,e.lon);
const chains=['mcdonald','kfc','max burgers','max ','burger king','subway','pizza hut','domino','sibylla','espresso house','starbucks'];
bool isChain(Place e)=>key=='food'&&chains.any((c)=>e.name.toLowerCase().contains(c));
final found=<Place>[];
// Progressive display: publish as soon as any source answers, then keep
// merging late arrivals while the results card is still open.
void publish(){
if(seq!=_searchSeq||!mounted||(!_searching&&_results.isEmpty))return;
final seen=<String>{};
final list=found.where((e)=>dist(e)<=25000&&(key=='parking'||e.name.trim().isNotEmpty&&e.name!=label))
.where((e)=>seen.add('${e.lat.toStringAsFixed(4)}|${e.lon.toStringAsFixed(4)}')).toList()
..sort((a,b)=>(dist(a)*(isChain(a)?0.85:1)).compareTo(dist(b)*(isChain(b)?0.85:1)));
found..clear()..addAll(list);
if(list.isNotEmpty)setState(()=>_results=list.take(12).toList());}
void merge(List<Place>part){if(part.isEmpty)return;found.addAll(part);publish();}
int near(num r)=>found.where((e)=>dist(e)<=r*1.5).length;
Future<List<Place>>overpass(int radius)async{
// Both mirrors race in parallel, first non-empty wins, 3s hard cap.
// Only used in sparse areas now, never on the critical path.
final q='[out:json][timeout:3];(node[$sel](around:$radius,$lat,$lon);way[$sel](around:$radius,$lat,$lon););out center tags 80;';
final done=Completer<List<Place>>();var pending=2;
for(final host in ['https://overpass-api.de/api/interpreter','https://overpass.kumi.systems/api/interpreter']){
http.post(Uri.parse(host),headers:{'User-Agent':'DriveNav/1.0.9 (libane25/DriveNav)'},body:{'data':q})
.timeout(const Duration(seconds:3)).then((res){
if(done.isCompleted)return;
if(res.statusCode!=200){if(--pending==0)done.complete([]);return;}
final els=(jsonDecode(res.body)['elements']as List?)??[];
final list=els.map((e){final t=(e['tags']as Map?)??{};final c=e['center']as Map?;
final la=(e['lat']??c?['lat'])as num?,lo=(e['lon']??c?['lon'])as num?;if(la==null||lo==null)return null;
if(key=='parking'&&['private','no'].contains('${t['access']??''}'))return null;
final name='${t['name']??t['brand']??t['operator']??label}';
final street=[t['addr:street'],t['addr:housenumber']].where((x)=>x!=null&&'$x'.isNotEmpty).join(' ');
final detail=[if(street.isNotEmpty)street,if(t['addr:city']!=null)'${t['addr:city']}',
if(street.isEmpty&&t['operator']!=null&&'${t['operator']}'!=name)'${t['operator']}'].join(', ');
return Place(name,detail.isEmpty?label:detail,la.toDouble(),lo.toDouble());}).whereType<Place>().toList();
if(list.isNotEmpty)done.complete(list);else if(--pending==0)done.complete([]);
}).catchError((_){if(!done.isCompleted&&--pending==0)done.complete([]);});}
return done.future.timeout(const Duration(seconds:3),onTimeout:()=>[]);}
Future<void>nominatim(int radius)async{
final dLat=radius/111320,dLon=radius/(111320*cos(lat*pi/180));
Future<void>one(String query)async{try{
final uri=Uri.https('nominatim.openstreetmap.org','/search',{'q':query,'format':'jsonv2','limit':'30',
'addressdetails':'1','accept-language':_lang,'bounded':'1',
'viewbox':'${lon-dLon},${lat+dLat},${lon+dLon},${lat-dLat}'});
final res=await http.get(uri,headers:{'User-Agent':'DriveNav/1.0.9 (libane25/DriveNav)'}).timeout(const Duration(seconds:3));
if(res.statusCode!=200)return;
merge((jsonDecode(res.body)as List).map((f){
final disp='${f['display_name']??''}';
final name='${f['name']??''}'.isNotEmpty?'${f['name']}':disp.split(',').first;
return Place(name,disp.split(',').skip(1).take(3).join(',').trim(),
double.parse('${f['lat']}'),double.parse('${f['lon']}'));}).toList());}catch(_){}}
await Future.wait(nomQ.map(one));}
Future<void>photon(int radius)async{
final dLat=radius/111320,dLon=radius/(111320*cos(lat*pi/180));
Future<void>one(String query)async{try{
final uri=Uri.https('photon.komoot.io','/api/',{'q':query,'osm_tag':phoTag,'limit':'20','lang':_photonLang,
'lat':'$lat','lon':'$lon','bbox':'${lon-dLon},${lat-dLat},${lon+dLon},${lat+dLat}'});
final res=await http.get(uri).timeout(const Duration(seconds:3));
if(res.statusCode!=200)return;
merge(((jsonDecode(res.body)['features']as List?)??[]).map((f){
final pr=f['properties']as Map;final co=f['geometry']['coordinates']as List;
final detail=[pr['street'],pr['district'],pr['city']].where((x)=>x!=null&&'$x'.isNotEmpty).join(', ');
return Place('${pr['name']??label}',detail.isEmpty?label:detail,
(co[1]as num).toDouble(),(co[0]as num).toDouble());}).toList());}catch(_){}}
await Future.wait(phoQs.map(one));}
// Run sources in parallel; stop waiting as soon as enough near results
// are on screen or the 3.2s deadline hits. Stragglers still merge in.
Future<void>phase(int radius,List<Future<void>>jobs)async{
var pending=jobs.length;
final tracked=jobs.map((j)=>j.whenComplete(()=>pending--)).toList();
final deadline=DateTime.now().add(const Duration(milliseconds:3200));
while(pending>0&&seq==_searchSeq&&DateTime.now().isBefore(deadline)){
if(near(radius)>=5)return;
await Future.any([...tracked,Future.delayed(const Duration(milliseconds:120))]);}}
final r1=key=='hotel'?7000:1500; // 1.5km Nominatim is fast+complete; 3km can take 9s
await phase(r1,[nominatim(r1),photon(r1)]);
if(seq==_searchSeq&&near(r1)<5){
final r2=min(r1*3,20000);
await phase(r2,[nominatim(r2),overpass(r2).then(merge)]);}
if(seq==_searchSeq&&found.length<3&&r1<20000){
await phase(20000,[nominatim(20000)]);}
if(seq!=_searchSeq||!mounted)return;
publish();
if(_results.isNotEmpty)_catCache[key]=(DateTime.now(),lat,lon,List.of(_results));
setState(()=>_searching=false);}
Future<void>_route(Place dest,{bool keepNav=false})async{
if(_pos==null||_map==null||!_loaded){setState(()=>_status=_t('Väntar på GPS','Waiting for GPS'));return;}
setState((){_busy=true;_dest=dest;_status=_t('Hittar rutt…','Finding route…');});
try{final host=_mode=='car'?'routed-car':_mode=='foot'?'routed-foot':'routed-bike';
final coords=['${_pos!.longitude},${_pos!.latitude}',..._stops.map((e)=>'${e.lon},${e.lat}'),'${dest.lon},${dest.lat}'].join(';');
final uri=Uri.https('routing.openstreetmap.de','/$host/route/v1/driving/$coords',
{'alternatives':_stops.isEmpty?'true':'false','steps':'true','geometries':'geojson','overview':'full'});
final res=await http.get(uri).timeout(const Duration(seconds:20));if(res.statusCode!=200)throw Exception('Routing ${res.statusCode}');
final data=jsonDecode(res.body);if(data['code']!='Ok')throw Exception('No route');
_routes=(data['routes']as List).map((r){final pts=(r['geometry']['coordinates']as List).map((c)=>LatLng((c[1]as num).toDouble(),(c[0]as num).toDouble())).toList();
final legs=r['legs']as List;final steps=legs.expand((l)=>(l['steps']as List)).cast<Map<String,dynamic>>().toList();
final via=legs.map((l)=>'${l['summary']??''}').where((e)=>e.isNotEmpty).join(', ');
return RouteOpt(pts,steps,(r['distance']as num).toDouble(),(r['duration']as num).toDouble(),via);}).toList();
_sel=0;_stepIdx=0;await _draw();
_recents.removeWhere((e)=>e.name==dest.name&&e.lat==dest.lat);_recents.insert(0,dest);_recents=_recents.take(10).toList();_save();
if(mounted)setState((){_status=_t('Rutt redo','Route ready');_instr=_routes.first.steps.isNotEmpty?_describe(_routes.first.steps.first):'';});
if(keepNav)_speak(_instr);
}catch(e){if(mounted)setState(()=>_status=_t('Kunde inte beräkna rutt','Could not calculate route'));}
finally{if(mounted)setState(()=>_busy=false);}}
Future<void>_draw()async{final map=_map;if(map==null)return;await map.clearLines();await map.clearCircles();await map.clearSymbols();_userDot=null;_car=null;_cone=null;if(_pos!=null)_updateDot(_pos!);
for(int i=_routes.length-1;i>=0;i--){await map.addLine(LineOptions(geometry:_routes[i].points,lineColor:i==_sel?'#0A84FF':'#8E8E93',lineWidth:i==_sel?7:5,lineOpacity:i==_sel?0.95:0.6));}
if(_dest!=null)await map.addCircle(CircleOptions(geometry:LatLng(_dest!.lat,_dest!.lon),circleRadius:10,circleColor:'#FF3B30',circleStrokeColor:'#FFFFFF',circleStrokeWidth:3));
if(!_nav&&_routes.isNotEmpty&&_pos!=null){final pts=_routes[_sel].points;double n=-90,s=90,e=-180,w=180;
for(final p in pts){n=max(n,p.latitude);s=min(s,p.latitude);e=max(e,p.longitude);w=min(w,p.longitude);}
await map.animateCamera(CameraUpdate.newLatLngBounds(LatLngBounds(southwest:LatLng(s,w),northeast:LatLng(n,e)),left:50,right:50,top:120,bottom:260));}}
String _describe(Map<String,dynamic>step){final m=step['maneuver']as Map? ??{};final type='${m['type']??'continue'}';final mod='${m['modifier']??''}';final road='${step['name']??''}';
if(_sv){final sm=switch(mod){'left'=>'vänster','right'=>'höger','slight left'=>'svagt vänster','slight right'=>'svagt höger','sharp left'=>'skarpt vänster','sharp right'=>'skarpt höger','straight'=>'rakt fram','uturn'=>'gör en u-sväng',_=>mod};
final a=switch(type){'turn'=>'Sväng','depart'=>'Starta','arrive'=>'Framme vid destinationen','roundabout'||'rotary'=>'Kör in i rondellen','merge'=>'Växla in','fork'=>'Vid vägskälet','on ramp'=>'Ta påfarten','off ramp'=>'Ta avfarten','end of road'=>'Vid vägens slut, sväng',_=>'Fortsätt'};
return type=='arrive'?a:'$a${sm.isEmpty?'':' $sm'}${road.isEmpty?'':' in på $road'}';}
final a=switch(type){'turn'=>'Turn','depart'=>'Start','arrive'=>'Arrive at destination','roundabout'||'rotary'=>'Enter roundabout','merge'=>'Merge','fork'=>'At fork','on ramp'=>'Take ramp','off ramp'=>'Take exit','end of road'=>'At end of road, turn',_=>'Continue'};
return type=='arrive'?a:'$a${mod.isEmpty?'':' $mod'}${road.isEmpty?'':' onto $road'}';}
IconData _icon(String t)=>switch(t){'turn'=>Icons.turn_right,'arrive'=>Icons.flag,'roundabout'=>Icons.roundabout_right,'merge'=>Icons.merge,'fork'=>Icons.fork_right,_=>Icons.straight};
String _dist(double m)=>_miles?'${(m/1609).toStringAsFixed(1)} mi':m>=1000?'${(m/1000).toStringAsFixed(1)} km':'${m.round()} m';
String _dur(double s){final m=(s/60).ceil();return m>=60?'${m~/60} h ${m%60} min':'$m min';}
String _eta(double s){final t=DateTime.now().add(Duration(seconds:s.round()));return '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';}
bool _isFav(Place p)=>_favs.any((e)=>e.lat==p.lat&&e.lon==p.lon);
@override Widget build(BuildContext context){final cs=Theme.of(context).colorScheme;
return Scaffold(body:Stack(children:[
Positioned.fill(child:Container(color:_night?const Color(0xFF10151D):const Color(0xFFE8EDE3))),
Positioned.fill(child:AnimatedOpacity(opacity:_loaded?1:0,duration:const Duration(milliseconds:450),child:MapLibreMap(key:ValueKey('$_style-$_styleKey'),styleString:_style,
initialCameraPosition:CameraPosition(target:_pos==null?const LatLng(59.3293,18.0686):LatLng(_pos!.latitude,_pos!.longitude),zoom:_pos==null?11:15.5),
myLocationEnabled:false,compassEnabled:false,attributionEnabled:true,
onMapCreated:(c)=>_map=c,onStyleLoadedCallback:_onStyleLoaded,
onMapLongClick:(_,c)=>_route(Place(_t('Släppt nål','Dropped pin'),'${c.latitude.toStringAsFixed(5)}, ${c.longitude.toStringAsFixed(5)}',c.latitude,c.longitude))))),
if(!_loaded)Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
Icon(Icons.navigation,size:54,color:_night?Colors.white:const Color(0xFF0A84FF)),const SizedBox(height:14),
Text('DriveNav',style:TextStyle(fontSize:26,fontWeight:FontWeight.bold,color:_night?Colors.white:Colors.black87)),
const SizedBox(height:16),const CircularProgressIndicator()])),
if(_nav)_navBanner(cs),
if(!_nav)SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(14,14,14,0),child:Column(mainAxisSize:MainAxisSize.min,children:[
Row(children:[Expanded(child:_searchPill(cs)),const SizedBox(width:10),
Material(elevation:4,shape:const CircleBorder(),color:cs.primaryContainer,
child:IconButton(icon:Icon(Icons.person,color:cs.onPrimaryContainer),onPressed:()=>setState(()=>_homeTab='you')))]),
const SizedBox(height:10),
SizedBox(height:40,child:ListView(scrollDirection:Axis.horizontal,children:[
for(final cat in [(_t('Bensin','Fuel'),'fuel',Icons.local_gas_station),(_t('Mat','Food'),'food',Icons.restaurant),
(_t('Parkering','Parking'),'parking',Icons.local_parking),(_t('Laddning','Charging'),'charging',Icons.ev_station),
(_t('Hotell','Hotel'),'hotel',Icons.hotel)])
Padding(padding:const EdgeInsets.only(right:8),child:Material(elevation:3,borderRadius:BorderRadius.circular(20),color:cs.surface,
child:ActionChip(avatar:Icon(cat.$3,size:17,color:cs.primary),label:Text(cat.$1),side:BorderSide.none,
backgroundColor:Colors.transparent,onPressed:()=>_searchCategory(cat.$2,cat.$1,cat.$3))))]))]))),
if(!_nav&&_search.text.trim().length>=2)Positioned(left:14,right:14,top:150,child:_suggestions(cs)),
if(_nav||_search.text.trim().length<2)Positioned(right:14,top:_nav?170:150,child:Column(children:[
_mapBtn(Icons.explore,()async{await _map?.animateCamera(CameraUpdate.bearingTo(0));}),
const SizedBox(height:10),_mapBtn(Icons.layers,_layers),const SizedBox(height:10),
if(_nav)...[_mapBtn(Icons.route,()=>_overview()),const SizedBox(height:10),
_mapBtn(_followMode=='tilted'?Icons.view_in_ar:Icons.navigation,()=>_recenterNav(_followMode=='tilted'?'heading':'tilted')),const SizedBox(height:10)],
_mapBtn(Icons.my_location,()=>_nav?_recenterNav('tilted'):_recenter())])),
if(_nav)Positioned(left:14,bottom:120,child:_speed(cs)),
Align(alignment:Alignment.bottomCenter,child:_nav?_etaBar(cs):_sheet(cs)),
if(_busy)const Center(child:CircularProgressIndicator()),
]));}
Widget _mapBtn(IconData i,VoidCallback f)=>Material(elevation:3,shape:const CircleBorder(),color:Theme.of(context).colorScheme.surface,
child:IconButton(icon:Icon(i),onPressed:f));
Future<void>_onStyleLoaded()async{final map=_map;if(map==null)return;_styleTimer?.cancel();
try{await map.addImage('car',base64Decode(carPngBase64),false,2.0);_carReady=true;}catch(_){_carReady=false;}
try{await map.setSymbolIconAllowOverlap(true);}catch(_){}
if(_night){try{await map.addFillExtrusionLayer('openmaptiles','building-3d-night',
const FillExtrusionLayerProperties(fillExtrusionColor:'#2A3444',fillExtrusionOpacity:0.85,
fillExtrusionHeight:['get','render_height'],fillExtrusionBase:['get','render_min_height']),
sourceLayer:'building',minzoom:14,filter:['!',['has','hide_3d']]);}catch(_){}}
try{await map.setMapLanguage(_lang);}catch(_){}
_userDot=null;_car=null;_cone=null;if(mounted)setState(()=>_loaded=true);
await _setInsets();
if(_routes.isNotEmpty)await _draw();
if(_nav){_updateCar();if(_followMode!='overview')_followCam();}
else if(_pos!=null){_centered=true;_recenter();_updateDot(_pos!);}}
void _applyTheme(String mode){setState((){_themeMode=mode;_loaded=false;_carReady=false;_userDot=null;_car=null;_cone=null;});_save();_armStyleTimer();}
void _applyLang(String lang){setState(()=>_lang=lang);_tts.setLanguage(_sv?'sv-SE':'en-US');_save();
if(_routes.isNotEmpty&&_stepIdx<_routes[_sel].steps.length)setState(()=>_instr=_describe(_routes[_sel].steps[_stepIdx]));
_map?.setMapLanguage(lang).catchError((_){});}
Future<void>_recenter()async{if(_pos!=null&&_loaded)await _map?.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target:LatLng(_pos!.latitude,_pos!.longitude),zoom:15.5,tilt:0,bearing:0)));}
void _layers(){showModalBottomSheet(context:context,builder:(c)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
ListTile(leading:const Icon(Icons.light_mode),title:Text(_t('Dag','Day')),trailing:_themeMode=='day'?const Icon(Icons.check):null,onTap:(){Navigator.pop(c);_applyTheme('day');}),
ListTile(leading:const Icon(Icons.dark_mode),title:Text(_t('Natt','Night')),trailing:_themeMode=='night'?const Icon(Icons.check):null,onTap:(){Navigator.pop(c);_applyTheme('night');}),
ListTile(leading:const Icon(Icons.brightness_auto),title:Text(_t('Automatiskt','Auto')),subtitle:Text(_t('Dag 07–19, annars natt','Day 07–19, night otherwise')),trailing:_themeMode=='auto'?const Icon(Icons.check):null,onTap:(){Navigator.pop(c);_applyTheme('auto');}),
Padding(padding:const EdgeInsets.all(16),child:Text(_t('3D-byggnader visas vid navigering. Satellit/trafik: ingen gratis källa ännu','3D buildings show while navigating. Satellite/traffic: no free source yet'),style:const TextStyle(color:Colors.grey)))])));}
Widget _searchPill(ColorScheme cs)=>Material(elevation:4,borderRadius:BorderRadius.circular(28),color:cs.surface,
child:TextField(controller:_search,onChanged:(q){_searchSeq++;setState((){});if(!_addingStop&&q.trim().length>=2)_clearRoute();_deb?.cancel();_deb=Timer(const Duration(milliseconds:80),()=>_searchPlaces(q));},
decoration:InputDecoration(hintText:_t('Sök i DriveNav','Search DriveNav'),prefixIcon:const Icon(Icons.search),border:InputBorder.none,
contentPadding:const EdgeInsets.symmetric(vertical:16),
suffixIcon:Row(mainAxisSize:MainAxisSize.min,children:[if(_searching)const SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2)),if(_search.text.isNotEmpty)IconButton(icon:const Icon(Icons.clear),onPressed:(){_searchSeq++;_search.clear();setState((){_results=[];_searching=false;});_clearRoute();}),IconButton(icon:const Icon(Icons.settings),onPressed:_settings)]))));
void _settings(){showModalBottomSheet(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
Padding(padding:const EdgeInsets.fromLTRB(16,14,16,6),child:Align(alignment:Alignment.centerLeft,child:Text(_t('Kartläge','Map mode'),style:const TextStyle(fontWeight:FontWeight.bold)))),
Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:SegmentedButton<String>(segments:[
ButtonSegment(value:'day',icon:const Icon(Icons.light_mode),label:Text(_t('Dag','Day'))),
ButtonSegment(value:'night',icon:const Icon(Icons.dark_mode),label:Text(_t('Natt','Night'))),
ButtonSegment(value:'auto',icon:const Icon(Icons.brightness_auto),label:Text(_t('Auto','Auto')))],
selected:{_themeMode},onSelectionChanged:(v){setS((){});Navigator.pop(c);_applyTheme(v.first);})),
Padding(padding:const EdgeInsets.fromLTRB(16,14,16,6),child:Align(alignment:Alignment.centerLeft,child:Text(_t('Språk','Language'),style:const TextStyle(fontWeight:FontWeight.bold)))),
Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:SegmentedButton<String>(segments:const [
ButtonSegment(value:'sv',label:Text('Svenska')),ButtonSegment(value:'en',label:Text('English'))],
selected:{_lang},onSelectionChanged:(v){_applyLang(v.first);setS((){});})),
SwitchListTile(title:Text(_t('Röstvägledning','Voice guidance')),value:_voice,onChanged:(v){setState(()=>_voice=v);setS((){});_save();}),
SwitchListTile(title:Text(_t('Miles','Miles')),value:_miles,onChanged:(v){setState(()=>_miles=v);setS((){});_save();}),
ListTile(leading:const Icon(Icons.download_for_offline),title:Text(_t('Offlinekartor','Offline maps')),subtitle:Text(_offline.isEmpty?_t('Ladda ner område runt dig','Download area around you'):_offline),onTap:(){Navigator.pop(c);_offlineList();}),
const ListTile(title:Text('DriveNav 1.0.9'),subtitle:Text('OpenStreetMap • OpenFreeMap • OSRM • Photon'))]))));}
Widget _suggestions(ColorScheme cs)=>Material(elevation:8,color:cs.surface,borderRadius:BorderRadius.circular(24),clipBehavior:Clip.antiAlias,
child:ConstrainedBox(constraints:const BoxConstraints(maxHeight:360),child:_searching&&_results.isEmpty?
ListTile(leading:const SizedBox(width:22,height:22,child:CircularProgressIndicator(strokeWidth:2)),title:Text(_t('Söker…','Searching…'))):
_results.isEmpty?ListTile(leading:const Icon(Icons.search_off),title:Text(_t('Inga platser hittades','No places found')),subtitle:Text(_t('Prova en gata, ett område eller en stad','Try a street, area or city'))):
ListView(shrinkWrap:true,padding:const EdgeInsets.symmetric(vertical:6),children:[
for(final p in _results)ListTile(leading:CircleAvatar(backgroundColor:cs.primaryContainer,child:Icon(_resultIcon,color:cs.onPrimaryContainer)),
title:Text(p.name,maxLines:1,overflow:TextOverflow.ellipsis),subtitle:p.detail.isEmpty?null:Text(p.detail,maxLines:1,overflow:TextOverflow.ellipsis),
trailing:_pos==null?null:Text(_dist(Geolocator.distanceBetween(_pos!.latitude,_pos!.longitude,p.lat,p.lon)),style:TextStyle(color:cs.onSurfaceVariant,fontSize:12)),
onTap:(){_search.text=p.name;setState(()=>_results=[]);FocusScope.of(context).unfocus();if(_addingStop&&_dest!=null){_addingStop=false;_stops.add(p);_route(_dest!);}else _route(p);})])));
Widget _sheet(ColorScheme cs)=>DraggableScrollableSheet(initialChildSize:_dest==null?0.34:0.46,minChildSize:0.16,maxChildSize:0.82,expand:false,
builder:(c,scroll)=>Material(color:cs.surface,borderRadius:const BorderRadius.vertical(top:Radius.circular(28)),elevation:8,
child:ListView(controller:scroll,padding:const EdgeInsets.fromLTRB(18,10,18,24),children:[
Center(child:Container(width:42,height:5,decoration:BoxDecoration(color:cs.outlineVariant,borderRadius:BorderRadius.circular(3)))),
const SizedBox(height:12),
if(_dest!=null&&_routes.isNotEmpty)..._placeCard(cs)
else...[
Row(children:[Expanded(child:Text('DriveNav',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.bold))),
Chip(label:Text(_status))]),
const SizedBox(height:12),
SegmentedButton<String>(segments:[
ButtonSegment(value:'explore',icon:const Icon(Icons.explore),label:Text(_t('Utforska','Explore'))),
ButtonSegment(value:'you',icon:const Icon(Icons.person),label:Text(_t('Du','You')))],
selected:{_homeTab},onSelectionChanged:(v)=>setState(()=>_homeTab=v.first)),
if(_homeTab=='explore')...[const SizedBox(height:12),
Text(_t('Nära dig: välj Bensin, Mat, Parkering, Laddning eller Hotell ovanför.','Near you: pick Fuel, Food, Parking, Charging or Hotel above.'),
style:TextStyle(color:cs.onSurfaceVariant))],
if(_homeTab=='you'&&_favs.isNotEmpty)...[const SizedBox(height:16),Text(_t('Favoriter','Favorites'),style:Theme.of(context).textTheme.titleMedium),
..._favs.map((p)=>ListTile(leading:const Icon(Icons.star,color:Colors.amber),title:Text(p.name),subtitle:Text(p.detail),onTap:()=>_route(p)))],
if(_recents.isNotEmpty)...[const SizedBox(height:16),Text(_t('Senaste','Recents'),style:Theme.of(context).textTheme.titleMedium),
..._recents.map((p)=>ListTile(leading:const Icon(Icons.history),title:Text(p.name),subtitle:Text(p.detail),onTap:()=>_route(p)))],
const SizedBox(height:14),Text(_t('Tips: håll inne på kartan för att släppa en nål','Tip: long-press map to drop a pin'),style:TextStyle(color:Colors.grey))],
])));
List<Widget>_placeCard(ColorScheme cs){final r=_routes[_sel];final fastest=_routes.map((e)=>e.dur).reduce(min);
return[
SegmentedButton<String>(segments:[
ButtonSegment(value:'car',icon:const Icon(Icons.directions_car),label:Text(_t('Bil','Drive'))),
ButtonSegment(value:'foot',icon:const Icon(Icons.directions_walk),label:Text(_t('Gå','Walk'))),
ButtonSegment(value:'bike',icon:const Icon(Icons.directions_bike),label:Text(_t('Cykel','Bike')))],
selected:{_mode},onSelectionChanged:(v){setState(()=>_mode=v.first);if(_dest!=null)_route(_dest!);}),
const SizedBox(height:14),
Material(color:cs.surfaceContainerHighest,borderRadius:BorderRadius.circular(20),child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[
Row(children:[const Icon(Icons.my_location,color:Color(0xFF0A84FF),size:20),const SizedBox(width:12),Expanded(child:Text(_t('Din plats','Your location'),style:TextStyle(fontWeight:FontWeight.w600)))]),
for(int i=0;i<_stops.length;i++)Row(children:[const Icon(Icons.more_vert,size:20),const SizedBox(width:12),Expanded(child:Text(_stops[i].name)),
IconButton(icon:const Icon(Icons.close,size:18),onPressed:(){_stops.removeAt(i);if(_dest!=null)_route(_dest!);})]),
const Divider(height:20),
Row(children:[const Icon(Icons.place,color:Colors.red,size:20),const SizedBox(width:12),
Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
Text(_dest!.name,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
if(_dest!.detail.isNotEmpty)Text(_dest!.detail,style:TextStyle(color:cs.onSurfaceVariant,fontSize:13))]))])]))),
const SizedBox(height:14),
for(int i=0;i<_routes.length;i++)Padding(padding:const EdgeInsets.only(bottom:8),child:Material(
color:i==_sel?cs.primaryContainer:cs.surfaceContainerHighest,borderRadius:BorderRadius.circular(18),
child:ListTile(leading:Icon(i==0?Icons.bolt:Icons.alt_route,color:i==_sel?cs.primary:null),
title:Text('${_dur(_routes[i].dur)}  •  ${_dist(_routes[i].dist)}',style:const TextStyle(fontWeight:FontWeight.bold)),
subtitle:Text([if(_routes[i].dur==fastest)_t('Snabbaste rutten','Fastest route') else '${((_routes[i].dur-fastest)/60).ceil()} ${_t('min långsammare','min slower')}',
if(_routes[i].via.isNotEmpty)'${_t('via','via')} ${_routes[i].via}'].join(' • ')),
trailing:Text('ETA ${_eta(_routes[i].dur)}'),onTap:(){setState(()=>_sel=i);_draw();}))),
const SizedBox(height:6),
Row(children:[Expanded(child:FilledButton.icon(icon:const Icon(Icons.navigation),label:Text('${_t('Starta','Start')} • ${_eta(r.dur)}'),
onPressed:()async{setState((){_nav=true;_followMode='tilted';_stepIdx=0;_instr=r.steps.isNotEmpty?_describe(r.steps.first):'';});_speak(_instr);await _setInsets();if(_pos!=null){_setTarget(_pos!);_navTick(_pos!);}_updateCar();_followCam();})),
const SizedBox(width:8),
IconButton.filledTonal(tooltip:_t('Lägg till stopp','Add stop'),icon:const Icon(Icons.add_location_alt),onPressed:(){setState(()=>_addingStop=true);_search.clear();ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(_t('Sök efter ett stopp','Search for a stop'))));}),
IconButton.filledTonal(tooltip:_t('Spara','Save'),icon:Icon(_isFav(_dest!)?Icons.star:Icons.star_border),onPressed:(){setState((){_isFav(_dest!)?_favs.removeWhere((e)=>e.lat==_dest!.lat):_favs.add(_dest!);});_save();}),
IconButton.filledTonal(tooltip:_t('Dela','Share'),icon:const Icon(Icons.share),onPressed:()=>Clipboard.setData(ClipboardData(text:'${_dest!.name} ${_dest!.lat},${_dest!.lon}'))),
IconButton.filledTonal(tooltip:_t('Stäng','Close'),icon:const Icon(Icons.close),onPressed:()async{setState((){_dest=null;_routes=[];_stops=[];});await _map?.clearLines();await _map?.clearCircles();await _map?.clearSymbols();_userDot=null;_car=null;_cone=null;if(_pos!=null)_updateDot(_pos!);})]),
const SizedBox(height:16),Text(_t('Steg','Steps'),style:Theme.of(context).textTheme.titleMedium),
...r.steps.take(12).map((s)=>ListTile(dense:true,leading:Icon(_icon('${(s['maneuver']as Map?)?['type']??''}')),
title:Text(_describe(s)),trailing:Text(_dist((s['distance']as num? ??0).toDouble()))))];}
Widget _navBanner(ColorScheme cs){final steps=_routes.isEmpty?[]:_routes[_sel].steps;
return SafeArea(child:Padding(padding:const EdgeInsets.all(14),child:Column(mainAxisSize:MainAxisSize.min,children:[
Material(color:const Color(0xFF0A84FF),borderRadius:BorderRadius.circular(24),elevation:6,
child:Padding(padding:const EdgeInsets.all(18),child:Row(children:[
Icon(_icon(_stepIdx<steps.length?'${(steps[_stepIdx]['maneuver']as Map?)?['type']??''}':''),color:Colors.white,size:44),
const SizedBox(width:14),Expanded(child:Text(_instr,style:const TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.bold)))]))),
if(_stepIdx+1<steps.length)Align(alignment:Alignment.centerLeft,child:Padding(padding:const EdgeInsets.only(top:8,left:6),
child:Material(color:cs.surface,borderRadius:BorderRadius.circular(16),elevation:4,
child:Padding(padding:const EdgeInsets.symmetric(horizontal:14,vertical:8),
child:Text('${_t('Sedan','Then')}  ${_describe(steps[_stepIdx+1])}',style:const TextStyle(fontWeight:FontWeight.w600)))))),
])));}
Widget _speed(ColorScheme cs)=>Material(color:cs.surface,shape:const CircleBorder(),elevation:4,
child:SizedBox(width:72,height:72,child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
Text('${((_pos?.speed??0)*3.6).clamp(0,300).round()}',style:const TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
Text(_miles?'mph':'km/h',style:const TextStyle(fontSize:11))])) );
Widget _etaBar(ColorScheme cs){final r=_routes.isEmpty?null:_routes[_sel];
return SafeArea(child:Padding(padding:const EdgeInsets.all(14),child:Material(color:cs.surface,borderRadius:BorderRadius.circular(28),elevation:8,
child:Padding(padding:const EdgeInsets.symmetric(horizontal:20,vertical:14),child:Row(children:[
Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
Text(r==null?'—':'${_eta(r.dur)}  •  ${_dur(r.dur)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
Text(r==null?'':_dist(r.dist),style:TextStyle(color:cs.onSurfaceVariant))])),
IconButton(icon:Icon(_voice?Icons.volume_up:Icons.volume_off),onPressed:(){setState(()=>_voice=!_voice);_save();if(!_voice)_tts.stop();}),
FilledButton(style:FilledButton.styleFrom(backgroundColor:Colors.red),onPressed:()async{setState(()=>_nav=false);_tts.stop();await _setInsets();await _draw();_recenter();if(_pos!=null)_updateDot(_pos!);},child:Text(_t('Avsluta','End')))])))));}
}
