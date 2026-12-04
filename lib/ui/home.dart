import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/match.dart';
import '../domain/model.dart';
import '../state/archive.dart';
import '../state/controller.dart';
import 'match_screen.dart';
import 'theme.dart';
import 'directory.dart';
import 'roster.dart';
import '../data/live.dart';
import 'sharing.dart';
import 'cloud_account.dart';

class MatchHome extends StatefulWidget {
  final MatchArchive archive;
  final LiveScores live;
  final Tournament? tournament;
  const MatchHome({required this.archive,required this.live,this.tournament,super.key});
  @override
  State<MatchHome> createState()=>_HomeState();
}

class _HomeState extends State<MatchHome> {
  bool busy=false, finishedOnly=false;
  MatchArchive get archive=>widget.archive;
  Tournament? get series=>archive.tournaments.where((t)=>t.id==widget.tournament?.id).firstOrNull;
  Future<void> act(Future<void> Function() operation) async {
    if(busy)return;
    setState(()=>busy=true);
    try {await operation();}
    catch(e){if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not complete that action. Try again.')));}
    finally {if(mounted)setState(()=>busy=false);}
  }
  void showGame(MatchItem item,Game game){
    Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>_MatchPage(archive,item,game,widget.live)));
  }
  Future<void> openItem(MatchItem item) async {
    final game=await archive.open(item.id);
    if(!mounted)return;
    if(item.series!=null && item.slots==null){
      final t=archive.tournaments.firstWhere((t)=>t.id==item.series);
      final linked=await sheet<List<String>>(context,'Link this older fixture',
        _Fixture(t.teams,labels:game.teams));
      if(linked==null || !mounted)return;
      await archive.update(item.id,game,link:[for(final name in linked)t.teams.indexOf(name)]);
    }
    if(mounted)showGame(item,game);
  }
  Future<void> start() async {
    var game=newGame();
    if(series!=null){
      final teams=await sheet<List<String>>(context,'Choose the teams',_Fixture(series!.teams));
      if(teams==null || !mounted)return;
      game=archive.withTeamRoster(game.copy(teams:teams,overs:series!.oversPerInnings),series!,series!.identify(teams)!);
    }
    final item=await archive.create(game,series:series?.id);
    if(mounted)showGame(item,game);
  }
  void openSeries(Tournament t){
    Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>MatchHome(archive:archive,live:widget.live,tournament:t)));
  }
  Future<void> createSeries() async {
    final result=await sheet<(String,List<String>,int)>(context,'New tournament',const _TournamentForm());
    if(result==null)return;
    final t=await archive.tournament(result.$1,result.$2,oversPerInnings:result.$3);
    if(mounted)openSeries(t);
  }
  Future<void> copyRoster() async {
    final names=<String,String>{};
    for(final game in archive.scoped(series!.id)){
      if(!game.innings.any((i)=>i.events.any((e)=>e is Ball)))continue;
      for(final player in game.players.values){
        final p=archive.profiles[player.profile];
        if(p!=null)names[p.id]=p.name;
      }
    }
    final sorted=names.values.toList()..sort((a,b)=>a.toLowerCase().compareTo(b.toLowerCase()));
    if(sorted.isNotEmpty)await Clipboard.setData(ClipboardData(text:sorted.join('\n')));
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(
      sorted.isEmpty?'No named players in started matches.':'Copied ${sorted.length} player names.')));
  }
  Future<void> remove({MatchItem? match,Tournament? tournament}) async {
    final count=archive.matches.where((m)=>m.series==tournament?.id).length;
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:Text(match==null?'Delete tournament?':'Delete match?'),
      content:Text(match!=null?'Delete the scorecard for ${match.title}?':
        'Delete ${tournament!.name} and its $count saved matches?'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]));
    if(yes!=true)return;
    if(match!=null){await archive.deleteMatch(match.id);}
    else {await archive.deleteSeries(tournament!.id);if(mounted && widget.tournament!=null)Navigator.pop(context);}
  }

  @override
  Widget build(BuildContext context)=>ListenableBuilder(listenable:archive,builder:(c,_){
    final items=archive.matches.where((m)=>(series==null || m.series==series!.id) && (!finishedOnly || m.finished)).toList();
    return Scaffold(appBar:AppBar(title:Text(series?.name??'QwikScorer',style:const TextStyle(fontWeight:FontWeight.w900)),
      actions:[if(series==null)IconButton(tooltip:'Cloud account & recovery',icon:const Icon(Icons.cloud_outlined),onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>CloudAccount(widget.live)))),if(series!=null)IconButton(tooltip:'Copy match roster names',onPressed:busy?null:()=>act(copyRoster),icon:const Icon(Icons.copy)),if(series!=null)IconButton(tooltip:'Share tournament',onPressed:()=>shareScores(c,widget.live,series!.id),icon:const Icon(Icons.share)),if(series!=null)IconButton(tooltip:'Delete tournament',onPressed:busy?null:()=>act(()=>remove(tournament:series)),icon:const Icon(Icons.delete_outline))]),
      body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:720),
        child:ListView(padding:const EdgeInsets.fromLTRB(16,8,16,32),children:[
        Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:lime,borderRadius:BorderRadius.circular(20)),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Tag(series==null?'Match centre':'Tournament',color:ink),
            const SizedBox(height:8),Text(series==null?'Your matches':series!.name,style:const TextStyle(color:ink,fontSize:32,fontWeight:FontWeight.w900)),
            if(series!=null)Text(series!.teams.join(' · '),style:const TextStyle(color:ink)),
            const SizedBox(height:16),FilledButton.icon(style:FilledButton.styleFrom(backgroundColor:ink,foregroundColor:lime),
              onPressed:busy?null:()=>act(start),icon:const Icon(Icons.add),label:const Text('New match'))])),
        Wrap(spacing:8,children:[
          if(series==null)TextButton.icon(icon:const Icon(Icons.people_outline),label:const Text('Local players'),
            onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DirectoryPage(archive))))
          else TextButton.icon(icon:const Icon(Icons.groups),label:const Text('Team rosters'),
            onPressed:()=>sheet<void>(context,'Team rosters',TournamentRoster(archive,series!))),
          TextButton.icon(icon:const Icon(Icons.bar_chart),label:const Text('Player stats'),onPressed:()=>
            Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>StatsPage(archive,series:series?.id))))]),
        if(series==null)...[
          const SizedBox(height:18),Row(children:[const Expanded(child:Tag('Tournaments')),
            TextButton.icon(onPressed:busy?null:()=>act(createSeries),icon:const Icon(Icons.add),label:const Text('New tournament'))]),
          for(final t in archive.tournaments) Card(color:panel,child:ListTile(leading:const Icon(Icons.emoji_events_outlined,color:amber),
            title:Text(t.name),subtitle:Text('${t.teams.length} teams · ${archive.matches.where((m)=>m.series==t.id).length} matches'),
            trailing:const Icon(Icons.chevron_right),onTap:()=>openSeries(t)))],
        const SizedBox(height:20),Row(children:[const Expanded(child:Tag('Match history')),
          FilterChip(label:const Text('Finished only'),selected:finishedOnly,onSelected:(v)=>setState(()=>finishedOnly=v))]),
        if(items.isEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:24),
          child:Text(finishedOnly?'No finished matches yet.':'Your first scorecard will appear here.')),
        for(final item in items) Card(color:panel,child:ListTile(
          leading:Icon(item.finished?Icons.flag_outlined:Icons.sports_cricket,color:item.finished?muted:lime),
          title:Text(item.title),subtitle:Text('${item.finished?'Finished':'In play'} · ${MaterialLocalizations.of(c).formatShortDate(DateTime.fromMillisecondsSinceEpoch(item.created))}\n${item.summary}'),
          isThreeLine:true,onTap:busy?null:()=>act(()=>openItem(item)),
          trailing:IconButton(tooltip:'Delete match',onPressed:busy?null:()=>act(()=>remove(match:item)),icon:const Icon(Icons.delete_outline))))])))));
  });
}

