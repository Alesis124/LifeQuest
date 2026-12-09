import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
class DashboardLayout extends StatefulWidget {
 final SharedPreferences prefs; final String uid; final Map<String,Widget> panels;
 const DashboardLayout({super.key,required this.prefs,required this.uid,required this.panels});
 @override State<DashboardLayout> createState()=>_DashboardLayoutState();
}
class _DashboardLayoutState extends State<DashboardLayout>{
 late List<String> order; late Set<String> hidden;
 String get keyName=>'dashboard-${widget.uid}';
 @override void initState(){super.initState();order=[...?widget.prefs.getStringList('$keyName-order')];order.removeWhere((x)=>!widget.panels.containsKey(x));order.addAll(widget.panels.keys.where((x)=>!order.contains(x)));hidden={...?widget.prefs.getStringList('$keyName-hidden')};}
 void save(){widget.prefs.setStringList('$keyName-order',order);widget.prefs.setStringList('$keyName-hidden',hidden.toList());}
 void edit() async {await showDialog<void>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:const Text('Personalizar inicio'),content:SizedBox(width:420,height:360,child:ReorderableListView(onReorder:(a,b){update((){if(b>a)b--;order.insert(b,order.removeAt(a));});setState((){});save();},children:[for(final k in order)ListTile(key:ValueKey(k),title:Text(k),leading:Checkbox(value:!hidden.contains(k),onChanged:(v){update((){if(v==true){hidden.remove(k);}else{hidden.add(k);}});setState((){});save();}) )])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Listo'))])));}
 @override Widget build(BuildContext context){final visible=order.where((k)=>!hidden.contains(k)).toList();return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:edit,icon:const Icon(Icons.tune),label:const Text('Personalizar inicio'))),LayoutBuilder(builder:(context,c){if(c.maxWidth<840)return Column(children:[for(final k in visible)widget.panels[k]!]);return Row(crossAxisAlignment:CrossAxisAlignment.start,children:[for(var i=0;i<2;i++)Expanded(child:Padding(padding:EdgeInsets.only(left:i==1?12:0),child:Column(children:[for(var j=i;j<visible.length;j+=2)widget.panels[visible[j]]!]))) ]);})]);}
}
