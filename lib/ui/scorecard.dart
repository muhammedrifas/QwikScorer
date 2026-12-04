import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../domain/model.dart';
import '../domain/score.dart';
import 'theme.dart';

class Scorebook extends StatelessWidget {
  final Game game;
  final List<Score> board;
  final bool history;
  final void Function(int,int)? editBall;
  final ValueChanged<int>? editPlayers;
  final ValueChanged<String>? rename;
  const Scorebook(this.game,this.board,this.rename,{required this.history,this.editBall,this.editPlayers,super.key});
  @override
  Widget build(BuildContext c) => ListView(padding:const EdgeInsets.all(16),children:[
    for(int k=board.length-1;k>=0;k--) ...[
      Row(children:[Tag('Innings ${k+1}',color:lime),const Spacer(),if(editPlayers!=null)TextButton(onPressed:()=>editPlayers!(k),child:const Text('Correct players'))]),
      Text('${game.teams[game.innings[k].team]}   ${board[k].runs}/${board[k].wickets}',
        style:Theme.of(c).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800)),
      Text('${overText(board[k].balls)} overs · ${board[k].end ?? 'In progress'}'),
      const SizedBox(height:16),
      if(history) ...log(k) else ...card(k),
      const SizedBox(height:24)] ]);
  List<Widget> log(int k){
    final lines=board[k].deliveries;
    if(lines.isEmpty) return [const Text('The first delivery will appear here.')];
    return [for(final l in lines.reversed) ListTile(onLongPress:editBall==null?null:()=>editBall!(k,lines.indexOf(l)),contentPadding:EdgeInsets.zero,
      leading:CircleAvatar(backgroundColor:l.dismissed!=null?coral:panel,
        child:FittedBox(child:Padding(padding:const EdgeInsets.all(4),child:Text(l.ball.mark,
          style:TextStyle(color:l.dismissed!=null?ink:lime,fontWeight:FontWeight.bold))))),
      title:Text('${game.label(l.bowler)} to ${game.label(l.striker)}'),
      subtitle:Text('Ball ${l.number~/6}.${l.number%6+1} · ${l.ball.legal?'legal':'extra delivery'}'
        '${l.dismissed==null?'':'\n${game.label(l.dismissed!)} · ${l.ball.wicket!.label}${l.ball.fielder==null?'':' · ${game.label(l.ball.fielder!)}'}'}'),
      trailing:Text('${l.score}/${l.wickets}'))];
  }
  List<Widget> card(int k){
    final s=board[k];
    final batRows=<List<String>>[];
    final bowlRows=<List<String>>[];
    for(final e in s.batting.entries){
      final b=e.value;
      final assist=b.fielder==null?'':game.label(b.fielder!);
      final bowler=b.dismissedBy==null?'':game.label(b.dismissedBy!);
      final detail=switch(b.out){
        Dismissal.caught=>assist.isEmpty?'Caught · b $bowler':'c $assist · b $bowler',
        Dismissal.stumped=>assist.isEmpty?'Stumped · b $bowler':'st $assist · b $bowler',
        Dismissal.runOut=>assist.isEmpty?'Run out':'Run out ($assist)',
        null=>e.key==s.displayStriker || e.key==s.displayPartner?'Not out':'Benched',
        _=>'${b.out!.label} · $bowler',
      };
      batRows.add([e.key,detail,'${b.runs}','${b.balls}','${b.fours}','${b.sixes}',
        b.balls==0?'—':(100*b.runs/b.balls).toStringAsFixed(1)]);
    }
    for(final e in s.bowling.entries){
      final b=e.value;
      bowlRows.add([e.key,'',overText(b.balls),'${b.runs}','${b.wickets}',
        b.balls==0?'—':(6*b.runs/b.balls).toStringAsFixed(2)]);
    }
    return [
      grid(['Batter','R','B','4s','6s','SR'],batRows,lime),
      Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(
        color:const Color(0xff26322e),borderRadius:BorderRadius.circular(10)),
        child:Wrap(spacing:12,runSpacing:4,children:[Text('Extras  ${s.extraRuns}',
          style:const TextStyle(fontWeight:FontWeight.bold)),Text('Wd ${s.extras[BallType.wide]??0}'),
          Text('Nb ${s.extras[BallType.noBall]??0}'),Text('B ${s.extras[BallType.bye]??0}')])),
      const SizedBox(height:16),grid(['Bowler','O','R','W','Econ'],bowlRows,amber)];
  }

  Widget grid(List<String> labels,List<List<String>> rows,Color accent){
    return LayoutBuilder(builder:(context,constraints){
      final scaler=MediaQuery.textScalerOf(context);
      final direction=Directionality.of(context);
      final base=DefaultTextStyle.of(context).style;
      final widths=<double>[];
      for(var column=1;column<labels.length;column++){
        final values=[labels[column],for(final row in rows)row[column+1]];
        final rate=column==labels.length-1;
        var width=scaler.scale(rate?58.0:23.0);
        for(final value in values){
          final painter=TextPainter(text:TextSpan(text:value,style:base.copyWith(fontWeight:FontWeight.bold)),
            textDirection:direction,textScaler:scaler)..layout();
          width=math.max(width,painter.width.ceilToDouble()+8);
          painter.dispose();
        }
        widths.add(width);
      }
      final minWidth=24.0+scaler.scale(84)+widths.fold<double>(0,(sum,w)=>sum+w);
      final tableWidth=math.max(constraints.maxWidth,minWidth);
      Widget line(List<String> values,{bool header=false,int index=0}){
        final style=base.copyWith(color:header?accent:Colors.white,fontWeight:header?FontWeight.bold:FontWeight.w600);
        return Material(color:header?const Color(0xff30403e):index.isEven?panel:const Color(0xff223031),
          child:InkWell(onTap:header || rename==null?null:()=>rename!(values.first),child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:12,vertical:12),child:Row(children:[
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(header?values.first:game.label(values.first),style:style),
                if(!header && values[1].isNotEmpty)Text(values[1],style:const TextStyle(fontSize:12,color:muted))])),
              for(var i=0;i<widths.length;i++)
                SizedBox(width:widths[i],child:Text(values[i+(header?1:2)],maxLines:1,
                  softWrap:false,textAlign:TextAlign.end,style:style))]))));
      }
      return Padding(padding:const EdgeInsets.only(bottom:8),child:ClipRRect(borderRadius:BorderRadius.circular(12),
        child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:SizedBox(width:tableWidth,
          child:Column(children:[line(labels,header:true),for(int i=0;i<rows.length;i++)line(rows[i],index:i),
            if(rows.isEmpty)Container(width:double.infinity,color:panel,padding:const EdgeInsets.all(12),child:const Text('No deliveries yet.'))])))));
    });
  }
}
