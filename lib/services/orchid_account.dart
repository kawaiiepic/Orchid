import 'package:crypto/crypto.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pending_listens.dart';

class OrchidAuthException implements Exception {
 final int status;
 final String message;
 const OrchidAuthException(this.status,this.message);
 @override String toString()=>message;
}

/// Orchid uses the same account and session endpoints as Petal.
class OrchidAccount extends ChangeNotifier {
 static const baseUrl=String.fromEnvironment('PETAL_BACKEND_URL',defaultValue:'https://petal-backend.blossomvale.dev');
 static const orchidBaseUrl=String.fromEnvironment('ORCHID_BACKEND_URL',defaultValue:'https://orchid-backend.blossomvale.dev');
 String? _token;
 String? downloadAccount;
 String _digest(String value) => sha256.convert(utf8.encode(value)).toString();
 Future<void> _rememberDownloadAccount() async {
  final user=email ?? username;
  final token=_token;
  if(user==null || user.trim().isEmpty || token==null){
   downloadAccount=null;
   return;
  }
  downloadAccount=_digest(user.trim().toLowerCase());
  try {
   final prefs=await SharedPreferences.getInstance();
   if(token!=_token)return;
   await prefs.setString('orchid_download_account','${_digest(token)}:$downloadAccount');
  } catch (_) { debugPrint('Could not remember offline account'); }
 }
 String? username;
 String? email;
 String? avatarUrl;
 String? lastfmUsername;
 bool loading=true;
 bool _verified=false;
 bool connecting=false;
 /// Increments after a listen is persisted in Orchid's history.
 final ValueNotifier<int> listeningRevision=ValueNotifier<int>(0);
 String? restoreError;
 bool get hasStoredSession=>_token!=null;
 bool get signedIn=>_token!=null && _verified;
 bool get lastfmConnected=>lastfmUsername!=null;

 @visibleForTesting
 static Uri apiUri(String path) {
  final origin=path.startsWith('/users/')?baseUrl:orchidBaseUrl;
  return Uri.parse('$origin$path');
 }

 Future<Map<String,dynamic>> _request(String method,String path,[Map<String,dynamic>? payload]) async {
  final headers=<String,String>{'Content-Type':'application/json'};
  if(_token!=null)headers['Cookie']='auth=${_token!}';
  final uri=apiUri(path);
  final response=await (method=='GET'?http.get(uri,headers:headers):
    method=='DELETE'?http.delete(uri,headers:headers):
    method=='PUT'?http.put(uri,headers:headers,body:jsonEncode(payload??{})):
    http.post(uri,headers:headers,body:jsonEncode(payload??{}))).timeout(const Duration(seconds:15),onTimeout:()=>throw Exception('Connection timed out. Please try again.'));
  if (path == '/users/verify' && (response.statusCode == 401 || response.statusCode == 403)) {
   throw OrchidAuthException(response.statusCode, 'Please sign in again.');
  }
  dynamic value;
  try{value=jsonDecode(response.body);}catch(_){throw Exception('Invalid API response (HTTP ${response.statusCode}).');}
  if(value is! Map)throw Exception('Unexpected API response.');
  final data=Map<String,dynamic>.from(value);
  if(response.statusCode>=400||data['success']==false) {
   final result=data['result'];
   throw OrchidAuthException(response.statusCode, (data['error']??(result is Map?result['error']:null)??'Request failed (${response.statusCode})').toString());
  }
  return data;
 }

 Future<void> restore() async {
  loading=true;
  restoreError=null;
  notifyListeners();
  try{
   final prefs=await SharedPreferences.getInstance();
   _token=prefs.getString('orchid_petal_token');
   _verified=false;
   final saved=prefs.getString('orchid_download_account')?.split(':');
   downloadAccount=_token!=null && saved?.length==2 && saved!.first==_digest(_token!)
     ? saved.last : null;
   if(_token!=null)await _verifySavedSession();
  }catch(e){
   restoreError='Could not restore your saved session: $e';
   debugPrint('[Orchid] Session restore failed: $e');
   unawaited(flushPendingListens());
  }finally{
   loading=false;
   notifyListeners();
  }
 }

 Future<void> retryRestore() async {
  if(_token==null){
   await restore();
   return;
  }
  loading=true;
  restoreError=null;
  notifyListeners();
  try{
   await _verifySavedSession();
  }catch(e){
   restoreError='Could not connect to Petal: $e';
  }finally{
   loading=false;
   notifyListeners();
  }
 }

 Future<void> _verifySavedSession() async {
  try{
   await refresh();
  }on OrchidAuthException catch(e){
   if(e.status==401 || e.status==403){
    await _clear();
    return;
   }
   rethrow;
  }
 }

