import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/live.dart';

class CloudAccount extends StatefulWidget {
  final LiveScores live;
  const CloudAccount(this.live,{super.key});
  @override State<CloudAccount> createState()=>_CloudAccountState();
}
class _CloudAccountState extends State<CloudAccount> {
  final email=TextEditingController(),password=TextEditingController();
  bool busy=false;
  String message='';
  @override void initState(){super.initState();email.text=widget.live.email;}
  @override void dispose(){email.dispose();password.dispose();super.dispose();}
  Future<void> run(Future<void> Function() action)async{
    if(busy)return;setState(()=>busy=true);
    try{await action();message=widget.live.status;}
    catch(e){message=e is StateError?e.message:'Could not complete the request. Check connection, account details and Firebase settings.';}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<bool> confirm(String text)async=>await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
    title:const Text('Confirm archive change'),content:Text(text),actions:[
      TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
      FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Continue'))]))==true;
  Future<void> restore(bool cloud)async{
    final Map<String,String> choices;
    if(cloud){choices=await widget.live.cloudSnapshots();}
    else{
      final store=widget.live.archive.store;
      final keys=List<String>.from(jsonDecode(await store.read('recovery-list')??'[]'));
      choices={};
      for(final k in keys){final raw=await store.read(k);if(raw!=null){final j=jsonDecode(raw);choices[k]='${j['time']} · ${j['reason']}';}}
    }
    if(!mounted)return;
    final key=await showDialog<String>(context:context,builder:(c)=>SimpleDialog(title:const Text('Recovery snapshots'),children:[
      if(choices.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('No snapshots yet.')),
      for(final e in choices.entries.toList().reversed)SimpleDialogOption(onPressed:()=>Navigator.pop(c,e.key),child:Text(e.value))]));
    if(key!=null && await confirm('Restore this snapshot? Match snapshots restore only that match; archive snapshots replace the visible archive. The current affected data is saved first.')){
      if(cloud){await widget.live.restoreCloud(key);}else{await widget.live.restoreLocal(key);}
    }
  }
  @override Widget build(BuildContext c){
    final live=widget.live;
    return Scaffold(appBar:AppBar(title:const Text('Cloud account & recovery')),body:ListView(padding:const EdgeInsets.all(20),children:[
      const Text('On the original phone, link an email and password to preserve your existing Firebase identity. On a fresh installation, sign in and restore before scoring. Use one scoring device at a time.'),
      const SizedBox(height:12),if(live.uid.isNotEmpty)SelectableText('Scorer UID: ${live.uid}'),
      if(live.uid.isNotEmpty)TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:live.uid)),child:const Text('Copy UID')),
      TextField(controller:email,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'Email')),
      TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'Password')),
      if(!live.linked)FilledButton(onPressed:busy || !live.configured?null:()=>run(()=>live.linkAccount(email.text,password.text)),child:const Text('Link this device’s existing account')),
      OutlinedButton(onPressed:busy || !live.configured?null:()=>run(()=>live.signIn(email.text,password.text)),child:const Text('Sign in on a fresh installation')),
      TextButton(onPressed:busy || !live.configured?null:()=>run(()async{await live.resetPassword(email.text);live.status='Password reset requested. Check your email.';}),child:const Text('Reset password')),
      const Divider(),
      FilledButton(onPressed:busy || !live.configured?null:()=>run(()async{
        if(await confirm('Publish this device’s archive? Any existing cloud archive is first saved as a separate recovery snapshot. Stop scoring on other devices before continuing.'))await live.publishDevice();
      }),child:const Text('Publish this device / prepare cloud backup')),
      OutlinedButton(onPressed:busy || !live.configured?null:()=>run(()async{
        if(await confirm('Restore the latest cloud archive? Current local records are saved in a recovery snapshot before replacement.'))await live.restoreCloud();
      }),child:const Text('Restore latest cloud archive')),
      TextButton(onPressed:busy || !live.configured?null:()=>run(()=>restore(true)),child:const Text('Cloud recovery snapshots')),
      TextButton(onPressed:busy?null:()=>run(()=>restore(false)),child:const Text('Local recovery snapshots')),
      if(busy)const LinearProgressIndicator(),
      if(message.isNotEmpty)SelectableText(message),
      const SizedBox(height:16),const Text('Do not clear app data or uninstall the original app until you have linked the account, published successfully and verified restoration on another device. Recovery snapshots include private match and player data.'),
    ]));
  }
}
