import 'package:flutter_test/flutter_test.dart';
import 'package:crease/domain/players.dart';
import 'package:crease/domain/match.dart';
import 'package:crease/domain/model.dart';
import 'package:crease/state/archive.dart';
import 'package:crease/data/live.dart';
import 'memory_store.dart';

void main(){
  test('directory identity survives migration, rename, undo, removal and restart',()async{
    final store=MemoryStore(),a=MatchArchive(store);
    await a.load();
    await a.editProfile('Nisha');
    await expectLater(a.editProfile(' nIsHa '),throwsArgumentError);
    final p=a.named('nisha')!;
    var game=newGame();
    final first=game.innings.first.first;
    game=game.copy(players:{...game.players,first:game.players[first]!.rename('Nisha')});
    game=append(game,const Ball(BallType.bat,4));
    final m=await a.create(game);
    expect(playerStats(a.scoped(null))[p.id]!.runs,4);
    await a.editProfile('Nishi',id:p.id);
    expect((await a.open(m.id)).label(first),'Nishi');
    await a.update(m.id,undoBall(await a.open(m.id)));
    expect(playerStats(a.scoped(null))[p.id]!.runs,0);
    await a.editProfile('Nishi',id:p.id,removed:true);
    final reopened=MatchArchive(store);await reopened.load();
    expect(reopened.frequent('Nishi'),isEmpty);
    expect(reopened.games[m.id]!.players[first]!.profile,p.id);
  });
  test('tournament additions reach open matches and future fixtures',()async{
    final a=MatchArchive(MemoryStore());await a.load();
    final t=await a.tournament('Cup',['East','West']);
    final g=newGame().copy(teams:t.teams);
    final match=await a.create(g,series:t.id);
    await a.editProfile('Navin');final id=a.named('Navin')!.id;
    await a.teamRoster(t.id,1,[id]);
    expect(a.games[match.id]!.players.values.any((p)=>p.team==1 && p.profile==id),isTrue);
    expect(a.withTeamRoster(g,t,[0,1]).players.values.where((p)=>p.profile==id).length,1);
    expect(playerStats(a.scoped(t.id))[id]!.matches,1);
    final card=publicCard(a.games[match.id]!);
    expect(card['title'],'East vs West');expect(card.containsKey('players'),isFalse);
  });
}
