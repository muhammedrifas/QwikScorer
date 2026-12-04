import 'dart:math';
import 'model.dart';
import 'score.dart';

String cleanName(String value)=>value.trim().replaceAll(RegExp(r'\s+'),' ');
String nameKey(String value)=>cleanName(value).toLowerCase();
String randomId()=>List.generate(16,(_)=>_random.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
final _random=Random.secure();

class Profile {
  final String id,name;
  final bool removed;
  const Profile(this.id,this.name,[this.removed=false]);
  Json get json=>{'id':id,'name':name,'removed':removed};
  factory Profile.read(Json j)=>Profile(j['id'],j['name'],j['removed']??false);
}

class Figures {
  int matches=0,batInnings=0,runs=0,balls=0,fours=0,sixes=0,outs=0,high=0;
  int bowlInnings=0,legal=0,conceded=0,wickets=0;
  String get strikeRate=>balls==0?'—':(100*runs/balls).toStringAsFixed(1);
  String get economy=>legal==0?'—':(6*conceded/legal).toStringAsFixed(2);
  Json row(String name)=>{'name':name,'matches':matches,'innings':batInnings,'runs':runs,'balls':balls,
    'fours':fours,'sixes':sixes,'outs':outs,'high':high,'sr':strikeRate,'spells':bowlInnings,
    'legalBalls':legal,'overs':overText(legal),'conceded':conceded,'wickets':wickets,'econ':economy};
}

Map<String,Figures> playerStats(Iterable<Game> games){
  final totals=<String,Figures>{};
  for(final g in games){
    for(final id in g.players.values.map((p)=>p.profile).whereType<String>().toSet()){
      (totals[id]??=Figures()).matches++;
    }
    for(final s in scores(g)){
      for(final e in s.batting.entries){
        final id=g.players[e.key]?.profile;
        if(id==null)continue;
        final b=e.value, f=totals[id]!;
        if(b.balls>0 || b.runs>0 || b.out!=null) f.batInnings++; f.runs+=b.runs; f.balls+=b.balls; f.fours+=b.fours;
        f.sixes+=b.sixes; f.high=max(f.high,b.runs); if(b.out!=null)f.outs++;
      }
      for(final e in s.bowling.entries){
        final id=g.players[e.key]?.profile;
        if(id==null)continue;
        final b=e.value, f=totals[id]!;
        f.bowlInnings++; f.legal+=b.balls; f.conceded+=b.runs; f.wickets+=b.wickets;
      }
    }
  }
  return totals;
}

/// Ascending comparator: best figures first. Undefined rates rank last.
int compareFigures(Figures a, Figures b, bool batting) {
  double rate(int runs, int balls) => balls == 0 ? -1 : runs / balls;
  double economy(Figures f) => f.legal == 0 ? double.infinity : f.conceded / f.legal;
  double average(Figures f) => f.wickets == 0 ? double.infinity : f.conceded / f.wickets;
  if (batting) {
    final runs = b.runs.compareTo(a.runs);
    if (runs != 0) return runs;
    final strike = rate(b.runs, b.balls).compareTo(rate(a.runs, a.balls));
    if (strike != 0) return strike;
    return a.batInnings.compareTo(b.batInnings);
  }
  final wickets = b.wickets.compareTo(a.wickets);
  if (wickets != 0) return wickets;
  final econ = economy(a).compareTo(economy(b));
  if (econ != 0) return econ;
  return average(a).compareTo(average(b));
}
