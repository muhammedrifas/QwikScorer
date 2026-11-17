import 'package:flutter/material.dart';
import 'data/store.dart';
import 'data/live.dart';
import 'state/archive.dart';
import 'ui/home.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(Crease(store:AndroidStore()));
}

class Crease extends StatefulWidget {
  final LocalStore store;
  const Crease({required this.store,super.key});
  @override
  State<Crease> createState()=>_CreaseState();
}
class _CreaseState extends State<Crease> {
  late final archive=MatchArchive(widget.store);
  late final live=LiveScores(archive);
  Future<void> load()async{await archive.load();await live.load();}
  late Future<void> loading=load();
  @override void dispose(){live.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>MaterialApp(title:'Crease',debugShowCheckedModeBanner:false,
    theme:appTheme(),home:FutureBuilder<void>(future:loading,builder:(c,snapshot){
      if(snapshot.hasError) return Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Could not open your saved matches.'),TextButton(onPressed:()=>setState(()=>loading=load()),
          child:const Text('Retry'))])));
      if(snapshot.connectionState!=ConnectionState.done) return const Scaffold(body:Center(child:CircularProgressIndicator()));
      return MatchHome(archive:archive,live:live);
    }));
}
