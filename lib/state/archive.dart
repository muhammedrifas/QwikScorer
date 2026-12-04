import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../data/store.dart';
import '../domain/model.dart';
import '../domain/score.dart';
import '../domain/match.dart';
import '../domain/players.dart';

class Tournament {
  final String id, name;
  final List<String> teams;
  final int oversPerInnings;
  final Map<String,int> matchNumbers;
  Tournament(this.id,this.name,Iterable<String> sides,
      {this.oversPerInnings=defaultOvers,Map<String,int> matchNumbers=const {}})
      : teams=List.unmodifiable(sides), matchNumbers=Map.unmodifiable(matchNumbers);
  Tournament copy({List<String>? teams,Map<String,int>? numbers}) =>
      Tournament(id,name,teams??this.teams,oversPerInnings:oversPerInnings,
        matchNumbers:numbers??matchNumbers);
  Tournament numberFixtures(Iterable<String> ids) {
    final numbers={...matchNumbers};
    var last=numbers.values.fold<int>(0,(a,b)=>a>b?a:b);
    for(final id in ids){numbers.putIfAbsent(id,()=>++last);}
    return copy(numbers:numbers);
  }
  List<int>? identify(List<String> names) {
    final slots=names.map((n)=>teams.indexWhere((t)=>t.toLowerCase()==n.toLowerCase())).toList();
    if(teams.length==2 && slots.where((i)=>i<0).length==1){
      final i=slots.indexOf(-1);
      slots[i]=1-slots[1-i];
    }
    return slots.contains(-1) || slots[0]==slots[1]?null:slots;
  }
  Json get json=>{'id':id,'name':name,'teams':teams,'overs':oversPerInnings,'numbers':matchNumbers};
  factory Tournament.read(Json j)=>Tournament(j['id'],j['name'],List<String>.from(j['teams']),
    oversPerInnings:j['overs']??defaultOvers,matchNumbers:Map<String,int>.from(j['numbers']??{}));
}

class MatchItem {
  final String id,title,summary;
  final String? series;
  final int created;
  final bool finished;
  final List<int>? slots;
  final List<String> names;
  MatchItem(this.id,this.series,this.created,this.title,this.summary,this.finished,
      List<String> names,List<int>? slots):names=List.unmodifiable(names),
      slots=slots==null?null:List.unmodifiable(slots);
  factory MatchItem.describe(String id,String? series,int created,Game game,{List<int>? slots}) {
    final board=scores(game);
    final last=board.last;
    final done=board.length==2 && last.closed;
    return MatchItem(id,series,created,game.teams.join(' vs '),done?outcome(game,board):
      '${game.teams[game.innings.last.team]}  ${last.runs}/${last.wickets} · ${overText(last.balls)} ov',done,game.teams,slots);
  }
  Json get json=>{'id':id,'series':series,'created':created,'title':title,'summary':summary,'finished':finished,'names':names,'slots':slots};
  factory MatchItem.read(Json j)=>MatchItem(j['id'],j['series'],j['created'],j['title'],j['summary'],j['finished'],
    List<String>.from(j['names']??[]),j['slots']==null?null:List<int>.from(j['slots']));
}

class MatchArchive extends ChangeNotifier {
  final LocalStore store;
  List<MatchItem> matches=const [];
  List<Tournament> tournaments=const [];
  Future<void> _tail=Future.value();
  MatchArchive(this.store);

