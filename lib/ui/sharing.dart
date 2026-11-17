import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/live.dart';
import 'directory.dart';
import 'theme.dart';

Future<void> shareScores(BuildContext c,LiveScores live,String id)=>sheet<void>(c,'Live scoreboard',
  ListenableBuilder(listenable:live,builder:(context,_){
    final url=live.link(id);
    return Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      if(!live.configured)const Text('Connect your Firebase project using the setup in LIVE.md to publish spectator links.')
      else ...[
        const Text('Anyone with the link can watch scores and player stats.'),
        if(live.status.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(live.status)),
        if(url==null)FilledButton(onPressed:()=>playerAction(context,()=>live.enable(id)),child:const Text('Publish scoreboard'))
        else ...[SelectableText(url),FilledButton.icon(icon:const Icon(Icons.copy),label:const Text('Copy spectator link'),
          onPressed:()async{await Clipboard.setData(ClipboardData(text:url));if(context.mounted)Navigator.pop(context);})],
        if(!live.backup)TextButton(onPressed:()=>playerAction(context,live.enableBackup),
          child:const Text('Also back up all matches and players privately'))
        else const Text('Private cloud backup enabled')]]);}));
