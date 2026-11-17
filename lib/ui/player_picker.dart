import 'package:flutter/material.dart';
import '../domain/model.dart';
import '../domain/match.dart';
import '../domain/score.dart';
import '../state/archive.dart';
import '../domain/players.dart';

enum PlayerAction { replace, bench, changeOver, cut, nextOver }

class PlayerPicker extends StatefulWidget {
  final Game game;
  final Score score;
  final PlayerAction initial;
  final bool partner;
  final MatchArchive? archive;
  const PlayerPicker(this.game,this.score,this.initial,{this.partner=false,this.archive,super.key});
  @override
  State<PlayerPicker> createState()=>_PickerState();
}

class _PickerState extends State<PlayerPicker> {
  late PlayerAction action=widget.initial;
  late bool partner=widget.partner;
  late bool adding=widget.initial==PlayerAction.nextOver;
  String name='';
  Game get game=>widget.game;
  Score get s=>widget.score;
  bool get batting=>action==PlayerAction.replace || action==PlayerAction.bench;
  bool get opening=>s.deliveries.isEmpty && batting;
  int get team=>batting?game.innings.last.team:1-game.innings.last.team;
  String get outgoing=>partner?s.partner!:s.striker;
  int get over=>s.awaitingBowler || s.closed && s.deliveries.isNotEmpty
      ? s.deliveries.last.number~/6 : s.balls~/6;

  bool eligible(Player p) {
    if(p.team!=team)return false;
    if(!batting)return action==PlayerAction.changeOver || p.id!=s.bowler || action==PlayerAction.nextOver;
    if(p.id==outgoing || s.batting[p.id]?.out!=null)return false;
    if(opening && action==PlayerAction.replace)return true;
    if(p.id==s.striker || p.id==s.partner)return false;
    if(action==PlayerAction.replace && s.batting.containsKey(p.id)){
      // A benched player can receive this stint only if both histories fit together.
      try { append(game,CorrectBatter(outgoing,p.id)); } on StateError { return false; }
    }
    return true;
  }

  void choose(String? selected,{bool solo=false}){
    final squad=Squad(game.players);
    final id=solo?null:selected??squad.add(team,batting?'Batter':'Bowler',name);
    final Game updated;
    if(action==PlayerAction.replace && opening){
      updated=setOpener(game,partner,id!,squad.players);
    } else {
      final Play play=switch(action){
        PlayerAction.changeOver=>CorrectOver(over,id!),
        PlayerAction.cut || PlayerAction.nextOver=>ChangeBowler(id!),
        PlayerAction.replace=>CorrectBatter(outgoing,id!),
        PlayerAction.bench=>Bench(partner,id),
      };
      updated=append(game,play,players:squad.players);
    }
    Navigator.pop(context,updated);
  }

  @override
  Widget build(BuildContext c){
    final options=game.players.values.where(eligible);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      if(batting && !opening)...[
        SegmentedButton<PlayerAction>(showSelectedIcon:false,segments:const [
          ButtonSegment(value:PlayerAction.replace,label:Text('Replace batter')),
          ButtonSegment(value:PlayerAction.bench,label:Text('Bench batter'))],
          selected:{action},onSelectionChanged:(v)=>setState(()=>action=v.single))],
      if(!batting && action!=PlayerAction.nextOver && !s.closed && !s.awaitingBowler)...[
        SegmentedButton<PlayerAction>(showSelectedIcon:false,segments:const [
          ButtonSegment(value:PlayerAction.changeOver,label:Text('Change bowler')),
          ButtonSegment(value:PlayerAction.cut,label:Text('Over cut'))],
          selected:{action},onSelectionChanged:(v)=>setState(()=>action=v.single))],
      Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(switch(action){
        PlayerAction.changeOver=>'Credit every delivery in over ${over+1} to the selected bowler.',
        PlayerAction.cut=>'Switch bowlers from the next delivery. Earlier figures stay with each bowler.',
        PlayerAction.nextOver=>'Select the bowler for the next over.',
        PlayerAction.replace=>opening?'Choose the opener for this end.':'Transfer ${game.label(outgoing)}’s current stint to the selected batter.',
        PlayerAction.bench=>'Bench ${game.label(outgoing)} from the next ball. Their figures are kept.',
      })),
      if(widget.initial==PlayerAction.bench && s.partner!=null)
        Wrap(spacing:8,children:[for(final end in [false,true])ChoiceChip(
          label:Text(game.label(end?s.partner!:s.striker)),selected:partner==end,
          onSelected:(_)=>setState(()=>partner=end))]),
      Wrap(spacing:8,runSpacing:6,children:[
        for(final p in options) ActionChip(label:Text(p.label),onPressed:()=>choose(p.id)),
        ActionChip(avatar:const Icon(Icons.add,size:17),label:Text(batting?'New batter':'New bowler'),
          onPressed:()=>setState(()=>adding=true)),
        if(action==PlayerAction.bench && s.partner!=null)
          ActionChip(label:const Text('Continue solo'),onPressed:()=>choose(null,solo:true))]),
      if(adding)...[const SizedBox(height:12),TextField(autofocus:true,maxLength:48,
        decoration:const InputDecoration(labelText:'Search or add player',hintText:'Leave blank for a temporary player'),
        onChanged:(v)=>setState(()=>name=v)),
        if(widget.archive!=null)...[
          if(widget.archive!.named(name)!=null)Text('${widget.archive!.named(name)!.name} already exists. Select the player below.'),
          Wrap(spacing:6,runSpacing:4,children:[
            for(final p in widget.archive!.frequent(name).take(name.trim().isEmpty?25:widget.archive!.profiles.length))
              ActionChip(label:Text(p.name),onPressed:(){
                final local=game.players.values.where((v)=>nameKey(v.name)==nameKey(p.name)).firstOrNull;
                if(local!=null && !eligible(local)){
                  ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Already assigned or unavailable for this role.')));
                  return;
                }
                name=p.name;choose(local?.id);
              })])],
        FilledButton(onPressed:widget.archive?.named(name)!=null?null:()=>choose(null),
          child:Text(batting?'Use new batter':'Use new bowler'))]]);
  }
}
