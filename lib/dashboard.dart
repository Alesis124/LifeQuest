import 'motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'i18n.dart';

class DashboardLayout extends StatefulWidget {
  final SharedPreferences prefs;
  final String uid;
  final Map<String, Widget> panels;
  const DashboardLayout({
    super.key,
    required this.prefs,
    required this.uid,
    required this.panels,
  });
  @override
  State<DashboardLayout> createState() => _DashboardLayoutState();
}

class _DashboardLayoutState extends State<DashboardLayout> {
  late List<String> order;
  late Set<String> hidden;
  String get keyName => 'dashboard-${widget.uid}';
  @override
  void initState() {
    super.initState();
    order = [...?widget.prefs.getStringList('$keyName-order')];
    order = order.toSet().toList();
    order.removeWhere((x) => !widget.panels.containsKey(x));
    // Un panel nuevo aparece en su sitio, no al final de un orden guardado.
    final keys = widget.panels.keys.toList();
    for (var i = 0; i < keys.length; i++) {
      if (!order.contains(keys[i])) {
        order.insert(i.clamp(0, order.length), keys[i]);
      }
    }
    hidden = {...?widget.prefs.getStringList('$keyName-hidden')};
  }

  void save() {
    widget.prefs.setStringList('$keyName-order', order);
    widget.prefs.setStringList('$keyName-hidden', hidden.toList());
  }

  void edit() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(tr('Personalizar inicio', 'Customize home')),
          content: SizedBox(
            width: 420,
            height: 360,
            child: ReorderableListView(
              onReorderItem: (a, b) {
                update(() {
                  order.insert(b, order.removeAt(a));
                });
                setState(() {});
                save();
              },
              children: [
                for (final k in order)
                  ListTile(
                    key: ValueKey(k),
                    title: Text(trData(k)),
                    leading: Checkbox(
                      semanticLabel: tr(
                        'Mostrar ${trData(k)}',
                        'Show ${trData(k)}',
                      ),
                      value: !hidden.contains(k),
                      onChanged: (v) {
                        update(() {
                          if (v == true) {
                            hidden.remove(k);
                          } else {
                            hidden.add(k);
                          }
                        });
                        setState(() {});
                        save();
                      },
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Listo', 'Done')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = order.where((k) => !hidden.contains(k)).toList();
    Widget stack(Iterable<String> keys) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final k in keys)
          Padding(
            key: ValueKey(k),
            padding: const EdgeInsets.only(bottom: 16),
            child: PanelArrival(
              index: visible.indexOf(k),
              child: widget.panels[k]!,
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth < 840 || visible.length < 2) return stack(visible);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 19, child: stack(visible.take(2))),
                const SizedBox(width: 20),
                Expanded(flex: 10, child: stack(visible.skip(2))),
              ],
            );
          },
        ),
        Center(
          child: TextButton.icon(
            onPressed: edit,
            icon: const Icon(Icons.tune),
            label: Text(tr('Personalizar inicio', 'Customize home')),
          ),
        ),
      ],
    );
  }
}
