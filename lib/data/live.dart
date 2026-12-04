import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../domain/model.dart';
import '../domain/match.dart';
import '../domain/score.dart';
import '../domain/players.dart';
import '../state/archive.dart';

const databaseUrl=String.fromEnvironment('FIREBASE_DATABASE_URL');
const webKey=String.fromEnvironment('FIREBASE_API_KEY');
const hostingUrl=String.fromEnvironment('CREASE_VIEWER_URL');

Json publicCard(Game g){
  final board=scores(g);
  return {'title':g.teams.join(' vs '),'teams':g.teams,'overs':g.overs,
    'phase':board.last.closed?(board.length==2?'final':'break'):'live',
    'status':board.length==2 && board.last.closed?outcome(g,board):board.last.end??'In play',
    if(board.length==2)'target':board.first.runs+1,
    'innings':[for(int i=0;i<board.length;i++)_innings(g,board[i],g.innings[i].team)]};
}

Json _innings(Game g,Score s,int team)=>{'team':g.teams[team],'score':'${s.runs}/${s.wickets}',
  'runs':s.runs,'legalBalls':s.balls,'overs':overText(s.balls),'extras':s.extraRuns,'striker':g.label(s.striker),'bowler':g.label(s.bowler),
  'over':[for(final l in s.deliveries.where((l)=>l.number~/6==(s.deliveries.lastOrNull?.number??0)~/6))l.ball.mark],
  'bat':[for(final e in s.batting.entries){'name':g.label(e.key),'runs':e.value.runs,'balls':e.value.balls,
    'fours':e.value.fours,'sixes':e.value.sixes,'sr':e.value.balls==0?'—':(100*e.value.runs/e.value.balls).toStringAsFixed(1),
    'out':e.value.out==null?(e.key==s.displayStriker || e.key==s.displayPartner?'Not out':'Benched'):[
      e.value.out!.label,if(e.value.fielder!=null)g.label(e.value.fielder!),
      if(e.value.out!=Dismissal.runOut && e.value.dismissedBy!=null)'b ${g.label(e.value.dismissedBy!)}'].join(' · ')}],
  'bowl':[for(final e in s.bowling.entries){'name':g.label(e.key),'overs':overText(e.value.balls),
    'runs':e.value.runs,'wickets':e.value.wickets,'econ':e.value.balls==0?'—':(6*e.value.runs/e.value.balls).toStringAsFixed(2)}]};