 Future<void> refresh() async {
  final token=_token;
  final response=await _request('GET','/users/verify');
  if(_disposed || token!=_token)return;
  final user=Map<String,dynamic>.from(response['user'] as Map);
  _verified=true;
  restoreError=null;
  username=user['username'] as String?;
  email=user['email'] as String?;
  await _rememberDownloadAccount();
  if(_disposed || token!=_token)return;
  unawaited(flushPendingListens());
  final avatar = user['avatar'] as String?;
  avatarUrl = avatar == null || avatar.isEmpty
      ? null : Uri.parse(baseUrl).resolve(avatar).toString();
  notifyListeners();
  try{await refreshLastfm();}catch(e){debugPrint('[Orchid] Last.fm unavailable: $e');}
 }
 Future<void> login(String email,String password) async {
  final data=await _request('POST','/users/login',{'email':email.trim(),'password':password});
  final result=Map<String,dynamic>.from(data['result'] as Map);
  downloadAccount=null;
  _token=(result['jwtToken']??result['yummyCookie']) as String?;
  _verified=false;
  if(_token==null)throw StateError('Login response did not contain a session');
  await (await SharedPreferences.getInstance()).setString('orchid_petal_token',_token!);
  try{await refresh();}on OrchidAuthException catch(e){
   if(e.status==401||e.status==403)await _clear();
   rethrow;
  }
 }
 Future<void> register(String username,String email,String password) async {
  final data=await _request('POST','/users/register',{'username':username.trim(),'email':email.trim(),'password':password});
  downloadAccount=null;
  _token=data['token'] as String?;
  _verified=false;
  if(_token==null)throw StateError('Registration did not return a session');
  await (await SharedPreferences.getInstance()).setString('orchid_petal_token',_token!);
  try{await refresh();}on OrchidAuthException catch(e){
   if(e.status==401||e.status==403)await _clear();
   rethrow;
  }
 }
 Future<void> _clear() async {
  _listenRetry?.cancel();
  downloadAccount=null;
  _token=null;_verified=false;username=null;email=null;avatarUrl=null;lastfmUsername=null;connecting=false;restoreError=null;
  final prefs=await SharedPreferences.getInstance();
  await prefs.remove('orchid_petal_token');
  await prefs.remove('orchid_download_account');
  await prefs.remove('orchid_last_track');
  notifyListeners();
 }
 Future<void> clearSavedSession() => _clear();
 Future<void> logout() async {
  try{await _request('POST','/users/sessions/logout');}finally{await _clear();}
 }
 /// Detect actual encoded image data instead of guessing from the filename.
 static String? avatarMimeType(Uint8List bytes) {
  if(bytes.length>=8 &&
      bytes[0]==0x89 && bytes[1]==0x50 &&
      bytes[2]==0x4E && bytes[3]==0x47) {return 'image/png';}
  if(bytes.length>=3 && bytes[0]==0xFF &&
      bytes[1]==0xD8 && bytes[2]==0xFF) {return 'image/jpeg';}
  if(bytes.length>=12 &&
      String.fromCharCodes(bytes.sublist(0,4))=='RIFF' &&
      String.fromCharCodes(bytes.sublist(8,12))=='WEBP') {return 'image/webp';}
  if(bytes.length>=6 &&
      String.fromCharCodes(bytes.sublist(0,3))=='GIF') {return 'image/gif';}
  return null;
 }
 Future<void> uploadAccountAvatar(Uint8List image, String contentType) async {
  if(!signedIn || _token == null)throw StateError('Sign in first');
  final result=await http.put(
    Uri.parse('$baseUrl/users/avatar'),
    headers:{'Cookie':'auth=${_token!}','Content-Type':contentType},
    body:image,
  ).timeout(const Duration(seconds:25));
  Map<String,dynamic>? data;
  try {
   final decoded=jsonDecode(result.body);
   if(decoded is Map)data=Map<String,dynamic>.from(decoded);
  }catch(_){}
  if(result.statusCode!=200 || data?['success']!=true) {
   final errors=data?['errors'];
   final detail=data?['error']?.toString()
       ?? (errors is List && errors.isNotEmpty
           ? errors.first.toString() : null)
       ?? (result.body.trim().isNotEmpty &&
           result.body.length<300 && !result.body.trim().startsWith('<')
           ? result.body.trim() : null)
       ?? 'Avatar upload failed';
   throw Exception('$detail (HTTP ${result.statusCode})');
  }
  final path=data?['avatar']?.toString();
  if(path==null||path.isEmpty)throw StateError('Avatar upload returned no image URL');
  // The upload response is authoritative. Update the UI immediately instead
  // of relying on a subsequent /users/verify request to succeed.
  avatarUrl=Uri.parse(baseUrl).resolve(path).replace(
    queryParameters:{'v':'${DateTime.now().millisecondsSinceEpoch}'},
  ).toString();
  notifyListeners();
 }

