const defaultOvers = 4;

typedef Json = Map<String, dynamic>;

enum BallType { bat, wide, noBall, bye }
enum Dismissal { bowled, caught, lbw, stumped, hitWicket, runOut }
extension DismissalName on Dismissal {
  String get label => const ['Bowled', 'Caught', 'LBW', 'Stumped', 'Hit wicket', 'Run out'][index];
}

class Player {
  final String id, fallback, name;
  final int team;
  final String? profile;
  const Player(this.id, this.team, this.fallback, [this.name = '',this.profile]);
  String get label => name.isEmpty ? fallback : name;
  Player rename(String value) => Player(id, team, fallback, value.trim(),profile);
  Json get json => {'id': id, 'team': team, 'fallback': fallback, 'name': name,if(profile!=null)'profile':profile};
  factory Player.read(Json j) => Player(j['id'], j['team'], j['fallback'], j['name'],j['profile']);
}

sealed class Play {
  const Play();
  Json get json;
  static Play read(Json j) => switch (j['kind']) {
    'ball' => Ball(BallType.values.byName(j['type']), j['runs'],
      wicket: j['wicket'] == null ? null : Dismissal.values.byName(j['wicket']),
      creditedDismissed:j['creditedDismissed'], creditedBatter:j['creditedBatter'], creditedBowler:j['creditedBowler'], fielder:j['fielder'], allOut:j['allOut'] ?? false, partnerOut: j['partnerOut'], next: j['next'], rebowl: j['rebowl']),
    'correctOver' => CorrectOver(j['over'],j['player']),
    'correctBatter' => CorrectBatter(j['previous'],j['player']),
    'swap' => const Swap(),
    'bowler' => ChangeBowler(j['player']),
    'bench' => Bench(j['partner'], j['player']),
    'end' => const Declare(),
    _ => throw const FormatException('Unknown match action'),
  };
}

class Ball extends Play {
  final BallType type;
  final int runs; // Physical runs, excluding the fixed penalty.
  final Dismissal? wicket;
  final bool partnerOut, rebowl;
  final String? next, fielder, creditedBatter, creditedBowler, creditedDismissed;
  final bool allOut;
  const Ball(this.type, this.runs, {this.wicket, this.partnerOut = false,
    this.next, this.fielder, this.creditedBatter, this.creditedBowler, this.creditedDismissed, this.allOut=false, this.rebowl = true});
  bool get penalty => type == BallType.wide || type == BallType.noBall;
  bool get legal => !penalty || !rebowl;
  int get total => runs + (penalty ? 1 : 0);
  int get bat => type == BallType.bat || type == BallType.noBall ? runs : 0;
  String get mark {
    final prefix = switch (type) { BallType.bat => '', BallType.wide => 'Wd', BallType.noBall => 'Nb', BallType.bye => 'B' };
    final value = prefix.isEmpty ? '$runs' : '$prefix${runs == 0 ? '' : '+$runs'}';
    return wicket == null ? value : (total == 0 ? 'W' : '$value W');
  }
  @override
  Json get json => {'kind':'ball','type':type.name,'runs':runs,'wicket':wicket?.name,
    'creditedDismissed':creditedDismissed,'creditedBatter':creditedBatter,'creditedBowler':creditedBowler,'fielder':fielder,'allOut':allOut,'partnerOut':partnerOut,'next':next,'rebowl':rebowl};
}

class Swap extends Play {
  const Swap();
  @override
  Json get json => {'kind':'swap'};
}
class CorrectOver extends Play {
  final int over;
  final String player;
  const CorrectOver(this.over,this.player);
  @override
  Json get json => {'kind':'correctOver','over':over,'player':player};
}

class CorrectBatter extends Play {
  final String previous,player;
  const CorrectBatter(this.previous,this.player);
  @override
  Json get json => {'kind':'correctBatter','previous':previous,'player':player};
}

class ChangeBowler extends Play {
  final String player;
  const ChangeBowler(this.player);
  @override
  Json get json => {'kind':'bowler','player':player};
}
class Bench extends Play {
  final bool partner;
  final String? player;
  const Bench(this.partner, this.player);
  @override
  Json get json => {'kind':'bench','partner':partner,'player':player};
}
class Declare extends Play {
  const Declare();
  @override
  Json get json => {'kind':'end'};
}

class Innings {
  final int team;
  final String first, bowler;
  final String? second;
  final List<Play> events;
  Innings(this.team, this.first, this.second, this.bowler, [Iterable<Play> events = const []])
    : events = List.unmodifiable(events);
  Innings withEvents(Iterable<Play> list) => Innings(team, first, second, bowler, list);
  Json get json => {'team':team,'first':first,'second':second,'bowler':bowler,
    'events':[for(final e in events) e.json]};
  factory Innings.read(Json j) => Innings(j['team'],j['first'],j['second'],j['bowler'],
    (j['events'] as List).map((e) => Play.read(e)));
}

class Game {
  final List<String> teams;
  final List<int?> teamSizes;
  final Map<String, Player> players;
  final List<Innings> innings;
  final int overs;
  final bool rebowl;
  Game(Iterable<String> teams, Map<String,Player> players, Iterable<Innings> innings,
    {this.overs = defaultOvers, this.rebowl = true, Iterable<int?> teamSizes = const [null,null]})
    : teamSizes = List.unmodifiable(teamSizes), teams = List.unmodifiable(teams),
    players = Map.unmodifiable(players), innings = List.unmodifiable(innings);
  Game copy({List<String>? teams, Map<String,Player>? players, List<Innings>? innings,
    int? overs, bool? rebowl, List<int?>? teamSizes}) => Game(teams ?? this.teams, players ?? this.players,
    innings ?? this.innings, overs:overs ?? this.overs, rebowl:rebowl ?? this.rebowl, teamSizes:teamSizes ?? this.teamSizes);
  Json get json => {'version':1,'teamSizes':teamSizes,'teams':teams,'players':[for(final p in players.values) p.json],
    'innings':[for(final i in innings) i.json],'overs':overs,'rebowl':rebowl};
  factory Game.read(Json j) {
    if(j['version'] != 1) throw const FormatException('Unsupported save version');
    final players = (j['players'] as List).map((p) => Player.read(p));
    return Game(List<String>.from(j['teams']), {for(final p in players) p.id:p},
      (j['innings'] as List).map((i) => Innings.read(i)), overs:j['overs'], rebowl:j['rebowl'],
      teamSizes:List<int?>.from(j['teamSizes'] ?? [null,null]));
  }
  String label(String id) => players[id]!.label;
}