/// Publish only explicitly shared scopes. Local writes always finish before this worker runs.
class LiveScores extends ChangeNotifier{
  final MatchArchive archive;
  LiveScores(this.archive);
  final _client=HttpClient()..connectionTimeout=const Duration(seconds:12);
  final _sent=<String,String>{};
  Map<String,String> _links={};
  String uid='',_refresh='',_token='',status='';
  DateTime _expires=DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _timer;
  bool _running=false,_pending=false,_closed=false,backup=false;
  Future<void> _settingsQueue=Future.value();
  bool get configured=>webKey.isNotEmpty && [databaseUrl,hostingUrl].every((s)=>Uri.tryParse(s)?.scheme=='https');
  String? link(String scope){
    final key=_links[scope];
    return key==null || uid.isEmpty?null:Uri.parse(hostingUrl).replace(fragment:'$uid/$key').toString();
  }
  Future<void> load()async{
    final state=jsonDecode(await archive.store.read('cloud-state')??'{}');
    email=state['email']??'';_revision=state['revision']??'';
    if(!configured)return;
    final raw=await archive.store.read('live-settings');
    if(raw!=null){
      final j=jsonDecode(raw);
      _links=Map<String,String>.from(j['links']);backup=j['backup']==true;
    }
    final auth=await archive.store.read('live-auth');
    if(auth!=null){final a=jsonDecode(auth);uid=a['uid'];_refresh=a['refresh'];}
    archive.addListener(schedule);
    schedule();
  }
  Future<void> _settings(Future<void> Function() action){
    final future=_settingsQueue.then((_)=>action());
    _settingsQueue=future.then<void>((_){},onError:(Object _,StackTrace __){});
    return future;
  }
  Future<void> enable(String scope)=>_settings(()async{
    if(!configured)throw StateError('Firebase setup is required. See LIVE.md in the project.');
    final keys={..._links,scope:_links[scope]??randomId()};
    await archive.store.change({'live-settings':jsonEncode({'links':keys,'backup':backup})},[]);
    _links=keys;schedule();
  });
  Future<void> enableBackup()=>_settings(()async{
    await archive.store.change({'live-settings':jsonEncode({'links':_links,'backup':true})},[]);
    backup=true;schedule();
  });
  void schedule(){
    if(_paused || !configured || _closed || (_links.isEmpty && !backup))return;
    _pending=true;
    if(_running)return;
    _timer?.cancel();_timer=Timer(const Duration(milliseconds:250),_drain);
  }
  Future<dynamic> request(String method,Uri uri,[Object? data,bool form=false])async{
    final req=await _client.openUrl(method,uri);
    if(data!=null){
      req.headers.contentType=form?ContentType('application','x-www-form-urlencoded'):ContentType.json;
      req.write(form?data:jsonEncode(data));
    }
    final res=await req.close().timeout(const Duration(seconds:20));
    final body=await utf8.decoder.bind(res).join().timeout(const Duration(seconds:20));
    if(res.statusCode<200 || res.statusCode>=300){
      if(res.statusCode==401)_expires=DateTime.fromMillisecondsSinceEpoch(0);
      throw HttpException('Firebase returned HTTP ${res.statusCode}');
    }
    return body.isEmpty?null:jsonDecode(body);
  }
  Future<void> _authenticate()async{
    if(DateTime.now().isBefore(_expires))return;
    final fresh=_refresh.isEmpty;
    final uri=Uri.https(fresh?'identitytoolkit.googleapis.com':'securetoken.googleapis.com',
      fresh?'/v1/accounts:signUp':'/v1/token',{'key':webKey});
    final a=await request('POST',uri,fresh?{'returnSecureToken':true}:
      Uri(queryParameters:{'grant_type':'refresh_token','refresh_token':_refresh}).query,!fresh);
    final id=(fresh?a['localId']:a['user_id']) as String;
    final refresh=(fresh?a['refreshToken']:a['refresh_token']) as String;
    await archive.store.change({'live-auth':jsonEncode({'uid':id,'refresh':refresh})},[]);
    uid=id;_refresh=refresh;_token=fresh?a['idToken']:a['id_token'];
    _expires=DateTime.now().add(const Duration(minutes:50));
  }
  Future<void> _send(String path,Json fields)async{
    // First send replaces the snapshot to remove stale matches after an offline deletion.
    final first=!_sent.containsKey(path);
    final previous=first?<String,dynamic>{}:jsonDecode(_sent[path]!) as Map<String,dynamic>;
    final delta=<String,dynamic>{for(final e in fields.entries)
      if(jsonEncode(previous[e.key])!=jsonEncode(e.value))e.key:e.value,
      for(final k in previous.keys)if(!fields.containsKey(k))k:null};
    if(!first && delta.isEmpty)return;
    final uri=Uri.parse('${databaseUrl.replaceFirst(RegExp(r"/+$"),"")}/$path.json')
      .replace(queryParameters:{'auth':_token,'print':'silent'});
    await request(first?'PUT':'PATCH',uri,first?fields:delta);
    _sent[path]=jsonEncode(fields);
  }
  Future<void> _drain()async{
    if(_paused || _running || _closed)return;
    _running=true;_pending=false;
    status='Publishing…';notifyListeners();
    bool failed=false;
    try{
      await _authenticate();
      if(backup || _links.isNotEmpty)await _upload();
      for(final e in Map.of(_links).entries){
        final id=e.key;
        final game=archive.games[id];
        final series=archive.tournaments.where((t)=>t.id==id).firstOrNull;
        final ids=game!=null?[id]:[for(final m in archive.matches)if(m.series==id)m.id];
        final stats=playerStats(ids.map((k)=>archive.games[k]!));
        final fields=<String,dynamic>{'title':series?.name??(game?.teams.join(' vs ')??'Scorecard removed'),
          'order':ids,'stats':[for(final s in stats.entries)s.value.row(archive.profiles[s.key]!.name)],
          for(final k in ids)k:{...publicCard(archive.games[k]!),if(series!=null)'matchNumber':series.matchNumbers[k]}};
        await _send('live/$uid/${e.value}',fields);
      }
      status='Published';
    }catch(e){failed=true;status=e is StateError?e.message:'Waiting to sync · check connection and Firebase setup';}
    finally{
      _running=false;
      if(!_closed){
        notifyListeners();
        if(failed){_timer?.cancel();_timer=Timer(const Duration(seconds:15),_drain);}
        else if(_pending)schedule();
      }
    }
  }
  bool _paused=false;
  String email='', _revision='';
  bool get linked=>email.isNotEmpty;
  Future<void> _exclusive(Future<void> Function() action)=>_settings(()async{
    _paused=true;_timer?.cancel();
    while(_running){await Future<void>.delayed(const Duration(milliseconds:50));}
    _uploadBase=null;
    try{return await action();}finally{_paused=false;notifyListeners();schedule();}
  });
  Uri _db(String path)=>Uri.parse('${databaseUrl.replaceFirst(RegExp(r"/+$"),"")}/$path.json')
    .replace(queryParameters:{'auth':_token});
  Future<(Json?,String)> _remote() async {
    await _authenticate();
    final req=await _client.getUrl(_db('private/$uid'));
    req.headers.set('X-Firebase-ETag','true');
    final res=await req.close().timeout(const Duration(seconds:20));
    final text=await utf8.decoder.bind(res).join().timeout(const Duration(seconds:30));
    if(res.statusCode!=200)throw StateError('Cannot read cloud backup (${res.statusCode}).');
    final tag=res.headers.value('etag');
    if(tag==null)throw StateError('Cloud did not provide a revision token.');
    final value=jsonDecode(text);
    return (value==null?null:Map<String,dynamic>.from(value),tag);
  }
  Future<void> _cloudState() => archive.store.change({'cloud-state':jsonEncode({'email':email,'revision':_revision})},[]);
  Future<void> _preserveRemote(Json data)async{
    final key=randomId();
    // Never overwrite a previous snapshot; failure stops the subsequent replacement.
    await request('PUT',_db('recovery/$uid/$key'),{'savedAt':DateTime.now().toIso8601String(),'data':data});
  }
  (Json?,String)? _uploadBase;
  Future<void> _upload({bool explicitlyReplace=false})async{
    final remote=explicitlyReplace?await _remote():(_uploadBase??await _remote());
    final old=remote.$1;
    final records=await archive.exportRecords();
    if(!explicitlyReplace && (old==null ? _revision.isNotEmpty :
        _revision.isEmpty || old['_revision']!=_revision)) {
      throw StateError('Cloud has another revision. Open Cloud account to restore or explicitly publish this device.');
    }
    final settings={'links':_links,'backup':true};
    if(old!=null && !explicitlyReplace &&
        records.entries.every((e)=>old[e.key]==e.value) &&
        old.keys.where((k)=>!k.startsWith('_')).length==records.length &&
        jsonEncode(old['_settings'])==jsonEncode(settings))return;
    if(old!=null && explicitlyReplace)await _preserveRemote(old);
    final revision=randomId();
    final payload=<String,dynamic>{...records,'_revision':revision,
      '_settings':{'links':_links,'backup':true}};
    final req=await _client.putUrl(_db('private/$uid'));
    req.headers.set('if-match',remote.$2);req.headers.set('X-Firebase-ETag','true');req.headers.contentType=ContentType.json;
    req.write(jsonEncode(payload));
    final res=await req.close().timeout(const Duration(seconds:20));
    await res.drain<void>();
    final nextTag=res.headers.value('etag');
    _uploadBase=null;
    if(res.statusCode==412)throw StateError('Another device saved first. Local data is safe; restore the newer cloud version.');
    if(res.statusCode<200 || res.statusCode>=300)throw StateError('Cloud save failed (${res.statusCode}).');
    _uploadBase=nextTag==null?null:(payload,nextTag);
    _revision=revision;await _cloudState();
  }
  Future<void> publishDevice()=>_exclusive(()async{
    await archive.checkpoint('Before explicit cloud upload');
    await _upload(explicitlyReplace:true);
    backup=true;await archive.store.change({'live-settings':jsonEncode({'links':_links,'backup':true})},[]);
    status='Cloud backup saved';schedule();
  });
  Future<void> linkAccount(String address,String password)=>_exclusive(()async{
    await _authenticate();
    final before=uid;
    await archive.checkpoint('Before linking recovery account');
    final auth=await request('POST',Uri.https('identitytoolkit.googleapis.com','/v1/accounts:signUp',{'key':webKey}),
      {'idToken':_token,'email':address.trim(),'password':password,'returnSecureToken':true});
    if(auth['localId']!=before)throw StateError('Account identity changed unexpectedly. Stop and contact support.');
    _token=auth['idToken'];_refresh=auth['refreshToken'];email=address.trim();
    await archive.store.change({'live-auth':jsonEncode({'uid':uid,'refresh':_refresh})},[]);
    await _cloudState();status='Account linked. Your UID and existing links are unchanged.';
  });
  Future<void> signIn(String address,String password)=>_exclusive(()async{
    final auth=await request('POST',Uri.https('identitytoolkit.googleapis.com','/v1/accounts:signInWithPassword',{'key':webKey}),
      {'email':address.trim(),'password':password,'returnSecureToken':true});
    final incoming=auth['localId'] as String;
    if(incoming!=uid && (uid.isNotEmpty || archive.matches.isNotEmpty || archive.profiles.isNotEmpty || archive.tournaments.isNotEmpty))
      throw StateError('This is a different account. Existing device data and authentication were not changed. Use a fresh installation.');
    final same=incoming==uid;
    uid=incoming;_token=auth['idToken'];_refresh=auth['refreshToken'];email=address.trim();
    _expires=DateTime.now().add(const Duration(minutes:50));if(!same)_revision='';
    await archive.store.change({'live-auth':jsonEncode({'uid':uid,'refresh':_refresh})},[]);
    await _cloudState();status='Signed in. Restore the cloud archive before scoring.';
  });
  Future<void> resetPassword(String address)=>request('POST',
    Uri.https('identitytoolkit.googleapis.com','/v1/accounts:sendOobCode',{'key':webKey}),
    {'requestType':'PASSWORD_RESET','email':address.trim()}).then((_){});
  Future<void> restoreCloud([String? snapshot])=>_exclusive(()async{
    final current=await _remote();
    Json? data=current.$1;
    if(snapshot!=null){
      final saved=await request('GET',_db('recovery/$uid/$snapshot'));
      data=saved==null?null:Map<String,dynamic>.from(saved['data']);
    }
    if(data==null)throw StateError('No cloud backup exists for this account.');
    final records=<String,String>{for(final e in data.entries)if(!e.key.startsWith('_') && e.value is String)e.key:e.value as String};
    await archive.restoreRecords(records);
    final settings=data['_settings'];
    if(settings is Map){_links=Map<String,String>.from(settings['links']??{});}
    backup=true;
    // Restoring an old snapshot never automatically overwrites the latest cloud archive.
    _revision=snapshot==null?(data['_revision']??''):'';
    await archive.store.change({'live-settings':jsonEncode({'links':_links,'backup':true})},[]);
    await _cloudState();_sent.clear();status='Restored. Local recovery snapshot retained.';
  });
  Future<Map<String,String>> cloudSnapshots()async{
    await _authenticate();
    final url=_db('recovery/$uid');
    final data=await request('GET',url.replace(queryParameters:{...url.queryParameters,'shallow':'true'}));
    final found=<String,String>{};
    if(data is Map){
      for(final key in data.keys){
        final saved=await request('GET',_db('recovery/$uid/$key/savedAt'));
        found[key as String]=(saved??key).toString();
      }
    }
    return Map.fromEntries(found.entries.toList()..sort((a,b)=>a.value.compareTo(b.value)));
  }
  Future<void> restoreLocal(String key)=>_exclusive(()async{
    final raw=await archive.store.read(key);
    if(raw==null)throw StateError('Snapshot missing.');
    final saved=jsonDecode(raw);
    if(saved['kind']=='match'){await archive.restoreMatchSnapshot(Map<String,dynamic>.from(saved));}
    else{await archive.restoreRecords(Map<String,String>.from(saved['records']));}
    _revision='';await _cloudState();_sent.clear();status='Local snapshot restored. Publish explicitly when ready.';
  });

  @override void dispose(){_closed=true;archive.removeListener(schedule);_timer?.cancel();_client.close(force:true);super.dispose();}
}