 Future<void> removeAccountAvatar() async {
  await _request('DELETE','/users/avatar');
  avatarUrl=null;
  notifyListeners();
 }

 Future<void> refreshLastfm() async {
  if(!signedIn)return;
  final data=await _request('GET','/lastfm');
  lastfmUsername=data['connected']==true?data['username'] as String?:null;
  notifyListeners();
 }
 // Account-backed Orchid collection and addon configuration.
 Future<Map<String,dynamic>> loadLibrary() => _request('GET','/library');
 Future<Map<String,dynamic>> saveLibrary(Map<String,dynamic> library,int revision) =>
   _request('PUT','/library',{'library':library,'revision':revision});
 Future<Map<String,dynamic>> loadInstalledAddons() => _request('GET','/addons');
 Future<Map<String,dynamic>> saveInstalledAddons(List<Map<String,dynamic>> addons,int revision) =>
   _request('PUT','/addons',{'addons':addons,'revision':revision});

 Future<Map<String,dynamic>> collabGet(String path) =>
   _request('GET','/collaborations$path');
 Future<Map<String,dynamic>> collabPost(String path,Map<String,dynamic> body) =>
   _request('POST','/collaborations$path',body);
 Future<Map<String,dynamic>> collabPut(String path,Map<String,dynamic> body) =>
   _request('PUT','/collaborations$path',body);

 /// Authenticated Orchid Connect API. Keep the session cookie on the account,
 /// not in individual widgets or media services.
 Future<Map<String,dynamic>> connectGet(String path) => _request('GET','/connect$path');
 Future<Map<String,dynamic>> connectPost(String path, Map<String,dynamic> body) =>
   _request('POST','/connect$path',body);
 Future<Map<String,dynamic>> connectPut(String path, Map<String,dynamic> body) =>
   _request('PUT','/connect$path',body);

 Future<Map<String,dynamic>> orchidHome() async {
  if(!signedIn)throw StateError('Sign in first');
  return _request('GET','/home');
 }
 Future<Map<String,dynamic>> allTimeTopSongs() =>
    _request('GET','/top-songs');
 Future<Map<String,dynamic>> radioSongs({
  required String type,required String choice,required int offset,
 }) {
  // The API validates lowercase station types, not their display labels.
  final uri = Uri(path: '/radio', queryParameters: {
    'type': type.trim().toLowerCase(), 'choice': choice, 'offset': '$offset',
  });
  return _request('GET', uri.toString());
 }
 Future<Map<String,dynamic>> replay({required int year,required int month}) async {
  if(!signedIn)throw StateError('Sign in first');
  return _request('GET','/replay?year=$year&month=$month');
 }
 Future<Map<String,dynamic>> listeningHistory() async {
  if(!signedIn)throw StateError('Sign in first');
  return _request('GET','/history');
 }
 Future<void> recordListen({
  required String eventId,
  required String title,
  required String artist,
  required int startedAt,
  String? album,
  String? artwork,
  String? songId,
  int? duration,
  List<String>? genres,
 }) async {
  final owner=downloadAccount;
  if(owner==null || !hasStoredSession || _disposed)return;
  final queue=PendingListens(await SharedPreferences.getInstance(),owner);
  await queue.add({
    'eventId':eventId,'title':title,'artist':artist,'startedAt':startedAt,
    if(album!=null)'album':album,
    if(artwork!=null)'artwork':artwork,
    if(songId!=null)'songId':songId,
    if(duration!=null)'duration':duration,
    if(genres!=null && genres.isNotEmpty)'genres':genres,
  });
  if(owner==downloadAccount)await flushPendingListens();
 }

 bool _disposed=false;
 Timer? _listenRetry;
 final _flushing=<String,Future<void>>{};

 Future<void> flushPendingListens() {
  final owner=downloadAccount;
  if(owner==null || !hasStoredSession || _disposed)return Future.value();
  return _flushing.putIfAbsent(owner,()=>_flushListens(owner)
    .whenComplete((){_flushing.remove(owner);}));
 }

