import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:crease/state/archive.dart';
import 'package:crease/domain/match.dart';
import 'package:crease/domain/model.dart';
import 'package:crease/domain/score.dart';
import 'memory_store.dart';

void main(){
  test('legacy migration is atomic and deleting the imported match is permanent',() async {
    final store=MemoryStore()..old=jsonEncode(append(newGame(),const Ball(BallType.bat,4)).json);
    final archive=MatchArchive(store);
    store.fail=true;
    await expectLater(archive.load(),throwsStateError);
    expect(store.records,isEmpty);
    store.fail=false;
    await archive.load();
    final id=archive.matches.single.id;
    expect(scores(await archive.open(id)).single.runs,4);
    await archive.deleteMatch(id);
    final reopened=MatchArchive(store);
    await reopened.load();
    expect(reopened.matches,isEmpty);
  });
  test('finished match, fresh rematch and series deletion are isolated',() async {
    final store=MemoryStore();
    final archive=MatchArchive(store);
    await archive.load();
    final standalone=await archive.create(newGame());
    final cup=await archive.tournament('Sunday cup',['East','West','South']);
    final game=append(chase(append(newGame().copy(teams:['East','West']),const Declare())),const Ball(BallType.bat,1));
    final original=await archive.create(game,series:cup.id);
    final rematch=await archive.create(newGame(previous:game,first:1),series:cup.id);
    expect(original.finished,isTrue);
    expect(rematch.finished,isFalse);
    expect((await archive.open(original.id)).json,game.json);
    expect(scores(await archive.open(rematch.id)).last.runs,0);
    store.fail=true;
    await expectLater(archive.deleteSeries(cup.id),throwsStateError);
    expect(archive.matches.length,3);
    store.fail=false;
    await archive.deleteMatch(rematch.id);
    expect(archive.matches.length,2);
    await archive.deleteSeries(cup.id);
    expect(archive.matches.single.id,standalone.id);
    expect(store.records.keys,unorderedEquals(['index',standalone.id]));
  });
  test('over break survives restore and clears only after a bowler decision or undo',(){
    var g=newGame();
    for(int i=0;i<5;i++){g=append(g,const Ball(BallType.bat,0));}
    g=append(g,const Ball(BallType.wide,0));
    expect(scores(g).last.awaitingBowler,isFalse);
    g=append(g,const Ball(BallType.bat,0));
    final s=scores(Game.read(jsonDecode(jsonEncode(g.json)))).last;
    expect(s.awaitingBowler,isTrue);
    expect(scores(append(g,ChangeBowler(s.bowler))).last.awaitingBowler,isFalse);
    expect(scores(undoBall(g)).last.awaitingBowler,isFalse);
  });
  test('selecting openers replaces the scorecard lineup without phantom batters',(){
    var g=addRoster(newGame(),0,'Maya, Asha\nMaya');
    final names=g.players.values.where((p)=>p.name.isNotEmpty).toList();
    expect(names.length,2);
    g=setOpener(g,false,names.first.id,g.players);
    g=setOpener(g,true,names.last.id,g.players);
    g=setOpener(g,false,names.last.id,g.players);
    final s=scores(g).single;
    expect(s.striker,names.last.id);
    expect(s.partner,names.first.id);
    expect(s.batting.length,2);
    expect(s.deliveries,isEmpty);
  });
  test('assisted final wicket preserves survivor, fielder identity and undo',(){
    var g=addRoster(newGame(),1,'Nina');
    final id=g.players.values.singleWhere((p)=>p.name=='Nina').id;
    final striker=g.innings.first.first;
    g=append(g,Ball(BallType.bat,0,wicket:Dismissal.caught,allOut:true,fielder:id));
    g=g.copy(players:{...g.players,id:g.players[id]!.rename('Neena')});
    validateSavedMatch(g);
    final s=scores(Game.read(jsonDecode(jsonEncode(g.json)))).last;
    expect(s.end,'All out');
    expect(s.wickets,1);
    expect(g.label(s.batting[striker]!.fielder!),'Neena');
    expect(s.batting[g.innings.first.second]!.out,isNull);
    final previous=scores(undoBall(g)).last;
    expect(previous.closed,isFalse);
    expect(previous.wickets,0);
  });
}
