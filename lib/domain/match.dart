import 'model.dart';
import 'corrections.dart';
import 'score.dart';

Set<String> rosterLocks(Game game) {
  final unnamed = game.copy(players: {
    for (final p in game.players.values) p.id: p.rename(''),
  });
  return trimUnused(unnamed).players.keys.toSet();
}

class Squad {
  final Map<String,Player> players;
  Squad(Map<String,Player> source) : players = Map.of(source);
  String add(int team, String role, [String name = '']) {
    int n = 1;
    while(players.containsKey('$team-$role-$n')) { n++; }
    final id = '$team-$role-$n';
    players[id] = Player(id,team,'$role $n',name.trim());
    return id;
  }

  Iterable<Player> named(int team) => players.values.where((p) => p.team == team && p.name.isNotEmpty);
  Innings open(int team, int? size) {
    final bat = named(team).map((p) => p.id).toList();
    final field = named(1-team).map((p) => p.id).toList();
    return Innings(team,bat.isEmpty ? add(team,'Batter') : bat.first,
      size == 1 ? null : (bat.length < 2 ? add(team,'Batter') : bat[1]),
      field.isEmpty ? add(1-team,'Bowler') : field.first);
  }
}

Game newGame({Game? previous, int first = 0}) {
  final squad = Squad({if(previous != null) for(final p in previous.players.values)
    if(p.name.isNotEmpty) p.id:p});
  final innings = squad.open(first, previous?.teamSizes[first]);
  return Game(previous?.teams ?? ['Team A','Team B'],squad.players,[innings],
    teamSizes:previous?.teamSizes ?? const [null,null], overs:previous?.overs ?? defaultOvers, rebowl:previous?.rebowl ?? true);
}

Game append(Game g, Play action, {Map<String,Player>? players}) {
  final i = g.innings.last;
  final updated = g.copy(players:players, innings:[...g.innings.take(g.innings.length-1),
    i.withEvents([...i.events,action])]);
  scores(updated); // Reject impossible transitions before committing.
  return updated;
}

Game chase(Game g) {
  if(g.innings.length != 1 || !scores(g).first.closed) throw StateError('Cannot start chase');
  final squad = Squad(g.players);
  final team = 1-g.innings.first.team;
  final i = squad.open(team,g.teamSizes[team]);
  return g.copy(players:squad.players, innings:[...g.innings,i]);
}

Game trimUnused(Game g) {
  final used = <String>{};
  for(final i in g.innings) {
    used.addAll([i.first,if(i.second != null) i.second!,i.bowler]);
    for(final e in i.events) {
      if(e is CorrectOver) used.add(e.player);
      if(e is CorrectBatter) used.addAll([e.previous,e.player]);
      if(e is Ball && e.creditedDismissed!=null) used.add(e.creditedDismissed!);
      if(e is Ball && e.creditedBatter!=null) used.add(e.creditedBatter!);
      if(e is Ball && e.creditedBowler!=null) used.add(e.creditedBowler!);
      if(e is Ball && e.fielder!=null) used.add(e.fielder!);
      if(e is Ball && e.next != null) used.add(e.next!);
      if(e is Bench && e.player != null) used.add(e.player!);
      if(e is ChangeBowler) used.add(e.player);
    }
  }
  return g.copy(players:{for(final p in g.players.values)
    if(p.name.isNotEmpty || used.contains(p.id)) p.id:p});
}

Game undoBall(Game g) {
  for(int k = g.innings.length-1; k >= 0; k--) {
    final i = effectiveInnings(g.innings[k]);
    final index = i.events.lastIndexWhere((e) => e is Ball);
    if(index >= 0) {
      // Later selections belong to the discarded post-delivery crease.
      return trimUnused(g.copy(innings:[...g.innings.take(k),i.withEvents(i.events.take(index))]));
    }
  }
  return g;
}

Game reopen(Game g) {
  final i = effectiveInnings(g.innings.last);
  if(i.events.isEmpty || i.events.last is! Declare) throw StateError('No declaration');
  return g.copy(innings:[...g.innings.take(g.innings.length-1),
    i.withEvents(i.events.take(i.events.length-1))]);
}

String outcome(Game g, List<Score> board) {
  final lead = board.first.runs-board.last.runs;
  if(lead == 0) return 'Match tied';
  if(lead < 0) return '${g.teams[g.innings.last.team]} won the chase';
  return '${g.teams[g.innings.first.team]} won by $lead ${lead == 1 ? 'run' : 'runs'}';
}

Game setOpener(Game game, bool partner, String id, Map<String,Player> players) {
  final inning=game.innings.last;
  final score=scores(game).last;
  if(score.closed || score.deliveries.isNotEmpty || players[id]?.team!=inning.team ||
      (partner && score.partner==null)) throw StateError('Cannot select this opener');
  String first=score.striker;
  String? second=score.partner;
  if(partner){
    if(id==first)first=second!;
    second=id;
  }else{
    if(id==second)second=first;
    first=id;
  }
  return trimUnused(game.copy(players:players,innings:[...game.innings.take(game.innings.length-1),
    Innings(inning.team,first,second,score.bowler)]));
}

Game addRoster(Game game,int team,String text) {
  final squad=Squad(game.players);
  final names=squad.named(team).map((p)=>p.name.toLowerCase()).toSet();
  for(final raw in text.split(RegExp(r'[,\n]'))){
    final name=raw.trim();
    if(name.isNotEmpty && names.add(name.toLowerCase()))squad.add(team,'Player',name);
  }
  return game.copy(players:squad.players);
}