class _MatchPage extends StatefulWidget {
  final MatchArchive archive;
  final MatchItem item;
  final Game game;
  final LiveScores live;
  const _MatchPage(this.archive,this.item,this.game,this.live);
  @override
  State<_MatchPage> createState()=>_MatchPageState();
}
class _MatchPageState extends State<_MatchPage> {
  late final ctl=MatchController(widget.archive.games[widget.item.id]??widget.game,
    (game)=>widget.archive.update(widget.item.id,game),
    committed:()=>widget.archive.games[widget.item.id]!);
  @override
  void dispose(){ctl.dispose();super.dispose();}
  @override
  Widget build(BuildContext c)=>MatchScreen(ctl,live:widget.live,archive:widget.archive,item:widget.item,onRematch:(game) async {
    final archive=widget.archive;
    final live=widget.live;
    final item=await archive.create(game,series:widget.item.series);
    if(mounted)Navigator.pushReplacement(context,MaterialPageRoute<void>(
      builder:(_)=>_MatchPage(archive,item,game,live)));
  });
}

class _Fixture extends StatefulWidget {
  final List<String> teams;
  final List<String>? labels;
  const _Fixture(this.teams,{this.labels});
  @override
  State<_Fixture> createState()=>_FixtureState();
}
class _FixtureState extends State<_Fixture> {
  int bat=0,field=1;
  @override
  Widget build(BuildContext c)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    for(final batting in [true,false]) Padding(padding:const EdgeInsets.only(bottom:12),child:DropdownButtonFormField<int>(
      key:ValueKey((batting,bat,field)),initialValue:batting?bat:field,isExpanded:true,
      decoration:InputDecoration(labelText:widget.labels==null?(batting?'Batting first':'Fielding first'):'Tournament team for ${widget.labels![batting?0:1]}'),
      items:[for(var i=0;i<widget.teams.length;i++)DropdownMenuItem(value:i,child:Text(widget.teams[i]))],
      onChanged:(v)=>setState((){
        if(batting){if(v==field)field=bat;bat=v!;}else{if(v==bat)bat=field;field=v!;}
      }))),
    FilledButton(onPressed:()=>Navigator.pop(c,[widget.teams[bat],widget.teams[field]]),child:Text(widget.labels==null?'Start match':'Link teams and use match names'))]);
}

