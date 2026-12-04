import 'model.dart';
import 'corrections.dart';

String overText(int balls) => '${balls ~/ 6}.${balls % 6}';

class Batting {
  int runs = 0, balls = 0, fours = 0, sixes = 0;
  Dismissal? out;
  String? dismissedBy, fielder;
}
class Bowling {
  int balls = 0, runs = 0, wickets = 0;
}
class DeliveryLine {
  final Ball ball;
  final String striker, bowler;
  final String? dismissed;
  final int number, score, wickets;
  const DeliveryLine(this.ball, this.striker, this.bowler, this.dismissed,
    this.number, this.score, this.wickets);
}

class Score {
  final Map<String,Batting> batting = {};
  final Map<String,Bowling> bowling = {};
  final List<DeliveryLine> deliveries = [];
  final Map<BallType,int> extras = {};
  late String striker, bowler;
  String? partner;
  final Map<String,String> creditedPlayers={};
  String get displayStriker=>creditedPlayers[striker]??striker;
  String? get displayPartner=>partner==null?null:(creditedPlayers[partner]??partner);
  int runs = 0, wickets = 0, balls = 0;
  String? end;
  bool awaitingBowler=false;
  int get extraRuns => extras.values.fold(0, (a,b) => a+b);
  bool get closed => end != null;
  Score.replay(Innings innings, int overs, {int? target, int? teamSize}) {
    innings = effectiveInnings(innings);
    if(innings.first==innings.second)throw StateError('Batters must be distinct');
    striker = innings.first;
    partner = innings.second;
    bowler = innings.bowler;
    _bat(striker);
    if(partner != null) _bat(partner!);
    for(final e in innings.events) {
      if(closed) throw StateError('Innings already ended');
      switch(e) {
        case Ball():
          _deliver(e, overs, target, teamSize);
        case Swap():
          _rotate();
        case ChangeBowler():
          bowler = e.player;
          awaitingBowler=false;
        case Bench():
          _replace(e.partner ? partner! : striker, e.player);
        case CorrectOver() || CorrectBatter():
          throw StateError('Unresolved correction');
        case Declare():
          end = 'Declared';
      }
    }
  }
  Batting _bat(String id) => batting.putIfAbsent(id, Batting.new);
  void _rotate() {
    final other = partner;
    if(other != null) {
      partner = striker;
      striker = other;
    }
  }
  void _replace(String removed, String? next) {
    if(next != null && (next == striker || next == partner || batting[next]?.out != null)) {
      throw StateError('Batter is unavailable');
    }
    if(next != null) _bat(next);
    if(removed == striker) {
      if(next != null) {
        striker = next;
      } else if(partner != null) {
        striker = partner!;
        partner = null;
      } else {
        end = 'All out';
      }
    } else {
      partner = next;
    }
  }
  void _deliver(Ball e, int limit, int? target, int? teamSize) {
    if(e.runs < 0 || (e.partnerOut && (partner == null || e.wicket != Dismissal.runOut))) {
      throw StateError('Invalid delivery');
    }
    if(e.allOut && (e.wicket==null || e.next!=null)) throw StateError('All out requires a final wicket');
    final facing = striker;
    final victim = e.wicket == null ? null : (e.partnerOut ? partner! : facing);
    final creditedFacing = e.creditedBatter ?? facing;
    final creditedBowler = e.creditedBowler ?? bowler;
    creditedPlayers[facing]=creditedFacing;
    final batter = _bat(creditedFacing);
    final pitcher = bowling.putIfAbsent(creditedBowler, Bowling.new);
    final number = balls;
    runs += e.total;
    if(e.legal) { balls++; pitcher.balls++; }
    if(e.type != BallType.wide) batter.balls++;
    batter.runs += e.bat;
    // Completed runs on a run-out are running runs, never boundaries.
    if(e.wicket == null && e.bat == 4) batter.fours++;
    if(e.wicket == null && e.bat == 6) batter.sixes++;
    if(e.type != BallType.bye) pitcher.runs += e.total;
    if(e.type != BallType.bat) extras.update(e.type, (n) => n+e.total-e.bat,
      ifAbsent: () => e.total-e.bat);
    if(e.runs.isOdd) _rotate();
    if(victim != null) {
      wickets++;
      final dismissed = _bat(e.creditedDismissed ?? (e.partnerOut ? victim : creditedFacing));
      dismissed.out = e.wicket;
      dismissed.dismissedBy = creditedBowler;
      dismissed.fielder = e.fielder;
      if(e.wicket != Dismissal.runOut) pitcher.wickets++;
      final survivors = teamSize == null ? null : teamSize - wickets;
      final noRoom = survivors != null && survivors <= (partner == null ? 0 : 1);
      _replace(victim, noRoom ? null : e.next);
    }
    if(e.legal && balls % 6 == 0) _rotate();
    awaitingBowler = e.legal && balls % 6 == 0;
    if(balls >= limit * 6) end = 'Over limit';
    if(e.allOut) end='All out';
    if(target != null && runs >= target) end = 'Target reached';
    deliveries.add(DeliveryLine(e,creditedFacing,creditedBowler,victim == null ? null : (e.creditedDismissed ?? (e.partnerOut ? victim : creditedFacing)),number,runs,wickets));
  }
}

List<Score> scores(Game game) {
  final first = Score.replay(game.innings.first, game.overs, teamSize:game.teamSizes[game.innings.first.team]);
  return [first, if(game.innings.length == 2) Score.replay(game.innings.last,
    game.overs, target:first.runs+1, teamSize:game.teamSizes[game.innings.last.team])];
}

/// Validate persisted references before any screen resolves them into display names.
void validateSavedMatch(Game game) {
  if (game.teams.length != 2 || game.teamSizes.length != 2 ||
      game.teamSizes.any((size) => size != null && size < 1) ||
      game.overs < 1 || game.innings.isEmpty || game.innings.length > 2) {
    throw const FormatException('Invalid match configuration');
  }
  void requirePlayer(String id, int team) {
    if (game.players[id]?.team != team) {
      throw const FormatException('Invalid player reference');
    }
  }
  for (final innings in game.innings) {
    final batting = innings.team;
    if ((batting != 0 && batting != 1) || innings.first == innings.second) {
      throw const FormatException('Invalid opening pair');
    }
    requirePlayer(innings.first, batting);
    if (innings.second != null) requirePlayer(innings.second!, batting);
    requirePlayer(innings.bowler, 1 - batting);
    for (final event in innings.events) {
      if(event is CorrectOver) requirePlayer(event.player,1-batting);
      if(event is CorrectBatter) {
        requirePlayer(event.previous,batting);
        requirePlayer(event.player,batting);
      }
      if(event is Ball && event.creditedDismissed!=null) requirePlayer(event.creditedDismissed!,batting);
      if(event is Ball && event.creditedBatter!=null) requirePlayer(event.creditedBatter!,batting);
      if(event is Ball && event.creditedBowler!=null) requirePlayer(event.creditedBowler!,1-batting);
      if(event is Ball && event.fielder!=null) requirePlayer(event.fielder!,1-batting);
      if (event is Ball && event.next != null) requirePlayer(event.next!, batting);
      if (event is ChangeBowler) requirePlayer(event.player, 1 - batting);
      if (event is Bench && event.player != null) requirePlayer(event.player!, batting);
    }
  }
  final board = scores(game);
  if (board.length == 2 && (!board.first.closed ||
      game.innings.first.team == game.innings.last.team)) {
    throw const FormatException('Invalid innings transition');
  }
}
