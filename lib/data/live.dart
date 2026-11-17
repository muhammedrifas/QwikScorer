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
  return {'title':g.teams.join(' vs '),'overs':g.overs,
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
    'out':e.value.out==null?(e.key==s.striker || e.key==s.partner?'Not out':'Benched'):[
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
    if(!configured || _closed || (_links.isEmpty && !backup))return;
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
    if(_running || _closed)return;
    _running=true;_pending=false;
    status='Publishing…';notifyListeners();
    bool failed=false;
    try{
      await _authenticate();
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
      if(backup){
        final raw=await archive.store.read('index');
        await _send('private/$uid',{'index':raw,for(final e in archive.games.entries)e.key:jsonEncode(e.value.json)});
      }
      status='Published';
    }catch(e){failed=true;status='Waiting to sync · check connection and Firebase setup';}
    finally{
      _running=false;
      if(!_closed){
        notifyListeners();
        if(failed){_timer?.cancel();_timer=Timer(const Duration(seconds:15),_drain);}
        else if(_pending)schedule();
      }
    }
  }
  @override void dispose(){_closed=true;archive.removeListener(schedule);_timer?.cancel();_client.close(force:true);super.dispose();}
}