class _TournamentForm extends StatefulWidget {
  const _TournamentForm();
  @override
  State<_TournamentForm> createState()=>_TournamentState();
}
class _TournamentState extends State<_TournamentForm> {
  String name='',names='',count='';
  int? overs=defaultOvers;
  @override
  Widget build(BuildContext c){
    final n=int.tryParse(count)??0;
    final entered=names.split(RegExp(r'[,\n]')).map((s)=>s.trim()).where((s)=>s.isNotEmpty).toList();
    final teams=n>=2 && n<=256?List.generate(n,(i)=>i<entered.length?entered[i]:'Team ${i+1}'):<String>[];
    final valid=teams.isNotEmpty && entered.length<=n && teams.map((s)=>s.toLowerCase()).toSet().length==n;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      TextField(decoration:const InputDecoration(labelText:'Tournament name (optional)'),maxLength:60,onChanged:(v)=>name=v),
      TextField(decoration:const InputDecoration(labelText:'Number of teams',hintText:'2–256'),keyboardType:TextInputType.number,
        onChanged:(v)=>setState(()=>count=v)),
      const SizedBox(height:12),TextFormField(initialValue:'$defaultOvers',keyboardType:TextInputType.number,
        decoration:InputDecoration(labelText:'Overs per innings',errorText:overs==null || overs!<1 || overs!>999?'Enter 1–999 overs':null),
        onChanged:(v)=>setState(()=>overs=int.tryParse(v.trim()))),
      const SizedBox(height:12),TextField(minLines:2,maxLines:5,decoration:const InputDecoration(labelText:'Team names (optional)',hintText:'One per line or separated by commas'),
        onChanged:(v)=>setState(()=>names=v)),
      if(n>=2 && !valid)const Text('Use distinct team names within the team count.'),
      const SizedBox(height:16),FilledButton(onPressed:valid && overs!=null && overs!>=1 && overs!<=999?()=>Navigator.pop(c,(name,teams,overs!)):null,child:const Text('Create tournament'))]);
  }
}
