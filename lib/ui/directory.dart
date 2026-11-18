import 'package:flutter/material.dart';
import '../domain/players.dart';
import '../state/archive.dart';
import 'theme.dart';

Future<bool> playerAction(BuildContext c,Future<void> Function() action) async{
  try{await action();return true;}
  catch(e){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(
    e is ArgumentError?e.message.toString():'Could not save this change.')));return false;}
}

class DirectoryPage extends StatefulWidget{
  final MatchArchive archive;
  const DirectoryPage(this.archive,{super.key});
  @override
  State<DirectoryPage> createState()=>_DirectoryState();
}
class _DirectoryState extends State<DirectoryPage>{
  String search='';
  final queryField=TextEditingController();
  @override void dispose(){queryField.dispose();super.dispose();}
  Future<void> edit([Profile? person])async{
    final name=await editName(context,person==null?'Add local player':'Rename player',person?.name??'');
    if(name==null || !mounted)return;
    final existing=widget.archive.named(name);
    if(existing!=null && existing.id!=person?.id){
      queryField.text=existing.name;setState(()=>search=existing.name);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('${existing.name} already exists.')));
      return;
    }
    await playerAction(context,()=>widget.archive.editProfile(name,id:person?.id));
  }
  @override
  Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Local players')),
    floatingActionButton:FloatingActionButton.extended(onPressed:edit,icon:const Icon(Icons.add),label:const Text('Add player')),
    body:ListenableBuilder(listenable:widget.archive,builder:(c,_){
      final people=widget.archive.profiles.values.where((p)=>nameKey(p.name).contains(nameKey(search))).toList()
        ..sort((a,b)=>nameKey(a.name).compareTo(nameKey(b.name)));
      return ListView(padding:const EdgeInsets.fromLTRB(16,8,16,88),children:[
        TextField(controller:queryField,decoration:const InputDecoration(
          labelText:'Search players',prefixIcon:Icon(Icons.search)),onChanged:(s)=>setState(()=>search=s)),
        for(final p in people)ListTile(title:Text(p.name),subtitle:p.removed?const Text('Removed from selection'):null,
          onTap:()=>edit(p),trailing:PopupMenuButton<String>(itemBuilder:(_)=>[
            const PopupMenuItem(value:'rename',child:Text('Rename')),
            PopupMenuItem(value:'toggle',child:Text(p.removed?'Restore player':'Remove player'))],
            onSelected:(v)async{
              if(v=='rename'){await edit(p);return;}
              await playerAction(c,()=>widget.archive.editProfile(p.name,id:p.id,removed:!p.removed));
            })),
        if(people.isEmpty)const Padding(padding:EdgeInsets.all(20),child:Text('No matching players.'))]);
    }));
}

class StatsPage extends StatelessWidget{
  final MatchArchive archive;
  final String? series;
  const StatsPage(this.archive,{this.series,super.key});
  @override
  Widget build(BuildContext c)=>DefaultTabController(length:2,child:Scaffold(
    appBar:AppBar(title:Text(series==null?'Overall player stats':'Tournament stats'),bottom:const TabBar(
      tabs:[Tab(text:'Batting'),Tab(text:'Bowling')])),
    body:ListenableBuilder(listenable:archive,builder:(c,_){
      final totals=playerStats(archive.scoped(series));
      final ids=series==null?archive.profiles.keys.toSet():{
        ...totals.keys,for(final e in archive.squads.entries)if(e.key.startsWith('$series/'))...e.value};
      Widget list(bool bat){
        final sorted=ids.toList()..sort((a,b){
          final x=totals[a]??Figures(),y=totals[b]??Figures();
          final cmp=bat?y.runs.compareTo(x.runs):y.wickets.compareTo(x.wickets);
          return cmp!=0?cmp:archive.profiles[a]!.name.compareTo(archive.profiles[b]!.name);
        });
        if(sorted.isEmpty)return const Center(child:Text('No players yet.'));
        return ListView.builder(itemCount:sorted.length,itemBuilder:(c,i){
          final id=sorted[i],f=totals[id]??Figures();
          return ListTile(title:Text(archive.profiles[id]!.name),subtitle:Text(bat?
            '${f.batInnings} inns · ${f.balls} balls · SR ${f.strikeRate} · HS ${f.high}':
            '${overLabel(f)} ov · ${f.conceded} runs · Econ ${f.economy}'),
            trailing:Text(bat?'${f.runs} runs':'${f.wickets} wkts',style:const TextStyle(color:lime,fontWeight:FontWeight.bold)));
        });
      }
      return TabBarView(children:[list(true),list(false)]);
    })));
  String overLabel(Figures f)=>'${f.legal~/6}.${f.legal%6}';
}

class MemberPicker extends StatefulWidget{
  final MatchArchive archive;
  final Set<String> selected, blocked;
  final ValueChanged<String> toggle;
  const MemberPicker(this.archive,this.selected,this.toggle,{this.blocked=const {},super.key});
  @override
  State<MemberPicker> createState()=>_MemberState();
}
class _MemberState extends State<MemberPicker>{
  String query='';
  @override
  Widget build(BuildContext c)=>ListenableBuilder(listenable:widget.archive,builder:(c,_){
    final people=widget.archive.frequent(query);
    final exact=widget.archive.named(query);
    final selectedPeople = widget.selected
      .map((id) => widget.archive.profiles[id])
      .whereType<Profile>();
    final suggestions = people.where(
      (p) => !widget.selected.contains(p.id),
    );
    final visiblePeople = [
      ...selectedPeople,
      ...(query.trim().isEmpty ? suggestions.take(25) : suggestions),
    ];
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      TextField(maxLength:64,decoration:const InputDecoration(labelText:'Search or add player',
        prefixIcon:Icon(Icons.search)),onChanged:(s)=>setState(()=>query=s)),
      if(query.trim().isNotEmpty && exact!=null)Text('${exact.name} already exists. ${exact.removed?'Restore to select.':'Select their chip below.'}'),
      if(query.trim().isNotEmpty && (exact==null || exact.removed))TextButton.icon(
        icon:const Icon(Icons.person_add_alt),label:Text(exact==null?'Create “${cleanName(query)}”':'Restore ${exact.name}'),
        onPressed:()async{
          final name=cleanName(query);
          if(await playerAction(c,()=>widget.archive.editProfile(name,id:exact?.id)) && mounted){
            final id=widget.archive.named(name)!.id;
            if(!widget.blocked.contains(id) && !widget.selected.contains(id))widget.toggle(id);
          }
        }),
      Wrap(spacing:6,runSpacing:4,children:[for(final p in visiblePeople)
        FilterChip(label:Text(p.name),selected:widget.selected.contains(p.id),
          onSelected:widget.blocked.contains(p.id)?null:(_)=>widget.toggle(p.id))])]);
  });
}
