import 'package:flutter/foundation.dart';
import '../domain/model.dart';
import '../domain/score.dart';

class MatchController extends ChangeNotifier {
  final Future<void> Function(Game) persist;
  final Game Function()? committed;
  Game game;
  List<Score> board;
  bool saving = false;
  MatchController(this.game,this.persist,{this.committed}) : board = scores(game);
  bool _disposed=false;
  @override
  void dispose(){_disposed=true;super.dispose();}
  Future<void> commit(Game next) async {
    if(saving) return;
    final projected = scores(next);
    saving = true;
    notifyListeners();
    try {
      await persist(next);
      game = committed?.call()??next;
      board = projected;
    } finally {
      saving = false;
      if(!_disposed)notifyListeners();
    }
  }
}
