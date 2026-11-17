import 'package:flutter/material.dart';
import 'data/store.dart';
import 'data/live.dart';
import 'state/archive.dart';
import 'ui/home.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(QwikScorer(store:AndroidStore()));
}

class QwikScorer extends StatefulWidget {
  final LocalStore store;
  const QwikScorer({required this.store,super.key});
  @override
  State<QwikScorer> createState()=>_QwikScorerState();
}
class _QwikScorerState extends State<QwikScorer> {
  late final archive=MatchArchive(widget.store);
  late final live=LiveScores(archive);
  Future<void> load()async{await archive.load();await live.load();}
  late Future<void> loading=load();
  @override void dispose(){live.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>MaterialApp(title:'QwikScorer',debugShowCheckedModeBanner:false,
    theme:appTheme(),home:FutureBuilder<void>(future:loading,builder:(c,snapshot){
      if(snapshot.hasError) return Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Could not open your saved matches.'),TextButton(onPressed:()=>setState(()=>loading=load()),
          child:const Text('Retry'))])));
      if(snapshot.connectionState!=ConnectionState.done) return const Scaffold(body:Center(child:CircularProgressIndicator()));
      return MatchHome(archive:archive,live:live);
    }));
}
