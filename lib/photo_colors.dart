import 'package:material_ui/material_ui.dart';
import 'i18n.dart';

// Stable identifiers. The colour stays the same on light and dark surfaces.
Map<String, (String, Color)> get photoColors => <String, (String, Color)>{
  'none': (tr('Sin marco', 'No frame'), Colors.transparent),
  'iris': ('Iris', Color(0xffad8bff)),
  'blue': (tr('Océano', 'Ocean'), Color(0xff5096f5)),
  'mint': (tr('Menta', 'Mint'), Color(0xff2fcbb0)),
  'green': (tr('Bosque', 'Forest'), Color(0xff57b779)),
  'amber': (tr('Ámbar', 'Amber'), Color(0xfff4ad38)),
  'coral': ('Coral', Color(0xfff17665)),
  'rose': (tr('Rosa', 'Pink'), Color(0xffef79b0)),
  'silver': (tr('Plata', 'Silver'), Color(0xffa7b3c8)),
  'white': (tr('Blanco', 'White'), Color(0xffffffff)),
  'black': (tr('Negro', 'Black'), Color(0xff171822)),
};

Color? ringColor(Object? id) => id is String ? photoColors[id]?.$2 : null;
