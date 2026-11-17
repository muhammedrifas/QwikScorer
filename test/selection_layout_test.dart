import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crease/domain/match.dart';
import 'package:crease/domain/model.dart';
import 'package:crease/domain/score.dart';
import 'package:crease/ui/scorecard.dart';
import 'package:crease/ui/player_picker.dart';

void main(){
  testWidgets('existing player chip applies over correction directly',(tester) async {
    var game=addRoster(newGame(),1,'Nia');
    game=append(game,const Ball(BallType.bat,6));
    Game? changed;
    await tester.pumpWidget(MaterialApp(home:Builder(builder:(c)=>Scaffold(body:TextButton(
      child:const Text('Bowler'),onPressed:() async{
        changed=await showModalBottomSheet<Game>(context:c,builder:(_)=>
          PlayerPicker(game,scores(game).last,PlayerAction.changeOver));
      })))));
    await tester.tap(find.text('Bowler'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip,'Nia'));
    await tester.pumpAndSettle();
    final s=scores(changed!).last;
    expect(changed!.label(s.deliveries.single.bowler),'Nia');
    expect(s.bowling[s.bowler]!.runs,6);
  });

  testWidgets('rate columns fit long values on a narrow screen at enlarged text size',(tester) async{
    tester.view.physicalSize=const Size(320,960);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final game=append(newGame(),const Ball(BallType.bat,999));
    await tester.pumpWidget(MaterialApp(home:MediaQuery(
      data:const MediaQueryData(size:Size(320,960),textScaler:TextScaler.linear(1.6)),
      child:Scaffold(body:Scorebook(game,scores(game),(_){},history:false)))));
    await tester.pumpAndSettle();
    for(final value in ['99900.0','5994.00']){
      final finder=find.text(value);
      await tester.ensureVisible(finder);
      final context=tester.element(finder);
      final text=tester.widget<Text>(finder);
      final painter=TextPainter(text:TextSpan(text:value,style:text.style),
        textDirection:TextDirection.ltr,textScaler:MediaQuery.textScalerOf(context))..layout();
      expect(tester.getSize(finder).width,greaterThanOrEqualTo(painter.width));
      painter.dispose();
    }
    expect(tester.takeException(),isNull);
  });
}
