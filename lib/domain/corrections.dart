import 'model.dart';

/// Materialize attribution edits before scoring. Original deliveries stay in the saved log.
Innings effectiveInnings(Innings innings) {
  if (!innings.events.any((e) => e is CorrectOver || e is CorrectBatter)) return innings;
  var first = innings.first;
  var second = innings.second;
  final plays = <Play>[];
  for (final event in innings.events) {
    if (event is CorrectOver) {
      var legal = 0;
      var start = event.over == 0 ? 0 : -1;
      var end = plays.length;
      for (var i = 0; i < plays.length; i++) {
        final play = plays[i];
        if (play is! Ball || !play.legal) continue;
        legal++;
        if (legal == event.over * 6) start = i + 1;
        if (legal == (event.over + 1) * 6) {
          end = i + 1;
          break;
        }
      }
      if (start < 0) throw StateError('Over has not started');
      final revised = [ChangeBowler(event.player),
        ...plays.getRange(start,end).where((e) => e is! ChangeBowler).map((e)=>e is Ball && e.creditedBowler!=null ? Play.read({...e.json,'creditedBowler':event.player}):e)];
      plays.replaceRange(start,end,revised);
    } else if (event is CorrectBatter) {
      // The most recent entry is the start of this stint, including a return from the bench.
      final index = plays.lastIndexWhere((e) =>
        e is Bench && e.player == event.previous || e is Ball && e.next == event.previous);
      if (index >= 0) {
        final entry = plays[index];
        if (entry is Bench) {
          plays[index] = Bench(entry.partner,event.player);
        } else {
          final ball = entry as Ball;
          plays[index] = Ball(ball.type,ball.runs,wicket:ball.wicket,partnerOut:ball.partnerOut,
            creditedDismissed:ball.creditedDismissed,creditedBatter:ball.creditedBatter,creditedBowler:ball.creditedBowler,next:event.player,rebowl:ball.rebowl,allOut:ball.allOut,fielder:ball.fielder);
        }
      } else if (first == event.previous) {
        first = event.player;
      } else if (second == event.previous) {
        second = event.player;
      } else {
        throw StateError('Batter has no entry in this innings');
      }
    } else {
      plays.add(event);
    }
  }
  return Innings(innings.team,first,second,innings.bowler,plays);
}