  Map<String,Profile> profiles={};
  Map<String,List<String>> squads={};
  final games=<String,Game>{};
  static String squadKey(String series,int slot)=>'$series/$slot';
  Iterable<Game> scoped(String? series)=>matches.where((m)=>series==null || m.series==series).map((m)=>games[m.id]!);
  List<Profile> frequent(String search){
    final count=<String,int>{};
    for(final game in games.values){
      for(final id in game.players.values.map((p)=>p.profile).whereType<String>().toSet()){
        count.update(id,(n)=>n+1,ifAbsent:()=>1);
      }
    }
    final found=profiles.values.where((p)=>!p.removed && nameKey(p.name).contains(nameKey(search))).toList()
      ..sort((a,b){final cmp=(count[b.id]??0).compareTo(count[a.id]??0);
        return cmp==0?nameKey(a.name).compareTo(nameKey(b.name)):cmp;});
    return found;
  }
  Profile? named(String name)=>profiles.values.where((p)=>nameKey(p.name)==nameKey(name)).firstOrNull;
  Future<void> editProfile(String name,{String? id,bool removed=false})=>_ordered(() async{
    final clean=cleanName(name);
    if(clean.isEmpty || clean.length>64)throw ArgumentError('Enter a name of 1–64 characters.');
    final existing=named(clean);
    if(existing!=null && existing.id!=id)throw ArgumentError('A player named ${existing.name} already exists.');
    final person=Profile(id??randomId(),clean,removed);
    final people={...profiles,person.id:person};
    final changed=<String,String>{};
    for(final e in games.entries){
      if(e.value.players.values.any((p)=>p.profile==person.id && p.name!=clean)){
        changed[e.key]=jsonEncode(e.value.copy(players:{for(final p in e.value.players.values)
          p.id:p.profile==person.id?p.rename(clean):p}).json);
      }
    }
    await _commit(matches,tournaments,people:people,writes:changed);
  });
  Future<void> teamRoster(
  String series,
  int slot,
  List<String> members,
) => _ordered(() async {
  final tournament = tournaments.firstWhere((t) => t.id == series);

  if (slot < 0 ||
      slot >= tournament.teams.length ||
      members.any((id) => !profiles.containsKey(id))) {
    throw ArgumentError('Unknown team or player.');
  }

  final key = squadKey(series, slot);
  final previous = (squads[key] ?? <String>[]).toSet();
  final selected = members.toSet();
  final added = selected.difference(previous);
  final removed = previous.difference(selected);
  final writes = <String, String>{};

  for (final item in matches.where((m) =>
      m.series == series &&
      !m.finished &&
      m.slots?.contains(slot) == true)) {
    final side = item.slots!.indexOf(slot);
    final game = games[item.id]!;
    final squad = Squad(game.players);
    final locked = rosterLocks(game);

    final departing = squad.players.values
        .where((p) => p.team == side && removed.contains(p.profile))
        .toList();

    for (final p in departing) {
      if (locked.contains(p.id)) {
        throw ArgumentError(
          '${p.label} is selected or referenced in an ongoing match. '
          'Replace an unused opening player before removing them.',
        );
      }
      squad.players.remove(p.id);
    }

    for (final id in added) {
      if (squad.players.values.any((p) => p.profile == id)) continue;

      final profile = profiles[id]!;
      final local = squad.add(side, 'Player', profile.name);
      squad.players[local] = Player(
        local, side, squad.players[local]!.fallback, profile.name, id,
      );
    }

    writes[item.id] = jsonEncode(
      game.copy(players: squad.players).json,
    );
  }

  await _commit(
    matches,
    tournaments,
    rosters: {...squads, key: selected.toList()},
    writes: writes,
  );
});
  Game withTeamRoster(Game game,Tournament t,List<int> slots){
    final squad=Squad(game.players);
    for(int team=0;team<2;team++){
      for(final id in squads[squadKey(t.id,slots[team])]??const <String>[]){
        final person=profiles[id];
        if(person!=null && !person.removed && !squad.players.values.any((p)=>nameKey(p.name)==nameKey(person.name))){
          final local=squad.add(team,'Player',person.name);
          squad.players[local]=Player(local,team,squad.players[local]!.fallback,person.name,id);
        }
      }
    }
    return game.copy(players:squad.players);
  }

