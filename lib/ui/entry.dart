import 'package:flutter/material.dart';
import '../domain/model.dart';
import '../domain/match.dart';
import '../domain/score.dart';
import 'theme.dart';
import '../state/archive.dart';
import '../domain/players.dart';

class RunPicker extends StatefulWidget {
  final int minimum;
  const RunPicker({this.minimum=0,super.key});
  @override
  State<RunPicker> createState()=>_RunPickerState();
}
class _RunPickerState extends State<RunPicker> {
  String custom='';
  @override
  Widget build(BuildContext c) {
    final n = int.tryParse(custom);
    return Column(children:[
      Wrap(spacing:8,runSpacing:8,children:[for(int i=widget.minimum;i<=6;i++)
        FilledButton.tonal(onPressed:()=>Navigator.pop(c,i),child:Text('$i'))]),
      const SizedBox(height:16),
      Row(children:[Expanded(child:TextField(keyboardType:TextInputType.number,
        decoration:const InputDecoration(labelText:'Other run count'),
        onChanged:(s)=>setState(()=>custom=s))),const SizedBox(width:8),
        IconButton.filled(tooltip:'Record runs',onPressed:n!=null && n>=widget.minimum && n<=999 ?
          ()=>Navigator.pop(c,n) : null,icon:const Icon(Icons.check))])]);
  }
}

