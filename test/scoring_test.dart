import 'dart:convert';
import 'dart:math';
import 'package:crease/domain/match.dart';
import 'package:crease/domain/model.dart';
import 'package:crease/domain/score.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Game sequence(List<Play> plays) => plays.fold(newGame(), (g, e) => append(g, e));
  Score current(Game g) => scores(g).last;

  test('new match needs no setup and has the requested three players', () {
    final g = newGame();
    expect(g.players.values.map((p) => p.label), ['Batter 1','Batter 2','Bowler 1']);
    expect(current(g).balls, 0);
  });

  test('wide charges every run to the bowler and rotates for physical runs only', () {
    final g = sequence([const Ball(BallType.wide, 1)]);
    final s = current(g);
    expect([s.runs,s.extraRuns,s.balls], [2,2,0]);
    expect(s.bowling[s.bowler]!.runs, 2);
    expect(s.batting[g.innings.first.first]!.balls, 0);
    expect(s.striker, g.innings.first.second);
  });

  test('no-ball bat runs count as faced and separate from the fixed extra', () {
    final s = current(sequence([const Ball(BallType.noBall, 4), const Ball(BallType.noBall, 0)]));
    expect([s.runs,s.extraRuns,s.balls], [6,2,0]);
    expect([s.batting[s.striker]!.runs,s.batting[s.striker]!.balls], [4,2]);
    expect(s.bowling[s.bowler]!.runs, 6);
  });

  test('byes count as a ball faced but leave bowling runs untouched', () {
    final s = current(sequence([const Ball(BallType.bye, 3)]));
    expect([s.runs,s.balls,s.extraRuns,s.bowling[s.bowler]!.runs], [3,1,3,0]);
    expect(s.batting[s.partner]!.balls, 1);
  });

  test('rebowling rule is captured per delivery', () {
    final g = sequence([const Ball(BallType.wide,0),const Ball(BallType.wide,0,rebowl:false),
      const Ball(BallType.noBall,1,rebowl:false)]);
    final s = current(g.copy(rebowl:false));
    expect([s.balls,s.runs,s.extraRuns,s.bowling[s.bowler]!.balls],[2,4,3,2]);
  });

  test('an odd run on the sixth ball rotates twice', () {
    final g = sequence([...List.filled(5,const Ball(BallType.bat,0)),const Ball(BallType.bat,1)]);
    expect(current(g).striker, g.innings.first.first);
    expect(overText(current(g).balls), '1.0');
  });

  for(final partnerOut in [false,true]) {
    for(final n in [0,1,2,3]) {
      for(final sixth in [false,true]) {
        test('run-out ends: non-striker=$partnerOut, completed=$n, sixth=$sixth', () {
          final before = sequence(List.filled(sixth ? 5 : 0,const Ball(BallType.bat,0)));
          final i = before.innings.first;
          final squad = Squad(before.players);
          final incoming = squad.add(i.team, 'Batter');
          final g = append(before,Ball(BallType.bat,n,wicket:Dismissal.runOut,
            partnerOut:partnerOut,next:incoming),players:squad.players);
          final s = current(g);
          final victim = partnerOut ? i.second : i.first;
          final expectedEnd = n.isOdd != sixth ? i.second : i.first;
          expect(s.striker, expectedEnd == victim ? incoming : expectedEnd);
          expect(s.batting[victim]!.out, Dismissal.runOut);
          expect(s.bowling[s.bowler]!.wickets, 0);
          expect(current(undoBall(g)).striker, i.first);
          expect(undoBall(g).json, before.json);
        });
      }
    }
  }

  test('solo batter never rotates and final dismissal ends the innings', () {
    final g = sequence([const Ball(BallType.bat,0,wicket:Dismissal.caught),
      const Ball(BallType.bat,1), ...List.filled(4,const Ball(BallType.bat,0)),const Swap()]);
    final s = current(g);
    expect(s.striker, g.innings.first.second);
    expect(s.partner,isNull);
    final done = append(g,const Ball(BallType.bat,0,wicket:Dismissal.bowled));
    expect(current(done).end,'All out');
    expect(current(done).bowling[s.bowler]!.wickets, 2);
    expect(current(undoBall(done)).closed, isFalse);
  });

  test('bench, return and change bowlers without losing individual figures', () {
    final before = sequence([const Ball(BallType.bat,4)]);
    final squad = Squad(before.players);
    final other = squad.add(0,'Batter');
    final bowler = squad.add(1,'Bowler');
    var g = append(before,Bench(false,other),players:squad.players);
    g = append(g,ChangeBowler(bowler));
    g = append(g,const Ball(BallType.bat,2));
    g = append(g,Bench(false,before.innings.first.first));
    final s = current(g);
    expect([s.batting[s.striker]!.runs,s.batting[other]!.runs,s.wickets],[4,2,0]);
    expect(s.bowling[bowler]!.runs,2);
    final undone = current(undoBall(g));
    expect(undone.striker,other);
    expect(undone.bowler,bowler);
    expect(undone.runs,4);
  });

  test('rename resolves historical delivery and survives JSON restore', () {
    var g = sequence([const Ball(BallType.bat,2)]);
    final id = g.innings.first.first;
    g = g.copy(players:{...g.players,id:g.players[id]!.rename('Kiran')});
    final loaded = Game.read(jsonDecode(jsonEncode(g.json)));
    expect(loaded.label(current(loaded).deliveries.single.striker), 'Kiran');
    expect(loaded.json,g.json);
  });

  test('chase, tie, over limit, declaration reversal, cross-innings undo', () {
    var g = newGame().copy(overs:1);
    g = append(g,const Ball(BallType.bat,2));
    g = append(g,const Declare());
    expect(current(reopen(g)).closed,isFalse);
    final second = chase(g);
    expect(undoBall(second).innings.length,1);
    final tie = append(append(second,const Ball(BallType.bat,2)),const Declare());
    expect(outcome(tie,scores(tie)),'Match tied');
    final win = append(second,const Ball(BallType.bat,4));
    expect(current(win).end,'Target reached');
    expect(current(undoBall(win)).closed,isFalse);
    final loss = List.filled(6,const Ball(BallType.bat,0)).fold(second,(g,b)=>append(g,b));
    expect(current(loss).end,'Over limit');
    expect(outcome(loss,scores(loss)),'Team A won by 2 runs');
  });

  test('rematch keeps only named roster identities, clears old totals and swaps sides', () {
    final g = sequence([const Ball(BallType.bat,2)]);
    final id = g.innings.first.first;
    final named = g.copy(players:{...g.players,id:g.players[id]!.rename('Batter 1')});
    final match = newGame(previous:named,first:1);
    expect(match.innings.first.team,1);
    expect(match.innings.first.bowler,id);
    expect(match.players.length,3);
    expect(current(match).deliveries,isEmpty);
    expect(match.players.values.singleWhere((p)=>p.name.isNotEmpty).team,0);
  });

  test('unequal known team sizes automatically move to solo and end on last wicket', () {
    final setup = newGame().copy(teamSizes:[2,1]);
    final alone = append(setup, const Ball(BallType.bat,0,wicket:Dismissal.bowled));
    expect(current(alone).partner,isNull);
    final second = chase(append(alone,const Ball(BallType.bat,0,wicket:Dismissal.bowled)));
    expect(current(second).partner,isNull);
    final done = append(second,const Ball(BallType.bat,0,wicket:Dismissal.lbw));
    expect(current(done).end,'All out');
    expect(outcome(done,scores(done)),'Match tied');
  });

  test('stumping off a wide and run-out off a no-ball use distinct bowling credits', () {
    final g = sequence([const Ball(BallType.wide,0,wicket:Dismissal.stumped),
      const Ball(BallType.noBall,1,wicket:Dismissal.runOut)]);
    final s=current(g);
    expect([s.balls,s.extraRuns,s.runs,s.wickets],[0,2,3,2]);
    expect(s.bowling[s.bowler]!.wickets,1);
    expect(s.batting[g.innings.first.second]!.balls,1);
    expect(s.batting[g.innings.first.second]!.runs,1);
  });

  test('seeded mixed deliveries conserve runs and legal balls across restore and undo', () {
    final random=Random(17);
    var g=newGame().copy(overs:999);
    for(int i=0;i<200;i++){
      final previous=g;
      final type=BallType.values[random.nextInt(4)];
      g=append(g,Ball(type,random.nextInt(7),rebowl:random.nextBool()));
      final s=current(Game.read(jsonDecode(jsonEncode(g.json))));
      expect(s.runs,s.batting.values.fold<int>(s.extraRuns,(n,b)=>n+b.runs));
      expect(s.balls,s.bowling.values.fold<int>(0,(n,b)=>n+b.balls));
      expect(s.runs,s.bowling.values.fold<int>(s.extras[BallType.bye]??0,(n,b)=>n+b.runs));
      expect(undoBall(g).json,previous.json);
    }
  });
}
