import 'package:flutter/material.dart';

const ink = Color(0xff10191a);
const panel = Color(0xff1c292b);
const edge = Color(0xff394748);
const muted = Color(0xffb3c3c0);
const lime = Color(0xffd1fa66);
const amber = Color(0xffffc47d);
const coral = Color(0xffffaa9c);
ThemeData appTheme() => ThemeData(
  useMaterial3:true, brightness:Brightness.dark,
  colorScheme:ColorScheme.fromSeed(seedColor:lime, brightness:Brightness.dark)
    .copyWith(primary:lime,onPrimary:ink,surface:ink,onSurface:Colors.white),
  scaffoldBackgroundColor:ink,
  appBarTheme:const AppBarThemeData(backgroundColor:ink,foregroundColor:Colors.white,
    scrolledUnderElevation:0),
  bottomSheetTheme:const BottomSheetThemeData(backgroundColor:panel,showDragHandle:true),
  inputDecorationTheme:const InputDecorationThemeData(border:OutlineInputBorder()),
  filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(
    minimumSize:const Size(48,50),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)))),
);
class Tag extends StatelessWidget {
  final String text;
  final Color color;
  const Tag(this.text,{this.color=muted,super.key});
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),style:TextStyle(
    fontSize:11,letterSpacing:1.5,fontWeight:FontWeight.w800,color:color));
}

Future<T?> sheet<T>(BuildContext c, String title, Widget body) => showModalBottomSheet<T>(
  context:c,isScrollControlled:true,useSafeArea:true,builder:(ctx) => Padding(
    padding:EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(ctx).bottom),
    child:SafeArea(top:false,child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(20,0,20,20),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,
        children:[Text(title,style:Theme.of(ctx).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.bold)),
          const SizedBox(height:16),body])))));

Future<String?> editName(BuildContext c,String title,String initial,{String hint='Name'}) =>
  sheet<String>(c,title,_NameField(initial,hint));
class _NameField extends StatefulWidget {
  final String initial,hint;
  const _NameField(this.initial,this.hint);
  @override
  State<_NameField> createState() => _NameFieldState();
}
class _NameFieldState extends State<_NameField> {
  late final field = TextEditingController(text:widget.initial);
  @override
  void dispose(){ field.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext c) => Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    TextField(controller:field,autofocus:true,maxLength:48,textCapitalization:TextCapitalization.words,
      decoration:InputDecoration(labelText:widget.hint),onSubmitted:(s)=>Navigator.pop(c,s.trim())),
    FilledButton(onPressed:()=>Navigator.pop(c,field.text.trim()),child:const Text('Save name'))]);
}