class EntryForm extends StatefulWidget {
  final Game game;
  final Score score;
  final int? target;
  final MatchArchive archive;
  const EntryForm(this.game,this.score,{this.target,required this.archive,super.key});
  @override
  State<EntryForm> createState()=>_EntryState();
}
class _EntryState extends State<EntryForm> {
  Dismissal dismissal=Dismissal.bowled;
  BallType type=BallType.bat;
  bool partner=false;
  bool wideWicket=false, allOut=false;
  String? fielder;
  String fieldName='';
  bool get assisted=>[Dismissal.caught,Dismissal.runOut,Dismissal.stumped].contains(dismissal);
  String choice='new', name='',runText='0';
  bool get runOut=>dismissal==Dismissal.runOut;
  bool get canBeWide=>dismissal==Dismissal.stumped || dismissal==Dismissal.hitWicket;
  BallType get deliveryType=>runOut ? type : canBeWide && wideWicket ? BallType.wide : BallType.bat;
  int get team=>widget.game.innings.last.team;
  Iterable<Player> get eligible=>widget.game.players.values.where((p)=>p.team==team &&
    p.id!=widget.score.striker && p.id!=widget.score.partner && widget.score.batting[p.id]?.out==null);
  bool get solo=>widget.score.partner==null;
  int? get count=>runOut ? int.tryParse(runText) : 0;
  bool get winning {
    if(widget.target==null || count==null) return false;
    final total=Ball(deliveryType,count!).total;
    return widget.score.runs+total>=widget.target!;
  }
  bool get outOfBatters {
    final size=widget.game.teamSizes[team];
    return size!=null && size-widget.score.wickets-1 <= (solo?0:1);
  }
  bool get terminal=>(winning || (widget.score.balls+1>=widget.game.overs*6 &&
    Ball(deliveryType,0,rebowl:widget.game.rebowl).legal));
  bool get duplicateNew=>choice=='new' && !terminal && !allOut && !outOfBatters &&
    widget.archive.named(name)!=null && !usingExisting;
  bool usingExisting=false;
  void submit(){
    final squad=Squad(widget.game.players);
    final next=allOut || outOfBatters || terminal || choice=='solo' ? null : choice=='new'
      ? squad.add(team,'Batter',name) : choice;
    String? assist;
    if(assisted && !winning){
      if(fielder=='new' && fieldName.trim().isNotEmpty){
        final existing=squad.named(1-team).where((p)=>p.name.toLowerCase()==fieldName.trim().toLowerCase());
        assist=existing.isEmpty?squad.add(1-team,'Player',fieldName):existing.first.id;
      } else if(fielder!='new'){assist=fielder;}
    }
    final event=Ball(deliveryType,count!,wicket:winning?null:dismissal,
      fielder:assist,allOut:allOut && !winning,partnerOut:!winning && runOut && partner,next:next,rebowl:widget.game.rebowl);
    Navigator.pop(context,append(widget.game,event,players:squad.players));
  }
  @override
  Widget build(BuildContext c) {
    final valid=count!=null && count!>=0 && count!<=999;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      DropdownButtonFormField<Dismissal>(initialValue:dismissal,isExpanded:true,
        decoration:const InputDecoration(labelText:'Dismissal'),
        items:[for(final d in Dismissal.values) DropdownMenuItem(value:d,child:Text(d.label))],
        onChanged:(d)=>setState(()=>dismissal=d!)),
      if(canBeWide) SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Wide delivery'),
        value:wideWicket,onChanged:(v)=>setState(()=>wideWicket=v)),
      if(runOut && !solo)...[
        const SizedBox(height:12),const Tag('Who is out?'),
        const SizedBox(height:6),
        SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('Striker')),
          ButtonSegment(value:true,label:Text('Non-striker'))],selected:{partner},
          onSelectionChanged:(s)=>setState(()=>partner=s.first))],
      if(runOut)...[const SizedBox(height:12),
        DropdownButtonFormField<BallType>(initialValue:type,decoration:const InputDecoration(labelText:'Delivery'),
          items:[for(final t in BallType.values) DropdownMenuItem(value:t,child:Text(
            const ['Off the bat','Wide','No ball','Byes'][t.index]))],
          onChanged:(t)=>setState(()=>type=t!)),
        const SizedBox(height:12),TextFormField(initialValue:runText,keyboardType:TextInputType.number,
          decoration:const InputDecoration(labelText:'Runs completed before dismissal'),
          onChanged:(s)=>setState(()=>runText=s))],
      if(assisted && !winning)...[const SizedBox(height:12),
        DropdownButtonFormField<String>(initialValue:fielder??'none',isExpanded:true,
          decoration:const InputDecoration(labelText:'Assisting fielder (optional)'),
          items:[const DropdownMenuItem(value:'none',child:Text('Unspecified')),
            for(final p in widget.game.players.values.where((p)=>p.team==1-team))
              DropdownMenuItem(value:p.id,child:Text(p.label)),
            const DropdownMenuItem(value:'new',child:Text('Enter a name'))],
          onChanged:(v)=>setState(()=>fielder=v=='none'?null:v)),
        if(fielder=='new') TextField(maxLength:48,decoration:const InputDecoration(labelText:'Fielder name'),
          onChanged:(v)=>fieldName=v)],
      if(!winning) SwitchListTile(contentPadding:EdgeInsets.zero,value:allOut,
        title:const Text('Mark all out'),subtitle:const Text('End this innings with this wicket.'),
        onChanged:(v)=>setState(()=>allOut=v)),
      if(!terminal && !outOfBatters && !allOut)...[const SizedBox(height:12),
        const Tag('Next batter'),Wrap(spacing:8,runSpacing:4,children:[
          for(final p in eligible) ChoiceChip(label:Text(p.label),selected:choice==p.id,
            onSelected:(_)=>setState(()=>choice=p.id)),
          ChoiceChip(label:const Text('+ New batter'),selected:choice=='new',
            onSelected:(_)=>setState(()=>choice='new')),
          ChoiceChip(label:Text(solo?'No batters left':'Last man stands'),selected:choice=='solo',
            onSelected:(_)=>setState(()=>choice='solo'))]),
        if(choice=='new')...[const SizedBox(height:12),TextField(maxLength:48,
          textCapitalization:TextCapitalization.words,
          decoration:const InputDecoration(labelText:'Name (optional)'),onChanged:(s)=>setState((){name=s;usingExisting=false;})),
          if(name.isNotEmpty && widget.archive.named(name)!=null)...[
            Text('${widget.archive.named(name)!.name} already exists.'),
            ActionChip(label:Text('Select ${widget.archive.named(name)!.name}'),onPressed:(){
              final p=widget.archive.named(name)!;
              final local=widget.game.players.values.where((v)=>nameKey(v.name)==nameKey(p.name)).firstOrNull;
              if(p.removed || local!=null && !eligible.contains(local)){
                ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Player unavailable for this role.')));return;
              }
              setState((){if(local!=null)choice=local.id;name=p.name;usingExisting=true;});
            })]]],
      if(outOfBatters && !terminal) Text(solo?'Final batter · innings will end.':'The remaining batter continues alone.'),
      if(terminal) Padding(padding:const EdgeInsets.only(top:12),child:Text(
        winning?'The target was reached before the dismissal.':'The over limit ends this innings.')),
      const SizedBox(height:12),FilledButton(onPressed:valid && !duplicateNew?submit:null,
        child:Text(winning?'Record winning delivery':'Record wicket'))]);
  }
}
