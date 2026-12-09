import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'api.dart';

class ProfilePhoto extends StatefulWidget {
 final double radius; final String? name; final bool editable; final Color? frameColor;
 const ProfilePhoto({super.key,this.radius=44,this.name,this.editable=false,this.frameColor});
 @override State<ProfilePhoto> createState()=>_ProfilePhotoState();
}
class _ProfilePhotoState extends State<ProfilePhoto> {
 late Future<dynamic> photo; bool busy=false;
 Future<dynamic> fetch()=>api(widget.name==null?'/avatar':'/avatar/${Uri.encodeComponent(widget.name!)}');
 @override void initState(){super.initState();photo=fetch();}
 @override void didUpdateWidget(ProfilePhoto old){super.didUpdateWidget(old);if(old.name!=widget.name)photo=fetch();}
 Future<void> change(bool remove)async {
  setState(()=>busy=true);
  try {
   String? value;
   if(!remove){
    final file=await ImagePicker().pickImage(source:ImageSource.gallery,maxWidth:1024,maxHeight:1024,imageQuality:85);
    if(file==null)return;
    if(await file.length()>12000000)throw Exception('Imagen demasiado grande');
    final decoded=img.decodeImage(await file.readAsBytes());
    if(decoded==null)throw Exception('Imagen no admitida');
    final square=img.copyResizeCropSquare(img.bakeOrientation(decoded),size:512);
    value=base64Encode(img.encodeJpg(square,quality:82));
   }
   await api('/avatar',method:'PUT',body:{'avatar_base64':value});
   if(mounted)setState(()=>photo=fetch());
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(apiErrorMessage(e))));}
  finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context)=>FutureBuilder<dynamic>(future:photo,builder:(context,s){
  final value=s.data is Map?s.data['avatar_base64']:null;
  ImageProvider? image;
  if(value is String){try{image=MemoryImage(base64Decode(value));}catch(_){}}
  final avatar=CircleAvatar(radius:widget.radius,backgroundImage:image,child:image==null?Icon(Icons.person_outline,size:widget.radius):null);
  if(!widget.editable)return avatar;
  return Column(children:[Container(padding:const EdgeInsets.all(4),decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(width:3,color:widget.frameColor??Colors.transparent)),child:avatar),const SizedBox(height:8),if(busy)const LinearProgressIndicator(),Wrap(children:[TextButton(onPressed:busy?null:()=>change(false),child:const Text('Cambiar foto')),if(value!=null)TextButton(onPressed:busy?null:()=>change(true),child:const Text('Eliminar foto'))])]);
 });
}
