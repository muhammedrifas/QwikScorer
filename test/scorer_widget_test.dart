import 'dart:convert';
import 'memory_store.dart';
import 'package:crease/domain/model.dart';
import 'package:crease/domain/score.dart';
import 'package:crease/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
  testWidgets('first ball, extras, undo, rename, restart and failed save', (t) async {
    final store=MemoryStore();
    await t.pumpWidget(QwikScorer(store:store));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final item=find.text(label).last;
      await t.ensureVisible(item);
      await t.tap(item);
      await t.pumpAndSettle();
    }
    Game saved()=>Game.read(jsonDecode(store.records.entries.singleWhere((e)=>e.key!='index').value));
    await tap('New match');
    await tap('4');
    expect(scores(saved()).first.runs,4);
    await tap('WD');
    await tap('1');
    expect(scores(saved()).first.runs,6);
    await tap('Undo');
    expect(scores(saved()).first.runs,4);
    await t.tap(find.byTooltip('Match options'));
    await t.pumpAndSettle();
    await tap('Identify unnamed player');
    await tap('Batter 1');
    await t.enterText(find.byType(TextField),'Nisha');
    await tap('Save name');
    await tap('Ball log');
    expect(find.text('Bowler 1 to Nisha'),findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(QwikScorer(store:store));
    await t.pumpAndSettle();
    await tap('Team A vs Team B');
    expect(find.text('Nisha'),findsOneWidget);
    expect(find.text('4/0'),findsOneWidget);
    store.fail=true;
    await tap('6');
    expect(find.text('4/0'),findsOneWidget);
    expect(find.textContaining('Could not save'),findsOneWidget);
    expect(t.takeException(),isNull);
  });
}