 Future<void> _flushListens(String owner) async {
  bool current()=>!_disposed && owner==downloadAccount && hasStoredSession;
  _listenRetry?.cancel();
  var saved=false;
  try {
   final queue=PendingListens(await SharedPreferences.getInstance(),owner);
   if(queue.isEmpty || !current())return;
   await queue.drain(
    canSend:()=>current() && signedIn,
    send:(event) async {
     try {
      final response=await _request('POST','/history',event);
      if(response['success']!=true)throw Exception('Unconfirmed listen');
      saved=true;
     } on OrchidAuthException catch(e) {
      // Invalid event data cannot be repaired by retrying.
      if(e.status!=400 && e.status!=413 && e.status!=422)rethrow;
     }
    },
   );
   if(queue.isEmpty)return;
  } catch(e) {
   debugPrint('[Orchid History] Will retry pending listens: $e');
  } finally {
   // Home reloads several endpoints per revision. Notify once per batch.
   if(saved && current() && signedIn)listeningRevision.value++;
  }
  if(!current())return;
  _listenRetry=Timer(const Duration(minutes:1),() async {
   if(!current())return;
   if(!signedIn && !loading){
    try {
     await refresh(); // Successful verification starts its own flush.
     return;
    } on OrchidAuthException catch(e) {
     if(e.status==401 || e.status==403)return;
    } catch(_) { /* Still offline. */ }
   }
   if(current())await flushPendingListens();
  });
 }
 Future<Map<String,dynamic>> lastfmHome() async {
  if(!signedIn||!lastfmConnected)throw StateError('Connect Last.fm first');
  return _request('GET','/lastfm/home');
 }
 Future<Map<String,dynamic>> appleArtist(String name) async {
  if(!signedIn)throw StateError('Sign in first');
  final uri=Uri(queryParameters:{'name':name.trim()});
  return _request('GET','/apple/artist?${uri.query}');
 }
 Future<Map<String,dynamic>> searchAppleCatalog(String query) async {
  if(!signedIn || query.trim().length < 2) {
   return {'tracks':<dynamic>[], 'albums':<dynamic>[],
    'artists':<dynamic>[], 'playlists':<dynamic>[]};
  }
  final uri=Uri(queryParameters:{'q':query.trim()});
  return _request('GET','/apple/search?${uri.query}');
 }
 /// Songs or videos on YouTube. The server holds the API key and shares one
 /// small daily limit, so call this for finished searches only.
 Future<Map<String,dynamic>> searchYouTube(String query,{required bool music}) {
  final uri=Uri(queryParameters:{'q':query.trim(),'type':music?'music':'video'});
  return _request('GET','/youtube/search?${uri.query}');
 }
 Future<Map<String,dynamic>> searchApplePlaylists(String query) async {
  if (!signedIn || query.trim().length < 2) {
   return {'playlists': <dynamic>[], 'configured': false};
  }
  final uri=Uri(queryParameters: {'q':query.trim()});
  return _request('GET','/apple/playlists?${uri.query}');
 }
 Future<Map<String,dynamic>> applePlaylist(String id) async {
  if(!signedIn)throw StateError('Sign in first');
  return _request('GET','/apple/playlists/${Uri.encodeComponent(id)}');
 }
 Future<List<String?>> appleArtworkBatch(List<Map<String,String>> tracks) async {
  if(!signedIn || tracks.isEmpty)return List<String?>.filled(tracks.length,null);
  final data=await _request('POST','/apple/artwork',{'tracks':tracks});
  final raw=data['artworks'];
  if(raw is! List || raw.length!=tracks.length) {
   return List<String?>.filled(tracks.length,null);
  }
  return raw.map((value)=>value is String&&value.startsWith('https://')
      ?value:null).toList();
 }
 Future<Map<String,dynamic>> dailyMixes() async {
  if(!signedIn)throw StateError('Sign in first');
  return _request('GET','/daily-mixes');
 }
 Future<void> startLastfm() async {
  final data=await _request('POST','/lastfm/start');
  final uri=Uri.parse(data['url'] as String);
  if(!await launchUrl(uri,mode:LaunchMode.externalApplication))throw Exception('Unable to open Last.fm');
  connecting=true;notifyListeners();
 }
 Future<void> completeLastfm() async {
  final data=await _request('POST','/lastfm/complete');
  lastfmUsername=data['username'] as String?;
  connecting=false;notifyListeners();
 }
 Future<void> unlinkLastfm() async {
  await _request('DELETE','/lastfm');
  lastfmUsername=null;connecting=false;notifyListeners();
 }
 Future<void> nowPlaying({required String artist,required String title,String? album,int? duration}) async {
  if(!lastfmConnected)return;
  try{await _request('POST','/lastfm/now-playing',{'artist':artist,'track':title,if(album!=null)'album':album,if(duration!=null)'duration':duration});}
  catch(e){debugPrint('[Orchid] Last.fm now-playing: $e');}
 }
 Future<void> scrobble({required String artist,required String title,required int timestamp,String? album,int? duration}) async {
  if(!lastfmConnected)return;
  try{await _request('POST','/lastfm/scrobble',{'artist':artist,'track':title,'timestamp':timestamp,if(album!=null)'album':album,if(duration!=null)'duration':duration});}
  catch(e){debugPrint('[Orchid] Last.fm scrobble: $e');}
 }
 @override
 void dispose() {
  _disposed=true;
  _listenRetry?.cancel();
  listeningRevision.dispose();
  super.dispose();
 }

}
