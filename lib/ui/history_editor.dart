import 'package:flutter/material.dart';
import '../domain/model.dart';
import '../domain/score.dart';
import '../domain/history.dart';

class HistoryEditor extends StatefulWidget {
  final Game game;
  final int innings;
  final int? delivery;
  const HistoryEditor(this.game,this.innings,{this.delivery,super.key});
  @override State<HistoryEditor> createState()=>_HistoryEditorState();
}
class _HistoryEditorState extends State<HistoryEditor> {
  late final lines=scores(widget.game)[widget.innings].deliveries;
  late final original=widget.delivery==null?null:lines[widget.delivery!];
  late BallType type=original?.ball.type??BallType.bat;
  late String runs='${original?.ball.runs??0}';
  late Dismissal? wicket=original?.ball.wicket;
  late bool partnerOut=original?.ball.partnerOut??false, allOut=original?.ball.allOut??false,
    rebowl=original?.ball.rebowl??true;
  late String? batter=original?.striker,bowler=original?.bowler,
    next=original?.ball.next,fielder=original?.ball.fielder,dismissed=original?.dismissed;
  bool bowling=false;
  String? previous,replacement,error;
  int? over;
  int get side=>widget.game.innings[widget.innings].team;
  Widget player(String label,int team,String? value,ValueChanged<String?> change,{bool optional=false})=>
    Padding(padding:const EdgeInsets.symmetric(vertical:6),child:DropdownButtonFormField<String>(
      key:ValueKey('$label:$value:$team'),initialValue:value,isExpanded:true,
      decoration:InputDecoration(labelText:label),items:[
        if(optional)const DropdownMenuItem(value:'',child:Text('None')),
        for(final p in widget.game.players.values.where((p)=>p.team==team))
          DropdownMenuItem(value:p.id,child:Text(p.label))],
      onChanged:(v)=>setState(()=>change(v==''?null:v))));
  Future<void> finish()async{
    try{
      final Game result;
      if(original!=null){
        final count=int.tryParse(runs);
        if(count==null || count<0 || count>999)throw ArgumentError('Enter 0–999 runs.');
        if(batter==null || bowler==null)throw ArgumentError('Choose a batter and bowler.');
        if(wicket!=null && type==BallType.noBall && wicket!=Dismissal.runOut)
          throw ArgumentError('Only run out is supported on a no-ball.');
        if(wicket!=null && type==BallType.wide && ![Dismissal.runOut,Dismissal.stumped,Dismissal.hitWicket].contains(wicket))
          throw ArgumentError('This dismissal is not valid on a wide.');
        var scope=BowlerEditScope.ball;
        if(bowler!=original!.bowler){
          final chosen=await showDialog<BowlerEditScope>(context:context,builder:(c)=>SimpleDialog(
            title:Text('Apply ${widget.game.label(bowler!)} to…'),children:[
              for(final entry in <BowlerEditScope,String>{
                BowlerEditScope.ball:'This delivery only',
                BowlerEditScope.restOfOver:'This delivery to end of this over',
                BowlerEditScope.wholeOver:'Entire over (including earlier balls)',
                BowlerEditScope.spell:'This delivery until the next recorded bowler change',
                BowlerEditScope.remainingInnings:'This and later deliveries credited to ${widget.game.label(original!.bowler)} in this innings',
              }.entries)SimpleDialogOption(onPressed:()=>Navigator.pop(c,entry.key),
                child:Text('${entry.value} (${bowlerScopeDeliveries(lines,widget.delivery!,entry.key).length} deliveries)')),
              SimpleDialogOption(onPressed:()=>Navigator.pop(c),child:const Text('Cancel'))]));
          if(chosen==null || !mounted)return;
          scope=chosen;
        }
        result=editHistoricalBall(widget.game,widget.innings,widget.delivery!,Ball(type,count,
          wicket:wicket,partnerOut:wicket==Dismissal.runOut && partnerOut,
          allOut:wicket!=null && allOut,next:wicket==null || allOut?null:next,
          fielder:wicket==null?null:fielder,rebowl:rebowl,
          creditedDismissed:wicket==null?null:dismissed,creditedBatter:batter,creditedBowler:bowler),bowlerScope:scope);
      }else{
        if(previous==null || replacement==null || previous==replacement)
          throw ArgumentError('Choose two different players.');
        result=correctHistoricalPlayer(widget.game,widget.innings,previous!,replacement!,bowling:bowling,over:over);
      }
      Navigator.pop(context,result);
    }catch(e){setState(()=>error=e is ArgumentError?e.message.toString():
      'This edit conflicts with later deliveries or the innings ending. No data was changed. Correct those events first.');}
  }
  @override Widget build(BuildContext c)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const Text('Corrections recalculate match and player statistics. Player attribution changes apply only to the selected deliveries.'),
    if(original!=null)...[
      DropdownButtonFormField<BallType>(initialValue:type,decoration:const InputDecoration(labelText:'Delivery type'),
        items:[for(final t in BallType.values)DropdownMenuItem(value:t,child:Text(t.name))],onChanged:(v)=>setState(()=>type=v!)),
      TextFormField(initialValue:runs,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Runs (excluding wide/no-ball penalty)'),onChanged:(v)=>runs=v),
      player('Credited batter',side,batter,(v)=>batter=v),
      player('Credited bowler',1-side,bowler,(v)=>bowler=v),
      DropdownButtonFormField<String>(initialValue:wicket?.name??'',decoration:const InputDecoration(labelText:'Dismissal'),
        items:[const DropdownMenuItem(value:'',child:Text('No wicket')),
          for(final d in Dismissal.values)DropdownMenuItem(value:d.name,child:Text(d.label))],
        onChanged:(v)=>setState(()=>wicket=v==''?null:Dismissal.values.byName(v!))),
      if(wicket==Dismissal.runOut)SwitchListTile(title:const Text('Non-striker out'),value:partnerOut,onChanged:(v)=>setState(()=>partnerOut=v)),
      if(wicket!=null)...[
        player('Dismissal credited to',side,dismissed,(v)=>dismissed=v,optional:true),
        player('Fielder',1-side,fielder,(v)=>fielder=v,optional:true),
        SwitchListTile(title:const Text('All out'),value:allOut,onChanged:(v)=>setState(()=>allOut=v)),
        if(!allOut)player('Incoming batter (none for solo/end)',side,next,(v)=>next=v,optional:true)],
      if(type==BallType.wide || type==BallType.noBall)SwitchListTile(title:const Text('Re-bowl delivery'),value:rebowl,onChanged:(v)=>setState(()=>rebowl=v)),
    ]else...[
      SwitchListTile(title:Text(bowling?'Correct bowler':'Correct batter'),value:bowling,
        onChanged:(v)=>setState((){bowling=v;previous=null;replacement=null;over=null;})),
      player('Recorded player',bowling?1-side:side,previous,(v)=>previous=v),
      player('Correct player',bowling?1-side:side,replacement,(v)=>replacement=v),
      if(bowling)DropdownButtonFormField<int>(initialValue:-1,decoration:const InputDecoration(labelText:'Scope'),
        items:[const DropdownMenuItem(value:-1,child:Text('Entire innings')),
          for(final n in lines.map((l)=>l.number~/6).toSet())DropdownMenuItem(value:n,child:Text('Over ${n+1}'))],
        onChanged:(v)=>setState(()=>over=v==-1?null:v)),
    ],
    if(error!=null)Text(error!,style:const TextStyle(color:Colors.orange)),
    const SizedBox(height:12),FilledButton(onPressed:finish,child:const Text('Review correction'))]);
}
