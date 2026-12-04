import 'model.dart';
import 'score.dart';
import 'corrections.dart';

enum BowlerEditScope { ball, restOfOver, wholeOver, spell, remainingInnings }

Set<int> bowlerScopeDeliveries(List<DeliveryLine> lines, int delivery, BowlerEditScope scope) {
  if(delivery<0 || delivery>=lines.length)throw ArgumentError('Delivery no longer exists.');
  final original=lines[delivery];
  final over=original.number~/6;
  if(scope==BowlerEditScope.ball)return {delivery};
  if(scope==BowlerEditScope.wholeOver)return {for(var n=0;n<lines.length;n++)if(lines[n].number~/6==over)n};
  final selected=<int>{};
  for(var n=delivery;n<lines.length;n++){
    final line=lines[n];
    if(scope==BowlerEditScope.restOfOver && line.number~/6!=over)break;
    if(scope==BowlerEditScope.spell && line.bowler!=original.bowler)break;
    if(scope!=BowlerEditScope.remainingInnings || line.bowler==original.bowler)selected.add(n);
  }
  return selected;
}

Game editHistoricalBall(Game game, int innings, int delivery, Ball replacement,
    {BowlerEditScope bowlerScope=BowlerEditScope.ball}) {
  final source = effectiveInnings(game.innings[innings]);
  final lines=scores(game)[innings].deliveries;
  final affected=bowlerScopeDeliveries(lines,delivery,bowlerScope);
  if(bowlerScope!=BowlerEditScope.ball && replacement.creditedBowler==null)
    throw ArgumentError('Choose the corrected bowler.');
  var n = 0;
  final events = <Play>[];
  var found = false;
  for (final e in source.events) {
    if(e is! Ball){events.add(e);continue;}
    final index=n++;
    if(index==delivery){events.add(replacement);found=true;}
    else if(affected.contains(index)){
      events.add(Play.read({...e.json,'creditedBowler':replacement.creditedBowler}));
    }else{events.add(e);}
  }
  if (!found) throw ArgumentError('Delivery no longer exists.');
  final result = game.copy(innings:[for(var k=0;k<game.innings.length;k++)
    k==innings?source.withEvents(events):game.innings[k]]);
  validateSavedMatch(result);
  return result;
}

Game correctHistoricalPlayer(Game game, int innings, String previous, String next,
    {required bool bowling, int? over}) {
  final source = effectiveInnings(game.innings[innings]);
  final lines = scores(game)[innings].deliveries;
  var n = 0;
  final events = <Play>[];
  for (final e in source.events) {
    if(e is! Ball) { events.add(e); continue; }
    final line = lines[n++];
    final selected = (bowling?line.bowler==previous:(line.striker==previous || line.dismissed==previous)) &&
      (over==null || line.number~/6==over);
    events.add(!selected?e:Ball(e.type,e.runs,wicket:e.wicket,partnerOut:e.partnerOut,
      next:e.next,fielder:e.fielder,allOut:e.allOut,rebowl:e.rebowl,
      creditedDismissed:!bowling && line.dismissed==previous?next:e.creditedDismissed,
      creditedBatter:!bowling && line.striker==previous?next:e.creditedBatter,
      creditedBowler:bowling?next:e.creditedBowler));
  }
  final result = game.copy(innings:[for(var k=0;k<game.innings.length;k++)
    k==innings?source.withEvents(events):game.innings[k]]);
  validateSavedMatch(result);
  return result;
}
