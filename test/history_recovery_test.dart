import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:crease/domain/history.dart';
import 'package:crease/domain/match.dart';
import 'package:crease/domain/model.dart';
import 'package:crease/domain/players.dart';
import 'package:crease/domain/score.dart';
import 'package:crease/state/archive.dart';
import 'memory_store.dart';

void main(){
  test('bulk bowler change affects whole over including extras, not prior over',(){
    var g=addRoster(newGame(),1,'Correct bowler');
    final next=g.players.values.firstWhere((p)=>p.name=='Correct bowler').id;
    for(var n=0;n<6;n++){g=append(g,const Ball(BallType.bat,0));}
    g=append(g,const Ball(BallType.wide,0));
    g=append(g,const Ball(BallType.bat,2));
    g=append(g,const Ball(BallType.noBall,1));
    g=append(g,const Ball(BallType.bat,4));
    final before=scores(g).first;
    final edited=editHistoricalBall(g,0,7,Ball(BallType.bat,2,creditedBowler:next),bowlerScope:BowlerEditScope.wholeOver);
    final after=scores(edited).first;
    expect(after.deliveries.take(6).map((l)=>l.bowler),before.deliveries.take(6).map((l)=>l.bowler));
    expect(after.deliveries.skip(6).every((l)=>l.bowler==next),isTrue);
    expect([after.runs,after.balls,after.wickets],[before.runs,before.balls,before.wickets]);
    expect(after.bowling[next]!.runs,9);
  });
  test('remaining scope respects old bowler and spell stops at a change',(){
    var g=addRoster(newGame(),1,'Other');
    final first=g.innings.first.bowler;
    final other=g.players.values.firstWhere((p)=>p.name=='Other').id;
    g=append(g,const Ball(BallType.bat,0));
    g=append(g,const Ball(BallType.bat,0));
    g=append(g,ChangeBowler(other));g=append(g,const Ball(BallType.bat,0));
    g=append(g,ChangeBowler(first));g=append(g,const Ball(BallType.bat,0));
    final lines=scores(g).first.deliveries;
    expect(bowlerScopeDeliveries(lines,1,BowlerEditScope.spell),{1});
    expect(bowlerScopeDeliveries(lines,1,BowlerEditScope.remainingInnings),{1,3});
    expect(bowlerScopeDeliveries(lines,1,BowlerEditScope.ball),{1});
  });
  test('match checkpoints stay bounded without pruning full archive snapshots',()async{
    final store=MemoryStore(),archive=MatchArchive(MemoryStore());
    final local=MatchArchive(store);await local.load();await archive.load();
    final item=await local.create(newGame());
    await local.checkpoint('Keep this full archive');
    final legacy=List<String>.from(jsonDecode(store.records['recovery-list']!)).single;
    for(var n=0;n<12;n++){await local.checkpointMatch(item.id);}
    final keys=List<String>.from(jsonDecode(store.records['recovery-list']!));
    expect(keys.length,11);expect(keys,contains(legacy));
    final snapshot=Map<String,dynamic>.from(jsonDecode(store.records[keys.last]!));
    expect(snapshot.containsKey('records'),isFalse);
    await local.update(item.id,append(newGame(),const Ball(BallType.bat,4)));
    await local.restoreMatchSnapshot(snapshot);
    expect(scores(local.games[item.id]!).first.runs,0);
  });
  test('completed first innings attribution survives save and updates figures',(){
    var g=addRoster(addRoster(newGame(),0,'Alice'),1,'Bob');
    final a=g.players.values.firstWhere((p)=>p.name=='Alice').id;
    final b=g.players.values.firstWhere((p)=>p.name=='Bob').id;
    final original=g.innings.first;
    g=append(g,const Ball(BallType.bat,4));g=append(g,const Declare());
    g=chase(g);g=append(g,const Ball(BallType.bat,6));
    final changed=correctHistoricalPlayer(g,0,original.first,a,bowling:false);
    final both=correctHistoricalPlayer(changed,0,original.bowler,b,bowling:true);
    final replay=scores(Game.read(jsonDecode(jsonEncode(both.json))));
    expect(replay.first.batting[a]!.runs,4);
    expect(replay.first.bowling[b]!.runs,4);
    expect(replay.last.closed,isTrue);
    expect(replay.first.deliveries.single.striker,a);
    expect(scores(g).first.deliveries.single.striker,original.first);
  });
  test('editing a ball updates extras and persists attribution',(){
    var g=append(newGame(),const Ball(BallType.bat,0));
    final bowler=g.innings.first.bowler;
    g=editHistoricalBall(g,0,0,Ball(BallType.noBall,4,creditedBowler:bowler));
    final s=scores(g).first;
    expect([s.runs,s.balls,s.extraRuns],[5,0,1]);
    expect(s.batting[g.innings.first.first]!.balls,1);
    expect(s.bowling[bowler]!.runs,5);
  });
  test('invalid historical edit cannot truncate later deliveries',(){
    var g=append(newGame(),const Ball(BallType.bat,0));
    g=append(g,const Ball(BallType.bat,0));
    expect(()=>editHistoricalBall(g,0,0,const Ball(BallType.bat,0,wicket:Dismissal.bowled,allOut:true)),throwsStateError);
    expect(scores(g).first.deliveries.length,2);
  });
  test('ties use cricket figures before names',(){
    final a=Figures()..runs=20..balls=10..batInnings=2;
    final b=Figures()..runs=20..balls=20..batInnings=1;
    expect(compareFigures(a,b,true),lessThan(0));
    a.wickets=2;a.legal=12;a.conceded=8;
    b.wickets=2;b.legal=12;b.conceded=12;
    expect(compareFigures(a,b,false),lessThan(0));
  });
  test('restore validates before writes and retains local snapshot',()async{
    final store=MemoryStore(),archive=MatchArchive(MemoryStore());
    final local=MatchArchive(store);await local.load();await archive.load();
    final old=await local.create(append(newGame(),const Ball(BallType.bat,4)));
    final remote=await archive.create(append(newGame(),const Ball(BallType.bat,6)));
    final records=await archive.exportRecords();
    final before=await local.exportRecords();
    await expectLater(local.restoreRecords({'index':records['index']!}),throwsFormatException);
    await local.restoreRecords(records);
    expect(local.matches.single.id,remote.id);
    final keys=List<String>.from(jsonDecode(store.records['recovery-list']!));
    final snapshot=jsonDecode(store.records[keys.last]!);
    expect(snapshot['records'][old.id],before[old.id]);
  });
}
