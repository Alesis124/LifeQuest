import 'package:material_ui/material_ui.dart';

// Stable identifiers. The colour stays the same on light and dark surfaces.
const photoColors = <String, (String, Color)>{
  'none': ('Sin marco', Colors.transparent),
  'iris': ('Iris', Color(0xffad8bff)),
  'blue': ('Océano', Color(0xff5096f5)),
  'mint': ('Menta', Color(0xff2fcbb0)),
  'green': ('Bosque', Color(0xff57b779)),
  'amber': ('Ámbar', Color(0xfff4ad38)),
  'coral': ('Coral', Color(0xfff17665)),
  'rose': ('Rosa', Color(0xffef79b0)),
  'silver': ('Plata', Color(0xffa7b3c8)),
  'white': ('Blanco', Color(0xffffffff)),
  'black': ('Negro', Color(0xff171822)),
};

Color? ringColor(Object? id) => id is String ? photoColors[id]?.$2 : null;
