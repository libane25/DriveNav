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

class Place{final String name,detail;final double lat,lon;const Place(this.name,this.detail,this.lat,this.lon);
Map<String,dynamic> toJson()=>{'n':name,'d':detail,'a':lat,'o':lon};
factory Place.fromJson(Map<String,dynamic>j)=>Place(j['n'],j['d']??'',(j['a']as num).toDouble(),(j['o']as num).toDouble());}
class RouteOpt{final List<LatLng>points;final List<Map<String,dynamic>>steps;final double dist,dur;final String via;RouteOpt(this.points,this.steps,this.dist,this.dur,[this.via='']);}

class HomeScreen extends StatefulWidget{const HomeScreen({super.key});@override State<HomeScreen>createState()=>_S();}
class _S extends State<HomeScreen> with WidgetsBindingObserver{
MapLibreMapController?_map;StreamSubscription<Position>?_gps;Position?_pos;bool _loaded=false,_busy=false,_nav=false,_voice=true,_miles=false;
String _style='https://tiles.openfreemap.org/styles/positron',_status='Waiting for GPS…',_instr='';
Place?_dest;List<Place>_stops=[];String _mode='car';bool _addingStop=false;List<RouteOpt>_routes=[];int _sel=0,_stepIdx=0;List<Place>_recents=[],_favs=[];List<Place>_results=[];
final _search=TextEditingController();Timer?_deb;final _tts=FlutterTts();DateTime _lastReroute=DateTime(2000),_lastCam=DateTime(2000),_lastUi=DateTime(2000);String _lastSpoken='',_offline='';bool _downloading=false,_searching=false,_centered=false;int _searchSeq=0;Circle?_userDot;
@override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);_load();_startGps();_tts.setLanguage('en-US');}
@override void didChangeAppLifecycleState(AppLifecycleState st){if(st==AppLifecycleState.paused||st==AppLifecycleState.inactive){_gps?.pause();}else if(st==AppLifecycleState.resumed){_gps?.resume();}}
@override void dispose(){WidgetsBinding.instance.removeObserver(this);_gps?.cancel();_deb?.cancel();_tts.stop();super.dispose();}
Future<void>_load()async{final p=await SharedPreferences.getInstance();
_recents=(p.getStringList('recents')??[]).map((e)=>Place.fromJson(jsonDecode(e))).toList();
_favs=(p.getStringList('favs')??[]).map((e)=>Place.fromJson(jsonDecode(e))).toList();
_voice=p.getBool('voice')??true;_miles=p.getBool('miles')??false;if(mounted)setState((){});}
Future<void>_save()async{final p=await SharedPreferences.getInstance();
await p.setStringList('recents',_recents.map((e)=>jsonEncode(e.toJson())).toList());
await p.setStringList('favs',_favs.map((e)=>jsonEncode(e.toJson())).toList());
await p.setBool('voice',_voice);await p.setBool('miles',_miles);}
Future<void>_startGps()async{try{
if(!await Geolocator.isLocationServiceEnabled()){setState(()=>_status='Turn on location');return;}
var perm=await Geolocator.checkPermission();if(perm==LocationPermission.denied)perm=await Geolocator.requestPermission();
if(perm==LocationPermission.denied||perm==LocationPermission.deniedForever){setState(()=>_status='Location permission required');return;}
final last=await Geolocator.getLastKnownPosition();if(last!=null&&mounted)setState(()=>_pos=last);
_gps=Geolocator.getPositionStream(locationSettings:const LocationSettings(accuracy:LocationAccuracy.bestForNavigation,distanceFilter:0)).listen((p){
if(!mounted)return;_pos=p;_updateDot(p);if(!_centered&&_loaded){_centered=true;_recenter();}final now=DateTime.now();if(now.difference(_lastUi).inMilliseconds>900||_status.startsWith('Waiting')){_lastUi=now;setState((){if(_status.startsWith('Waiting'))_status='GPS ready';});}
if(_nav)_navTick(p);});
}catch(e){if(mounted)setState(()=>_status='GPS error');}}
Future<void>_updateDot(Position p)async{final map=_map;if(map==null||!_loaded)return;final opt=CircleOptions(geometry:LatLng(p.latitude,p.longitude),circleRadius:9,circleColor:'#0A84FF',circleStrokeColor:'#FFFFFF',circleStrokeWidth:3);
try{if(_userDot==null)_userDot=await map.addCircle(opt);else await map.updateCircle(_userDot!,opt);}catch(_){_userDot=null;}}
void _navTick(Position p){
if(_routes.isEmpty)return;final r=_routes[_sel];
double nearest=1e9;final stride=max(1,r.points.length~/300);for(int i=0;i<r.points.length;i+=stride){final pt=r.points[i];nearest=min(nearest,Geolocator.distanceBetween(p.latitude,p.longitude,pt.latitude,pt.longitude));}
if(nearest>80&&DateTime.now().difference(_lastReroute).inSeconds>20){_lastReroute=DateTime.now();_speak('Rerouting');if(_dest!=null)_route(_dest!,keepNav:true);return;}
while(_stepIdx<r.steps.length-1){final m=r.steps[_stepIdx]['maneuver']as Map?;final loc=m?['location']as List?;
if(loc==null)break;final d=Geolocator.distanceBetween(p.latitude,p.longitude,(loc[1]as num).toDouble(),(loc[0]as num).toDouble());
if(d<40)_stepIdx++;else break;}
final ins=_stepIdx<r.steps.length?_describe(r.steps[_stepIdx]):'Arrive';
if(ins!=_instr){setState(()=>_instr=ins);_speak(ins);}
final now=DateTime.now();if(now.difference(_lastCam).inMilliseconds>1000){_lastCam=now;_map?.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target:LatLng(p.latitude,p.longitude),zoom:17,bearing:p.heading>=0?p.heading:0,tilt:45)));}}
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
Future<void>_clearRoute()async{if(_routes.isEmpty&&_dest==null)return;setState((){_dest=null;_routes=[];_stops=[];_status='GPS ready';});await _map?.clearLines();await _map?.clearCircles();_userDot=null;if(_pos!=null){_updateDot(_pos!);_recenter();}}
Future<void>_searchPlaces(String q)async{final seq=++_searchSeq;final query=q.trim();if(query.length<2){if(mounted)setState((){_results=[];_searching=false;});return;}
if(mounted)setState(()=>_searching=true);
List<Place>found=[];
final biasLat=_pos?.latitude??59.33,biasLon=_pos?.longitude??18.07;
Future<List<Place>>photon()async{try{final uri=Uri.https('photon.komoot.io','/api/',{'q':query,'limit':'10','lang':'en','lat':'$biasLat','lon':'$biasLon','zoom':'12','location_bias_scale':'0.2'});
final res=await http.get(uri).timeout(const Duration(seconds:6));
if(res.statusCode!=200)return[];
return ((jsonDecode(res.body)['features']as List?)??[]).map((f){final pr=f['properties']as Map;final co=f['geometry']['coordinates']as List;
final street=[pr['street'],pr['housenumber']].where((e)=>e!=null&&'$e'.isNotEmpty).join(' ');
final name=(pr['name']??(street.isNotEmpty?street:null)??pr['city']??'Place').toString();
final detail=[if(street.isNotEmpty&&street!=name)street,pr['district'],pr['city'],pr['county'],pr['postcode'],pr['country']].where((e)=>e!=null&&'$e'.isNotEmpty&&'$e'!=name).join(', ');
return Place(name,detail,(co[1]as num).toDouble(),(co[0]as num).toDouble());}).toList();}catch(_){return[];}}
Future<List<Place>>nominatim()async{try{final uri=Uri.https('nominatim.openstreetmap.org','/search',{'q':query,'format':'jsonv2','limit':'10','addressdetails':'1','accept-language':'en','viewbox':'${biasLon-1},${biasLat+0.6},${biasLon+1},${biasLat-0.6}','bounded':'0'});
final res=await http.get(uri,headers:{'User-Agent':'DriveNav/1.0.3 (libane25/DriveNav)'}).timeout(const Duration(seconds:8));
if(res.statusCode!=200)return[];
return (jsonDecode(res.body)as List).map((f){final disp='${f['display_name']??''}';final addr=f['address']as Map? ??{};
final street=[addr['road'],addr['house_number']].where((e)=>e!=null&&'$e'.isNotEmpty).join(' ');
final name='${f['name']??''}'.isNotEmpty?'${f['name']}':(street.isNotEmpty?street:disp.split(',').first);
final detail=disp.split(',').skip(1).take(4).join(',').trim();
return Place(name,detail,double.parse('${f['lat']}'),double.parse('${f['lon']}'));}).toList();}catch(_){return[];}}
final both=await Future.wait([photon(),nominatim()]);
found=[...both[0],...both[1]];
found.sort((a,b)=>Geolocator.distanceBetween(biasLat,biasLon,a.lat,a.lon).compareTo(Geolocator.distanceBetween(biasLat,biasLon,b.lat,b.lon)));
if(seq!=_searchSeq||!mounted)return;
final seen=<String>{};found=found.where((e)=>seen.add('${e.name}|${e.detail}|${e.lat.toStringAsFixed(3)}|${e.lon.toStringAsFixed(3)}')).take(8).toList();
setState((){_results=found;_searching=false;});}
Future<void>_route(Place dest,{bool keepNav=false})async{
if(_pos==null||_map==null||!_loaded){setState(()=>_status='Waiting for GPS');return;}
setState((){_busy=true;_dest=dest;_status='Finding route…';});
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
if(mounted)setState((){_status='Route ready';_instr=_routes.first.steps.isNotEmpty?_describe(_routes.first.steps.first):'';});
if(keepNav)_speak(_instr);
}catch(e){if(mounted)setState(()=>_status='Could not calculate route');}
finally{if(mounted)setState(()=>_busy=false);}}
Future<void>_draw()async{final map=_map;if(map==null)return;await map.clearLines();await map.clearCircles();_userDot=null;if(_pos!=null)_updateDot(_pos!);
for(int i=_routes.length-1;i>=0;i--){await map.addLine(LineOptions(geometry:_routes[i].points,lineColor:i==_sel?'#0A84FF':'#8E8E93',lineWidth:i==_sel?7:5,lineOpacity:i==_sel?0.95:0.6));}
if(_dest!=null)await map.addCircle(CircleOptions(geometry:LatLng(_dest!.lat,_dest!.lon),circleRadius:10,circleColor:'#FF3B30',circleStrokeColor:'#FFFFFF',circleStrokeWidth:3));
if(!_nav&&_routes.isNotEmpty&&_pos!=null){final pts=_routes[_sel].points;double n=-90,s=90,e=-180,w=180;
for(final p in pts){n=max(n,p.latitude);s=min(s,p.latitude);e=max(e,p.longitude);w=min(w,p.longitude);}
await map.animateCamera(CameraUpdate.newLatLngBounds(LatLngBounds(southwest:LatLng(s,w),northeast:LatLng(n,e)),left:50,right:50,top:120,bottom:260));}}
String _describe(Map<String,dynamic>step){final m=step['maneuver']as Map? ??{};final type='${m['type']??'continue'}';final mod='${m['modifier']??''}';final road='${step['name']??''}';
final a=switch(type){'turn'=>'Turn','depart'=>'Start','arrive'=>'Arrive at destination','roundabout'||'rotary'=>'Enter roundabout','merge'=>'Merge','fork'=>'At fork','on ramp'=>'Take ramp','off ramp'=>'Take exit','end of road'=>'At end of road, turn',_=>'Continue'};
return type=='arrive'?a:'$a${mod.isEmpty?'':' $mod'}${road.isEmpty?'':' onto $road'}';}
IconData _icon(String t)=>switch(t){'turn'=>Icons.turn_right,'arrive'=>Icons.flag,'roundabout'=>Icons.roundabout_right,'merge'=>Icons.merge,'fork'=>Icons.fork_right,_=>Icons.straight};
String _dist(double m)=>_miles?'${(m/1609).toStringAsFixed(1)} mi':m>=1000?'${(m/1000).toStringAsFixed(1)} km':'${m.round()} m';
String _dur(double s){final m=(s/60).ceil();return m>=60?'${m~/60} h ${m%60} min':'$m min';}
String _eta(double s){final t=DateTime.now().add(Duration(seconds:s.round()));return '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';}
bool _isFav(Place p)=>_favs.any((e)=>e.lat==p.lat&&e.lon==p.lon);
@override Widget build(BuildContext context){final cs=Theme.of(context).colorScheme;
return Scaffold(body:Stack(children:[
Positioned.fill(child:Container(color:const Color(0xFFE8EDE3))),Positioned.fill(child:MapLibreMap(key:ValueKey(_style),styleString:_style,
initialCameraPosition:const CameraPosition(target:LatLng(59.3293,18.0686),zoom:11),
myLocationEnabled:true,myLocationRenderMode:MyLocationRenderMode.compass,myLocationTrackingMode:_nav?MyLocationTrackingMode.trackingCompass:MyLocationTrackingMode.none,compassEnabled:false,attributionEnabled:true,
onMapCreated:(c)=>_map=c,onStyleLoadedCallback:(){_loaded=true;_userDot=null;if(_pos!=null){_centered=true;_recenter();_updateDot(_pos!);}if(_routes.isNotEmpty)_draw();},
onMapLongClick:(_,c)=>_route(Place('Dropped pin','${c.latitude.toStringAsFixed(5)}, ${c.longitude.toStringAsFixed(5)}',c.latitude,c.longitude)))),
if(_nav)_navBanner(cs),
if(!_nav)SafeArea(child:Padding(padding:const EdgeInsets.all(14),child:_searchPill(cs))),
if(!_nav&&_search.text.trim().length>=2)Positioned(left:14,right:14,top:92,child:_suggestions(cs)),
Positioned(right:14,top:_nav?170:150,child:Column(children:[
_mapBtn(Icons.explore,()async{await _map?.animateCamera(CameraUpdate.bearingTo(0));}),
const SizedBox(height:10),_mapBtn(Icons.layers,_layers),const SizedBox(height:10),
_mapBtn(Icons.my_location,_recenter)])),
if(_nav)Positioned(left:14,bottom:120,child:_speed(cs)),
Align(alignment:Alignment.bottomCenter,child:_nav?_etaBar(cs):_sheet(cs)),
if(_busy)const Center(child:CircularProgressIndicator()),
]));}
Widget _mapBtn(IconData i,VoidCallback f)=>Material(elevation:3,shape:const CircleBorder(),color:Theme.of(context).colorScheme.surface,
child:IconButton(icon:Icon(i),onPressed:f));
Future<void>_recenter()async{if(_pos!=null&&_loaded)await _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(_pos!.latitude,_pos!.longitude),15.5));}
void _layers(){showModalBottomSheet(context:context,builder:(c)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
ListTile(leading:const Icon(Icons.map),title:const Text('Standard'),onTap:(){setState(()=>_style='https://tiles.openfreemap.org/styles/liberty');Navigator.pop(c);}),
ListTile(leading:const Icon(Icons.light_mode),title:const Text('Light'),onTap:(){setState(()=>_style='https://tiles.openfreemap.org/styles/positron');Navigator.pop(c);}),
ListTile(leading:const Icon(Icons.dark_mode),title:const Text('Bright'),onTap:(){setState(()=>_style='https://tiles.openfreemap.org/styles/bright');Navigator.pop(c);}),
const Padding(padding:EdgeInsets.all(16),child:Text('Satellite / live traffic: no free source yet',style:TextStyle(color:Colors.grey)))])));}
Widget _searchPill(ColorScheme cs)=>Material(elevation:4,borderRadius:BorderRadius.circular(28),color:cs.surface,
child:TextField(controller:_search,onChanged:(q){setState((){});if(!_addingStop&&q.trim().length>=2)_clearRoute();_deb?.cancel();_deb=Timer(const Duration(milliseconds:150),()=>_searchPlaces(q));},
decoration:InputDecoration(hintText:'Search DriveNav',prefixIcon:const Icon(Icons.search),border:InputBorder.none,
contentPadding:const EdgeInsets.symmetric(vertical:16),
suffixIcon:Row(mainAxisSize:MainAxisSize.min,children:[if(_searching)const SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2)),if(_search.text.isNotEmpty)IconButton(icon:const Icon(Icons.clear),onPressed:(){_search.clear();setState(()=>_results=[]);_clearRoute();}),IconButton(icon:const Icon(Icons.settings),onPressed:_settings)]))));
void _settings(){showModalBottomSheet(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
SwitchListTile(title:const Text('Voice guidance'),value:_voice,onChanged:(v){setState(()=>_voice=v);setS((){});_save();}),
SwitchListTile(title:const Text('Miles'),value:_miles,onChanged:(v){setState(()=>_miles=v);setS((){});_save();}),
ListTile(leading:const Icon(Icons.download_for_offline),title:const Text('Offline maps'),subtitle:Text(_offline.isEmpty?'Download area around you':_offline),onTap:(){Navigator.pop(c);_offlineList();}),
const ListTile(title:Text('DriveNav 1.0.3'),subtitle:Text('OpenStreetMap • OpenFreeMap • OSRM • Photon'))]))));}
Widget _suggestions(ColorScheme cs)=>Material(elevation:8,color:cs.surface,borderRadius:BorderRadius.circular(24),clipBehavior:Clip.antiAlias,
child:ConstrainedBox(constraints:const BoxConstraints(maxHeight:360),child:_searching&&_results.isEmpty?
const ListTile(leading:SizedBox(width:22,height:22,child:CircularProgressIndicator(strokeWidth:2)),title:Text('Searching…')):
_results.isEmpty?const ListTile(leading:Icon(Icons.search_off),title:Text('No places found'),subtitle:Text('Try a street, area or city')):
ListView(shrinkWrap:true,padding:const EdgeInsets.symmetric(vertical:6),children:[
for(final p in _results)ListTile(leading:CircleAvatar(backgroundColor:cs.primaryContainer,child:Icon(Icons.place,color:cs.onPrimaryContainer)),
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
Wrap(spacing:8,children:[for(final cat in [('Fuel','fuel'),('Food','restaurant'),('Parking','parking'),('Charging','charging station'),('Hotel','hotel')])
ActionChip(avatar:const Icon(Icons.place,size:16),label:Text(cat.$1),onPressed:(){_search.text=cat.$2;_searchPlaces(cat.$2);})]),
if(_favs.isNotEmpty)...[const SizedBox(height:16),Text('Favorites',style:Theme.of(context).textTheme.titleMedium),
..._favs.map((p)=>ListTile(leading:const Icon(Icons.star,color:Colors.amber),title:Text(p.name),subtitle:Text(p.detail),onTap:()=>_route(p)))],
if(_recents.isNotEmpty)...[const SizedBox(height:16),Text('Recents',style:Theme.of(context).textTheme.titleMedium),
..._recents.map((p)=>ListTile(leading:const Icon(Icons.history),title:Text(p.name),subtitle:Text(p.detail),onTap:()=>_route(p)))],
const SizedBox(height:14),const Text('Tip: long-press map to drop a pin',style:TextStyle(color:Colors.grey))],
])));
List<Widget>_placeCard(ColorScheme cs){final r=_routes[_sel];final fastest=_routes.map((e)=>e.dur).reduce(min);
return[
SegmentedButton<String>(segments:const [
ButtonSegment(value:'car',icon:Icon(Icons.directions_car),label:Text('Drive')),
ButtonSegment(value:'foot',icon:Icon(Icons.directions_walk),label:Text('Walk')),
ButtonSegment(value:'bike',icon:Icon(Icons.directions_bike),label:Text('Bike'))],
selected:{_mode},onSelectionChanged:(v){setState(()=>_mode=v.first);if(_dest!=null)_route(_dest!);}),
const SizedBox(height:14),
Material(color:cs.surfaceContainerHighest,borderRadius:BorderRadius.circular(20),child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[
Row(children:[const Icon(Icons.my_location,color:Color(0xFF0A84FF),size:20),const SizedBox(width:12),const Expanded(child:Text('Your location',style:TextStyle(fontWeight:FontWeight.w600)))]),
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
subtitle:Text([if(_routes[i].dur==fastest)'Fastest route' else '${((_routes[i].dur-fastest)/60).ceil()} min slower',
if(_routes[i].via.isNotEmpty)'via ${_routes[i].via}'].join(' • ')),
trailing:Text('ETA ${_eta(_routes[i].dur)}'),onTap:(){setState(()=>_sel=i);_draw();}))),
const SizedBox(height:6),
Row(children:[Expanded(child:FilledButton.icon(icon:const Icon(Icons.navigation),label:Text('Start • ${_eta(r.dur)}'),
onPressed:(){setState((){_nav=true;_stepIdx=0;_instr=r.steps.isNotEmpty?_describe(r.steps.first):'';});_speak(_instr);if(_pos!=null)_navTick(_pos!);})),
const SizedBox(width:8),
IconButton.filledTonal(tooltip:'Add stop',icon:const Icon(Icons.add_location_alt),onPressed:(){setState(()=>_addingStop=true);_search.clear();ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Search for a stop')));}),
IconButton.filledTonal(tooltip:'Save',icon:Icon(_isFav(_dest!)?Icons.star:Icons.star_border),onPressed:(){setState((){_isFav(_dest!)?_favs.removeWhere((e)=>e.lat==_dest!.lat):_favs.add(_dest!);});_save();}),
IconButton.filledTonal(tooltip:'Share',icon:const Icon(Icons.share),onPressed:()=>Clipboard.setData(ClipboardData(text:'${_dest!.name} ${_dest!.lat},${_dest!.lon}'))),
IconButton.filledTonal(tooltip:'Close',icon:const Icon(Icons.close),onPressed:()async{setState((){_dest=null;_routes=[];_stops=[];});await _map?.clearLines();await _map?.clearCircles();_userDot=null;if(_pos!=null)_updateDot(_pos!);})]),
const SizedBox(height:16),Text('Steps',style:Theme.of(context).textTheme.titleMedium),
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
child:Text('Then  ${_describe(steps[_stepIdx+1])}',style:const TextStyle(fontWeight:FontWeight.w600)))))),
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
FilledButton(style:FilledButton.styleFrom(backgroundColor:Colors.red),onPressed:(){setState(()=>_nav=false);_tts.stop();_draw();},child:const Text('End'))])))));}
}
