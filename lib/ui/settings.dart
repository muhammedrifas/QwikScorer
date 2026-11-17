import 'package:flutter/material.dart';
import '../domain/model.dart';
import '../domain/match.dart';

class RulesForm extends StatefulWidget {
  final Game game;
  const RulesForm(this.game,{super.key});
  @override
  State<RulesForm> createState()=>_RulesState();
}

class _RulesState extends State<RulesForm> {
  late bool rebowl = widget.game.rebowl;
  late int? overs = widget.game.overs;
  late final names = [...widget.game.teams];
  late final sizes = [for (final size in widget.game.teamSizes) size?.toString() ?? ''];
  bool get before => widget.game.innings.length == 1 &&
      !widget.game.innings.first.events.any((e) => e is Ball || e is Declare);
  bool validSize(String s) => s.isEmpty || (int.tryParse(s) ?? 0) > 0 && (int.tryParse(s) ?? 0) <= 999;

  void apply() {
    final game = widget.game;
    final counts = sizes.map(int.tryParse).toList();
    var next = game.copy(overs:overs, teams:names, rebowl:rebowl, teamSizes:counts);
    final first = game.innings.first.team;
    // Changing between single-player and paired openings establishes a new crease.
    if ((counts[first] == 1) != (game.teamSizes[first] == 1)) {
      next = newGame(previous:next, first:first);
    }
    Navigator.pop(context,next);
  }

  @override
  Widget build(BuildContext c) => Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    for (int i=0; i<2; i++) Padding(padding:const EdgeInsets.only(bottom:12), child:Row(children:[
      Expanded(flex:2,child:TextFormField(initialValue:names[i],maxLength:48,
        decoration:InputDecoration(labelText:'Team ${i+1}',counterText:''),
        onChanged:(v)=>setState(()=>names[i]=v.trim()))),
      const SizedBox(width:8),Expanded(child:TextFormField(enabled:before,initialValue:sizes[i],
        keyboardType:TextInputType.number,
        decoration:const InputDecoration(labelText:'Batters',hintText:'Open'),
        onChanged:(v)=>setState(()=>sizes[i]=v.trim()))) ])),
    const Padding(padding:EdgeInsets.only(bottom:16),child:Text('Leave batters blank to add players as you go.')),
    TextFormField(enabled:before,initialValue:'${widget.game.overs}',keyboardType:TextInputType.number,
      decoration:InputDecoration(labelText:'Overs per innings',helperText:before?'1–999 overs':'Locked after the first ball'),
      onChanged:(v)=>setState(()=>overs=int.tryParse(v))),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Re-bowl wides and no-balls'),
      subtitle:const Text('Applies to future deliveries.'),value:rebowl,onChanged:(v)=>setState(()=>rebowl=v)),
    FilledButton(onPressed:overs!=null && overs!>0 && overs!<=999 && names.every((s)=>s.isNotEmpty) && sizes.every(validSize)
      ? apply:null,child:const Text('Save settings'))]);
}
