import 'package:flutter/material.dart';
import '../domain/model.dart';
import '../domain/match.dart';
import '../domain/score.dart';
import '../state/controller.dart';
import 'entry.dart';
import '../state/archive.dart';
import 'directory.dart';
import '../data/live.dart';
import 'sharing.dart';
import 'player_picker.dart';
import 'scorecard.dart';
import 'roster.dart';
import 'settings.dart';
import 'theme.dart';
import 'history_editor.dart';

class MatchScreen extends StatefulWidget {
  final MatchController controller;
  final MatchArchive archive;
  final LiveScores live;
  final MatchItem item;
  final Future<void> Function(Game) onRematch;
  const MatchScreen(this.controller,{required this.onRematch,required this.archive,required this.live,required this.item,super.key});
  @override
  State<MatchScreen> createState()=>_MatchScreenState();
}
class _MatchScreenState extends State<MatchScreen> {
  int tab=0;
  bool _historyCheckpointed=false;
  MatchController get ctl=>widget.controller;
  Game get game=>ctl.game;
  Score get score=>ctl.board.last;
  bool get complete=>game.innings.length==2 && score.closed;
  Future<void> save(Game? next) async {
    if(next==null || !mounted || ctl.saving) return;
    try { await ctl.commit(next); }
    on ArgumentError catch(e){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content:Text(e.message.toString()))); }
    catch(_){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('Could not save. Your previous score is intact. Try again.'))); }
  }
  Future<void> editHistory(int innings,[int? delivery]) async {
    final next=await sheet<Game>(context,'Correct innings ${innings+1}',HistoryEditor(game,innings,delivery:delivery));
    if(next==null || !mounted)return;
    final revised=scores(next)[innings];
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Save correction?'),
      content:Text('Revised innings: ${revised.runs}/${revised.wickets} (${overText(revised.balls)} ov). Statistics will update. A match-only snapshot is kept before the first correction in this editing session.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
    if(yes==true){
      if(!_historyCheckpointed){await widget.archive.checkpointMatch(widget.item.id);_historyCheckpointed=true;}
      await save(next);
    }
  }
  Future<void> rename(String id) async {
    if(score.awaitingBowler)return;
    final p=game.players[id]!;
    if(p.name.isNotEmpty)return;
    final name=await editName(context,'Rename ${p.label}',p.name,hint:p.fallback);
    if(name!=null) await save(game.copy(players:{...game.players,id:p.rename(name)}));
  }
  Future<void> pick(PlayerAction action,{bool partner=false}) async {
    final title=switch(action){
      PlayerAction.changeOver=>'Bowler for this over',
      PlayerAction.cut || PlayerAction.nextOver=>'Next bowler',
      PlayerAction.replace=>score.deliveries.isEmpty?'Select opener':'Batter selection',
      PlayerAction.bench=>'Bench a batter',
    };
    await save(await sheet<Game>(context,title,PlayerPicker(game,score,action,partner:partner,archive:widget.archive)));
  }
  Future<void> wicket() async => save(await sheet<Game>(context,'Record wicket',
    EntryForm(game,score,archive:widget.archive,target:ctl.board.length==2?ctl.board.first.runs+1:null)));
  Future<void> record(BallType type,[int? number]) async {
    final n=number ?? await sheet<int>(context,switch(type){
      BallType.wide=>'Wide · additional runs',BallType.noBall=>'No ball · runs off the bat',
      BallType.bye=>'Bye runs',BallType.bat=>'Runs off the bat'},RunPicker(minimum:type==BallType.bye?1:0));
    if(n!=null) await save(append(game,Ball(type,n,rebowl:game.rebowl)));
  }
  Future<void> declare() async {
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Declare this innings?'),content:Text('${game.teams[game.innings.last.team]} will finish on ${score.runs}/${score.wickets}.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Keep scoring')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Declare'))]));
    if(yes==true) await save(append(game,const Declare()));
  }
  Future<void> rematch() async {
    final first=await sheet<int>(context,'Who bats first?',Builder(builder:(c)=>Column(children:[
      for(int i=0;i<2;i++) ListTile(leading:const Icon(Icons.sports_cricket),title:Text(game.teams[i]),
        onTap:()=>Navigator.pop(c,i)),const Text('Starts a fresh scorecard with the named players from these teams.') ])));
    if(first!=null && mounted){
      try{await widget.onRematch(newGame(previous:game,first:first));}
      catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not create rematch. Try again.')));}
    }
  }
  Future<void> menu(String item) async {
    switch(item){
      case 'addPlayers': await save(await sheet<Game>(context,'Add team players',RosterForm(game,widget.archive)));
      case 'share': await shareScores(context,widget.live,widget.item.id);
      case 'stats': await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>StatsPage(widget.archive,series:widget.item.series)));
      case 'rules': await save(await sheet<Game>(context,'Match settings',RulesForm(game)));
      case 'swapTeam': await save(newGame(previous:game,first:1-game.innings.first.team));
      case 'correctOver': await pick(PlayerAction.changeOver);
      case 'bench': await pick(PlayerAction.bench);
      case 'declare': await declare();
      case 'roster':
        final id=await sheet<String>(context,'Players',Builder(builder:(c)=>Column(
          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          for(int t=0;t<2;t++) ...[Tag(game.teams[t],color:lime),
            for(final p in game.players.values.where((p)=>p.team==t && p.name.isEmpty)) ListTile(
              title:Text(p.label),trailing:const Icon(Icons.edit_outlined),
              onTap:()=>Navigator.pop(c,p.id))]])));
        if(id!=null && mounted) await rename(id);
    }
  }
  @override
  Widget build(BuildContext c)=>ListenableBuilder(listenable:ctl,builder:(c,_)=>Scaffold(
    appBar:AppBar(titleSpacing:16,title:Row(children:[Container(width:30,height:30,
      decoration:BoxDecoration(color:lime,borderRadius:BorderRadius.circular(9)),
      child:const Icon(Icons.sports_cricket,color:ink,size:19)),const SizedBox(width:10),
      const Text('QwikScorer',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:-1))]),
      actions:[PopupMenuButton<String>(tooltip:'Match options',onSelected:menu,itemBuilder:(_)=>[
        const PopupMenuItem(value:'share',child:Text('Share live scoreboard')),
        const PopupMenuItem(value:'stats',child:Text('Player stats')),
        const PopupMenuItem(value:'rules',child:Text('Match settings')),
        const PopupMenuItem(value:'addPlayers',child:Text('Add team players')),
        if(!score.awaitingBowler && game.players.values.any((p)=>p.name.isEmpty)) const PopupMenuItem(value:'roster',child:Text('Identify unnamed player')),
        if(score.deliveries.isNotEmpty) const PopupMenuItem(value:'correctOver',child:Text('Correct over bowler')),
        if(!score.closed) const PopupMenuItem(value:'bench',child:Text('Bench a batter')),
        if(game.innings.length==1 && !score.closed && score.deliveries.isEmpty)
          const PopupMenuItem(value:'swapTeam',child:Text('Swap batting team')),
        if(!score.closed) const PopupMenuItem(value:'declare',child:Text('Declare innings'))])]),
    body:SafeArea(child:Align(alignment:Alignment.topCenter,child:ConstrainedBox(
      constraints:const BoxConstraints(maxWidth:680),child:AbsorbPointer(absorbing:ctl.saving,
        child:tab==0?live():Scorebook(game,ctl.board,null,history:tab==2,editBall:(i,d)=>editHistory(i,d),editPlayers:(i)=>editHistory(i)))))),
    bottomNavigationBar:NavigationBar(height:65,selectedIndex:tab,
      onDestinationSelected:(i)=>setState(()=>tab=i),destinations:const [
      NavigationDestination(icon:Icon(Icons.sports_cricket_outlined),label:'Scorer'),
      NavigationDestination(icon:Icon(Icons.table_rows_outlined),label:'Scorecard'),
      NavigationDestination(icon:Icon(Icons.history),label:'Ball log')])));

  Widget live()=>score.awaitingBowler && !score.closed ? ListView(padding:const EdgeInsets.all(16),
    children:[nextOver(),const SizedBox(height:12),headline()]):LayoutBuilder(builder:(c,limits)=>SingleChildScrollView(padding:const EdgeInsets.fromLTRB(16,4,16,12),
    child:ConstrainedBox(constraints:BoxConstraints(minHeight:(limits.maxHeight-16).clamp(0,double.infinity).toDouble()),
      child:Column(mainAxisAlignment:MainAxisAlignment.spaceBetween,crossAxisAlignment:CrossAxisAlignment.stretch,
        children:[Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          headline(),const SizedBox(height:10),if(!score.closed) ...[crease(),overStrip()]]),
          if(score.closed) finish() else if(score.awaitingBowler) nextOver() else pad()]))));

  Widget headline(){
    final s=score;
    final chase=game.innings.length==2;
    return Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:lime,
      borderRadius:BorderRadius.circular(18)),child:DefaultTextStyle(style:const TextStyle(color:ink),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Tag('Innings 0${game.innings.length}',color:ink),const Spacer(),
          Tag(s.closed?s.end!:'● Live',color:ink)]),
        const SizedBox(height:8),Text(game.teams[game.innings.last.team],style:const TextStyle(
          fontSize:20,fontWeight:FontWeight.w700,color:ink)),
        Wrap(spacing:16,crossAxisAlignment:WrapCrossAlignment.center,children:[Text('${s.runs}/${s.wickets}',
          style:const TextStyle(fontSize:54,height:1.05,letterSpacing:-3,fontWeight:FontWeight.w900)),
          Text('${overText(s.balls)} / ${game.overs} ov',style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold))]),
        const Divider(color:Color(0x55000000)),
        for(final side in [0,1]) if(side != game.innings.last.team)
          Row(children:[Expanded(child:Text(game.teams[side],style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold))),
            Text(chase?'${ctl.board.first.runs}/${ctl.board.first.wickets} (${overText(ctl.board.first.balls)} ov)':'Yet to bat',
              style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold))]),
        if(chase)...[const SizedBox(height:8),Text(complete?outcome(game,ctl.board):
          'Need ${ctl.board.first.runs+1-s.runs} from ${game.overs*6-s.balls} balls',
          style:const TextStyle(fontWeight:FontWeight.w700))]])));
  }
  Widget crease(){
    Widget player(String id,bool facing){
      final b=score.batting[id]!;
      return InkWell(onTap:()=>pick(PlayerAction.replace,partner:!facing),child:Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:9),
        child:Row(children:[Icon(facing?Icons.play_arrow:Icons.person_outline,color:facing?lime:muted,size:18),
          const SizedBox(width:8),Expanded(child:Text(game.label(id),style:const TextStyle(fontWeight:FontWeight.bold))),
          Text('${b.runs} (${b.balls})',style:const TextStyle(fontWeight:FontWeight.bold)),
          IconButton(tooltip:'${score.deliveries.isEmpty?'Select opener':'Replace batter'} · ${game.label(id)}',
            onPressed:()=>pick(PlayerAction.replace,partner:!facing),icon:const Icon(Icons.person_search_outlined,size:20))])));
    }
    return Container(decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(14)),
      child:Column(children:[Row(children:[Expanded(child:Column(children:[player(score.striker,true),
        if(score.partner!=null)player(score.partner!,false) else const Padding(padding:EdgeInsets.all(6),child:Tag('Solo batting'))])),
        IconButton(tooltip:'Swap strike',onPressed:score.partner==null?null:()=>save(append(game,const Swap())),icon:const Icon(Icons.swap_vert))]),
        const Divider(height:1),Row(children:[const SizedBox(width:12),const Icon(Icons.sports_baseball_outlined,color:muted,size:17),
          const SizedBox(width:8),Expanded(child:InkWell(onTap:()=>pick(PlayerAction.changeOver),child:Text(game.label(score.bowler)))),
          Text('${score.bowling[score.bowler]?.wickets??0}/${score.bowling[score.bowler]?.runs??0}'),
          IconButton(tooltip:'Change bowler',onPressed:()=>pick(PlayerAction.changeOver),icon:const Icon(Icons.sync_alt))])]));
  }
  Widget nextOver()=>Container(padding:const EdgeInsets.all(16),
    decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Tag('Over ${score.balls~/6} complete',color:lime),const SizedBox(height:8),
      Text('Choose next bowler',style:Theme.of(context).textTheme.titleLarge),
      const SizedBox(height:8),
      Wrap(spacing:8,runSpacing:6,children:[
        for(final p in game.players.values.where((p)=>p.team!=game.innings.last.team))
          ActionChip(onPressed:()=>save(append(game,ChangeBowler(p.id))),
            label:Text(p.id==score.bowler?'Continue with ${p.label}':p.label)),
        ActionChip(avatar:const Icon(Icons.add,size:18),label:const Text('New bowler'),
          onPressed:()=>pick(PlayerAction.nextOver))]),
      TextButton.icon(onPressed:()=>save(undoBall(game)),icon:const Icon(Icons.undo),label:const Text('Undo last delivery'))]));
  Widget overStrip(){
    final current=score.balls~/6;
    final events=score.deliveries.where((l)=>l.number~/6==current).toList();
    return Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Row(children:[
      Tag('Over ${current+1}'),const SizedBox(width:10),Expanded(child:SingleChildScrollView(
        reverse:true,scrollDirection:Axis.horizontal,child:Row(children:[
          for(final l in events) token(l.ball.mark,l.dismissed!=null?coral:lime),
          for(int n=score.balls%6;n<6;n++)token('·',muted)])))]));
  }
  Widget token(String value,Color color)=>Container(constraints:const BoxConstraints(minWidth:26),
    alignment:Alignment.center,margin:const EdgeInsets.only(right:4),padding:const EdgeInsets.all(4),
    decoration:BoxDecoration(border:Border.all(color:edge),borderRadius:BorderRadius.circular(16)),
    child:Text(value,style:TextStyle(color:color,fontSize:12,fontWeight:FontWeight.bold)));
  Widget key(String label,VoidCallback? action,{Color bg=panel,Color fg=Colors.white,String? hint})=>
    Expanded(child:Padding(padding:const EdgeInsets.all(3),child:Semantics(label:hint,child:
      FilledButton(onPressed:action,style:FilledButton.styleFrom(backgroundColor:bg,foregroundColor:fg,
        padding:const EdgeInsets.symmetric(vertical:8,horizontal:2),minimumSize:const Size(0,52)),
        child:Text(label,textAlign:TextAlign.center,style:TextStyle(fontSize:label.length<=2?23:16,
          fontWeight:FontWeight.w800))))));
  bool get canUndo=>ctl.board.any((s)=>s.deliveries.isNotEmpty);
  Widget pad()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Tag('Record delivery'),const SizedBox(height:5),
    Row(children:[for(final i in [0,1,2,3]) key('$i',()=>record(BallType.bat,i),hint:'$i runs')]),
    Row(children:[for(final i in [4,6]) key('$i',()=>record(BallType.bat,i),bg:const Color(0xff354134),fg:lime),
      key('More',()=>record(BallType.bat)),key('Wicket',()=>wicket(),bg:coral,fg:ink)]),
    Row(children:[key('WD',()=>record(BallType.wide),fg:amber,hint:'Wide'),
      key('NB',()=>record(BallType.noBall),fg:amber,hint:'No ball'),
      key('BYE',()=>record(BallType.bye),fg:amber),key('Undo',canUndo?()=>save(undoBall(game)):null)])]);
  Widget finish()=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const SizedBox(height:24),Text(complete?'Full time':'Innings break',style:Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height:8),Text(complete?outcome(game,ctl.board):
      '${game.teams[1-game.innings.first.team]} need ${score.runs+1} runs to win.'),
    const SizedBox(height:18),FilledButton(onPressed:complete?rematch:()=>save(chase(game)),
      child:Text(complete?'Rematch with same teams':'Start chase')),
    if(score.end=='Declared') TextButton(onPressed:()=>save(reopen(game)),child:const Text('Reopen innings')),
    if(canUndo) TextButton.icon(onPressed:()=>save(undoBall(game)),icon:const Icon(Icons.undo),label:const Text('Undo last delivery'))]);
}