  Future<T> _ordered<T>(Future<T> Function() action) {
    final result=_tail.then((_)=>action());
    _tail=result.then<void>((_) {},onError:(Object _,StackTrace __) {});
    return result;
  }
  Future<void> _commit(List<MatchItem> items,List<Tournament> series,
      {Map<String,String> writes=const {}, List<String> deletes=const [],
       Map<String,Profile>? people,Map<String,List<String>>? rosters}) async {
    final directory={...(people??profiles)};
    final byName={for(final p in directory.values)nameKey(p.name):p};
    final rosterMap={...(rosters??squads)}..removeWhere((k,v)=>!series.any((t)=>k.startsWith('${t.id}/')));
    final updated=<String,Game>{};
    final records=<String,String>{};
    for(final e in writes.entries){
      final game=Game.read(jsonDecode(e.value));
      final players=<String,Player>{};
      final item=items.firstWhere((m)=>m.id==e.key);
      final seen=<String,int>{};
      for(final p in game.players.values){
        if(p.name.trim().isEmpty){players[p.id]=p;continue;}
        final profile=directory[p.profile]??byName[nameKey(p.name)]??Profile(randomId(),cleanName(p.name));
        // Old releases allowed namesakes inside one match. Keep both statistics in migration.
        final count=seen.update(profile.id,(n)=>n+1,ifAbsent:()=>1);
        final previousCount=games[e.key]?.players.values.where((v)=>v.profile==profile.id).length??0;
        if(count>1 && !migrating && count>previousCount){
          throw ArgumentError('${profile.name} already exists in this match. Select the existing player.');
        }
        directory[profile.id]=profile;
        byName[nameKey(profile.name)]=profile;
        players[p.id]=Player(p.id,p.team,p.fallback,profile.name,profile.id);
        if(item.series!=null && item.slots!=null && !profile.removed){
          final key=squadKey(item.series!,item.slots![p.team]);
          final members=rosterMap[key]??const <String>[];
          final newlyAdded=games[e.key]?.players.values.any((v)=>v.profile==profile.id && v.team==p.team)!=true;
          if(newlyAdded && !members.contains(profile.id))rosterMap[key]=[...members,profile.id];
        }
      }
      final linked=game.copy(players:players);
      updated[e.key]=linked;
      records[e.key]=jsonEncode(linked.json);
    }
    final index=jsonEncode({'version':3,'profiles':[for(final p in directory.values)p.json],
      'teams':rosterMap,'matches':[for(final m in items)m.json],'tournaments':[for(final t in series)t.json]});
    await store.change({...records,'index':index},deletes);
    profiles=directory;
    squads=rosterMap;
    games.addAll(updated);
    for(final id in deletes){games.remove(id);}
    matches=List.unmodifiable(items);
    tournaments=List.unmodifiable(series);
    notifyListeners();
  }
  Future<Map<String,String>> exportRecords() async {
    await _tail;
    final raw=await store.read('index');
    return {'index':raw??'{}',for(final e in games.entries)e.key:jsonEncode(e.value.json)};
  }
  Future<void> checkpoint(String reason) async {
    final records=await exportRecords();
    final keys=List<String>.from(jsonDecode(await store.read('recovery-list')??'[]'));
    final key='recovery-${randomId()}';
    await store.change({key:jsonEncode({'reason':reason,'time':DateTime.now().toIso8601String(),'records':records}),
      'recovery-list':jsonEncode([...keys,key])},[]);
  }
  Future<void> checkpointMatch(String id) => _ordered(()async{
    final game=games[id];
    if(game==null)throw StateError('Match no longer exists.');
    final keys=List<String>.from(jsonDecode(await store.read('recovery-list')??'[]'));
    final own=<String>[];
    for(final key in keys){
      final raw=await store.read(key);
      if(raw!=null){final saved=jsonDecode(raw);if(saved['kind']=='match' && saved['matchId']==id)own.add(key);}
    }
    final expired=own.take(own.length>=10?own.length-9:0).toList();
    final key='recovery-${randomId()}';
    await store.change({key:jsonEncode({'kind':'match','matchId':id,'game':game.json,
      'reason':'Before editing ${game.teams.join(' vs ')}','time':DateTime.now().toIso8601String()}),
      'recovery-list':jsonEncode([...keys.where((k)=>!expired.contains(k)),key])},expired);
  });
  Future<void> restoreMatchSnapshot(Json saved)async{
    final id=saved['matchId'] as String;
    if(!games.containsKey(id))throw StateError('This match was deleted. Use an archive recovery snapshot to recover deleted matches.');
    final game=Game.read(Map<String,dynamic>.from(saved['game']));
    validateSavedMatch(game);
    if(game.players.values.any((p)=>p.profile!=null && !profiles.containsKey(p.profile)))
      throw StateError('Player profiles are missing. Restore the matching archive snapshot instead.');
    await checkpointMatch(id);
    await update(id,game);
  }
  Future<void> restoreRecords(Map<String,String> records) async {
    final index=jsonDecode(records['index']??'null');
    if(index is! Map || index['version']!=3)throw const FormatException('Unsupported backup index');
    final items=(index['matches'] as List).map((v)=>MatchItem.read(v)).toList();
    final people={for(final p in index['profiles'] as List) p['id'] as String};
    for(final item in items){
      final raw=records[item.id];
      if(raw==null)throw const FormatException('Incomplete backup');
      final game=Game.read(jsonDecode(raw));validateSavedMatch(game);
      if(game.players.values.any((p)=>p.profile!=null && !people.contains(p.profile)))
        throw const FormatException('Backup has missing players');
    }
    for(final t in index['tournaments'] as List){Tournament.read(t);}
    await checkpoint('Before cloud/recovery restore');
    await _ordered(()async{
      await store.change({'index':records['index']!,for(final m in items)m.id:records[m.id]!},[]);
      games.clear();
      await load();notifyListeners();
    });
  }
  bool migrating=false;
  Future<void> load() async {
    final raw=await store.read('index');
    if(raw!=null){
      final j=jsonDecode(raw);
      if(j['version']!=1 && j['version']!=2 && j['version']!=3) throw const FormatException('Unsupported archive');
      matches=List.unmodifiable((j['matches'] as List).map((v)=>MatchItem.read(v)));
      tournaments=List.unmodifiable((j['tournaments'] as List).map((v)=>Tournament.read(v)));
      profiles={for(final v in (j['profiles']??[]))v['id'] as String:Profile.read(v)};
      squads={for(final e in Map<String,dynamic>.from(j['teams']??{}).entries)e.key:List<String>.from(e.value)};
      for(final m in matches){games[m.id]=await _read(m.id);}
      var assigned=false;
      tournaments=[for(final t in tournaments) (() {
        final missing=matches.where((m)=>m.series==t.id && !t.matchNumbers.containsKey(m.id)).toList()
          ..sort((a,b){final order=a.created.compareTo(b.created);return order==0?a.id.compareTo(b.id):order;});
        if(missing.isEmpty)return t;
        assigned=true;
        return t.numberFixtures(missing.map((m)=>m.id));
      })()];
      if(assigned && j['version']==3)await _commit(matches,tournaments);
      if(j['version']!=3){
        migrating=true;
        try{
          if(j['version']==1){await _upgradeTeamLinks();}
          else await _commit(matches,tournaments,writes:{for(final e in games.entries)e.key:jsonEncode(e.value.json)});
        }finally{migrating=false;}
      }
      return;
    }
    final legacy=await store.legacy();
    if(legacy==null){ await _commit([],[]); return; }
    final game=Game.read(jsonDecode(legacy));
    validateSavedMatch(game);
    migrating=true;
    try{await create(game);}finally{migrating=false;}
  }
  String _id(String prefix) {
    var n=DateTime.now().microsecondsSinceEpoch;
    while(matches.any((m)=>m.id=='$prefix$n') || tournaments.any((t)=>t.id=='$prefix$n')) { n++; }
    return '$prefix$n';
  }
  Future<MatchItem> create(Game game,{String? series})=>_ordered(() async {
    if(series!=null && !tournaments.any((t)=>t.id==series)) throw StateError('Tournament was removed');
    final slots=series==null?null:tournaments.firstWhere((t)=>t.id==series).identify(game.teams);
    if(series!=null && slots==null)throw StateError('Choose two tournament teams');
    final item=MatchItem.describe(_id('m'),series,DateTime.now().millisecondsSinceEpoch,game,slots:slots);
    final numbered=[for(final t in tournaments) if(t.id==series)t.numberFixtures([item.id]) else t];
    await _commit([item,...matches],numbered,writes:{item.id:jsonEncode(game.json)});
    return item;
  });
  Future<Game> open(String id) async {
    await _tail;
    return _read(id);
  }
  Future<Game> _read(String id) async {
    final raw=await store.read(id);
    if(raw==null) throw StateError('Missing match');
    final game=Game.read(jsonDecode(raw));
    validateSavedMatch(game);
    return game;
  }
  Future<void> _upgradeTeamLinks() async {
    final items=<MatchItem>[];
    final games=<String,Game>{};
    final proposals=<String,Map<int,Set<String>>>{};
    for(final old in matches){
      final game=await _read(old.id);
      games[old.id]=game;
      final t=tournaments.where((t)=>t.id==old.series).firstOrNull;
      final slots=t?.identify(game.teams);
      if(t!=null && slots!=null){
        for(var side=0;side<2;side++){
          final slot=slots[side];
          if(game.teams[side]!=t.teams[slot]){
            final bySlot=proposals.putIfAbsent(t.id,()=>{});
            bySlot.putIfAbsent(slot,()=> <String>{}).add(game.teams[side]);
          }
        }
      }
      items.add(MatchItem.describe(old.id,old.series,old.created,game,slots:slots));
    }
    final writes=<String,String>{};
    final series=<Tournament>[];
    for(final t in tournaments){
      final names=[...t.teams];
      proposals[t.id]?.forEach((slot,choices){if(choices.length==1)names[slot]=choices.single;});
      final accepted=names.map((s)=>s.toLowerCase()).toSet().length==names.length;
      final revised=t.copy(teams:accepted?names:t.teams);
      series.add(revised);
      for(var i=0;i<items.length;i++){
        final item=items[i];
        if(item.series!=t.id || item.slots==null)continue;
        final linked=[for(final slot in item.slots!)revised.teams[slot]];
        // Preserve a conflicting legacy name for manual reconciliation on open.
        if(!accepted || item.slots!.any((slot)=>(proposals[t.id]?[slot]?.length??0)>1)){
          items[i]=MatchItem.describe(item.id,t.id,item.created,games[item.id]!);
        }else if(!listEquals(item.names,linked)){
          final updated=games[item.id]!.copy(teams:linked);
          writes[item.id]=jsonEncode(updated.json);
          items[i]=MatchItem.describe(item.id,t.id,item.created,updated,slots:item.slots);
        }
      }
    }
    await _commit(items,series,writes:{for(final e in games.entries)e.key:jsonEncode(e.value.json),...writes});
  }

