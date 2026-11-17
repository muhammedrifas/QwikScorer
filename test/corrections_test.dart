import 'dart:convert';
import 'package:crease/domain/match.dart';
import 'package:crease/domain/model.dart';
import 'package:crease/domain/score.dart';
import 'package:crease/state/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'memory_store.dart';

void main(){
  test('an over correction includes illegal balls and wickets; a cut is prospective',(){
    var g=addRoster(newGame(),1,'Lea, Kai');
    final original=g.innings.first.bowler;
    final ids=g.players.values.where((p)=>p.name.isNotEmpty).map((p)=>p.id).toList();
    for(int i=0;i<6;i++){g=append(g,const Ball(BallType.bat,0));}
    g=append(g,ChangeBowler(original));
    g=append(g,const Ball(BallType.wide,1));
    g=append(g,const Ball(BallType.noBall,4));
    g=append(g,ChangeBowler(ids.last));
    g=append(g,const Ball(BallType.bat,0,wicket:Dismissal.caught));
    final before=scores(g).last;
    g=append(g,CorrectOver(1,ids.first));
    final revised=scores(Game.read(jsonDecode(jsonEncode(g.json)))).last;
    expect(revised.deliveries.take(6).every((e)=>e.bowler==original),isTrue);
    expect(revised.deliveries.skip(6).every((e)=>e.bowler==ids.first),isTrue);
    expect(revised.batting[revised.deliveries.last.dismissed]!.dismissedBy,ids.first);
    expect([revised.runs,revised.balls,revised.wickets],[before.runs,before.balls,before.wickets]);
    g=append(g,ChangeBowler(ids.last));
    g=append(g,const Ball(BallType.bat,2));
    expect(scores(g).last.bowling[ids.first]!.runs,7);
    expect(scores(g).last.bowling[ids.last]!.runs,2);
    final undo=scores(undoBall(undoBall(g))).last;
    expect(undo.bowling[ids.first]!.runs,7);
    expect(undo.wickets,0);
  });

  test('correcting a completed over preserves its break',(){
    var g=addRoster(newGame(),1,'Lea');
    final id=g.players.values.last.id;
    for(int i=0;i<6;i++){g=append(g,const Ball(BallType.bat,0));}
    g=append(g,CorrectOver(0,id));
    expect(scores(g).last.awaitingBowler,isTrue);
    expect(scores(undoBall(g)).last.bowling[id]!.balls,5);
    g=append(g,const Declare());
    g=append(g,CorrectOver(0,id));
    expect(scores(reopen(g)).last.closed,isFalse);
  });

  test('replacing a returning batter transfers only the current stint',(){
    var g=addRoster(newGame(),0,'New opener, Reserve');
    final old=g.innings.first.first;
    final named=g.players.values.where((p)=>p.name.isNotEmpty).toList();
    g=append(g,const Ball(BallType.bat,4));
    g=append(g,Bench(false,named.last.id));
    g=append(g,const Ball(BallType.bat,2));
    g=append(g,Bench(false,old));
    g=append(g,const Ball(BallType.bat,6));
    g=append(g,CorrectBatter(old,named.first.id));
    final s=scores(Game.read(jsonDecode(jsonEncode(g.json)))).last;
    expect(s.runs,12);
    expect(s.batting[old]!.runs,4);
    expect(s.batting[named.last.id]!.runs,2);
    expect(s.batting[named.first.id]!.runs,6);
    expect(s.deliveries.last.striker,named.first.id);
    expect(scores(undoBall(g)).last.striker,named.first.id);
  });

  test('correction of incoming batter retains wicket and striker history',(){
    var g=addRoster(newGame(),0,'Wrong, Right');
    final names=g.players.values.where((p)=>p.name.isNotEmpty).toList();
    final out=g.innings.first.first;
    g=append(g,Ball(BallType.bat,0,wicket:Dismissal.bowled,next:names.first.id));
    g=append(g,const Ball(BallType.bat,3));
    g=append(g,CorrectBatter(names.first.id,names.last.id));
    final s=scores(g).last;
    expect(s.batting[out]!.out,Dismissal.bowled);
    expect(s.batting.containsKey(names.first.id),isFalse);
    expect(s.batting[names.last.id]!.runs,3);
    expect(s.partner,names.last.id);
  });

  test('team rename follows fixture slots across reversed fixtures and restart',() async{
    final store=MemoryStore();
    final a=MatchArchive(store);
    await a.load();
    final cup=await a.tournament('Cup',['Team 1','Team 2','Team 3']);
    final first=await a.create(newGame().copy(teams:['Team 3','Team 1']),series:cup.id);
    final second=await a.create(newGame().copy(teams:['Team 2','Team 3']),series:cup.id);
    final renamed=(await a.open(first.id)).copy(teams:['Lions','Owls']);
    store.fail=true;
    await expectLater(a.update(first.id,renamed),throwsStateError);
    expect(a.tournaments.single.teams,cup.teams);
    store.fail=false;
    await a.update(first.id,renamed);
    final restored=MatchArchive(store);
    await restored.load();
    expect(restored.tournaments.single.teams,['Owls','Team 2','Lions']);
    expect((await restored.open(second.id)).teams,['Team 2','Lions']);
    expect(restored.matches.first.title,'Team 2 vs Lions');
    await expectLater(restored.update(first.id,renamed.copy(teams:['Team 2','Owls'])),throwsArgumentError);
  });

  test('unambiguous legacy team rename is imported and preserved',() async {
    final store=MemoryStore();
    final game=newGame().copy(teams:['Team 2','Falcons']);
    store.records['m1']=jsonEncode(game.json);
    store.records['index']=jsonEncode({'version':1,'matches':[{
      'id':'m1','title':'Team 2 vs Falcons','summary':'0/0','series':'s1','created':1,'finished':false}],
      'tournaments':[{'id':'s1','name':'Cup','teams':['Team 1','Team 2']}]});
    final a=MatchArchive(store);
    await a.load();
    expect(a.tournaments.single.teams,['Falcons','Team 2']);
    expect(a.matches.single.slots,[1,0]);
  });
}