  Future<void> update(String id,Game game,{List<int>? link})=>_ordered(() async {
    final old=matches.firstWhere((m)=>m.id==id);
    final slots=link??old.slots;
    final item=MatchItem.describe(id,old.series,old.created,game,slots:slots);
    final items=[for(final m in matches) if(m.id==id)item else m];
    final writes={id:jsonEncode(game.json)};
    var series=tournaments;
    if(old.series!=null && slots!=null && (link!=null || !listEquals(game.teams,old.names))){
      final t=series.firstWhere((t)=>t.id==old.series);
      if(slots.length!=2 || slots.toSet().length!=2 || slots.any((s)=>s<0 || s>=t.teams.length)){
        throw ArgumentError('Choose two different tournament teams.');
      }
      final names=[...t.teams];
      for(var i=0;i<2;i++){names[slots[i]]=game.teams[i];}
      if(names.map((s)=>s.trim().toLowerCase()).toSet().length!=names.length){
        throw ArgumentError('Each tournament team needs a distinct name.');
      }
      series=[for(final other in tournaments) if(other.id==t.id)t.copy(teams:names) else other];
      for(var i=0;i<items.length;i++){
        final m=items[i];
        if(m.id==id || m.series!=t.id || m.slots==null)continue;
        final labels=[for(final slot in m.slots!)names[slot]];
        if(listEquals(labels,m.names))continue;
        final revised=(await _read(m.id)).copy(teams:labels);
        items[i]=MatchItem.describe(m.id,t.id,m.created,revised,slots:m.slots);
        writes[m.id]=jsonEncode(revised.json);
      }
    }
    await _commit(items,series,writes:writes);
  });
  Future<Tournament> tournament(String name,List<String> teams,{int oversPerInnings=defaultOvers})=>_ordered(() async {
    if(oversPerInnings<1 || oversPerInnings>999)throw ArgumentError('Choose 1–999 overs.');
    if(teams.length<2 || teams.map((v)=>v.trim().toLowerCase()).toSet().length!=teams.length ||
        teams.any((v)=>v.trim().isEmpty)) throw ArgumentError('Choose distinct teams');
    final t=Tournament(_id('s'),name.trim().isEmpty?'Series ${tournaments.length+1}':name.trim(),teams,oversPerInnings:oversPerInnings);
    await _commit(matches,[t,...tournaments]);
    return t;
  });
  Future<void> deleteMatch(String id)=>_ordered(()=>_commit(
    matches.where((m)=>m.id!=id).toList(),tournaments,deletes:[id]));
  Future<void> deleteSeries(String id)=>_ordered(()=>_commit(
    matches.where((m)=>m.series!=id).toList(),tournaments.where((t)=>t.id!=id).toList(),
    deletes:[for(final m in matches) if(m.series==id)m.id]));
}
