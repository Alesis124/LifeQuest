import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'avatar.dart';
import 'friends.dart';
import 'privacy.dart';
import 'progress.dart';
import 'style.dart';
import 'i18n.dart';

/// El apartado de amigos: la lista, las solicitudes y cómo añadir a alguien.
class FriendsPage extends StatelessWidget {
  final GlobalKey<FriendsPanelState>? panelKey;
  final SharedPreferences prefs;
  final bool local;
  final String name;
  final Progress career, pass;
  final VoidCallback? openRanking;
  final ValueChanged<String>? onBio;
  const FriendsPage({
    super.key,
    this.panelKey,
    required this.prefs,
    required this.local,
    required this.name,
    required this.career,
    required this.pass,
    this.openRanking,
    this.onBio,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Amigos', 'Friends'))),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FriendsPanel(
                  key: panelKey,
                  prefs: prefs,
                  local: local,
                  name: name,
                  career: career,
                  pass: pass,
                  openRanking: openRanking,
                  onBio: onBio,
                ),
                if (!local)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: (_) => const PrivacyPage()),
                      ),
                      icon: const Icon(Icons.lock_person_outlined),
                      label: Text(
                        tr('Privacidad de la cuenta', 'Account privacy'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// La puerta al apartado de amigos desde el perfil. Avisa de las solicitudes
/// que están esperando respuesta.
class FriendsEntry extends StatefulWidget {
  final SharedPreferences prefs;
  final bool local;
  final VoidCallback onOpen;
  final Future<dynamic> Function(String) read;
  const FriendsEntry({
    super.key,
    required this.prefs,
    required this.local,
    required this.onOpen,
    this.read = api,
  });
  @override
  State<FriendsEntry> createState() => _FriendsEntryState();
}

class _FriendsEntryState extends State<FriendsEntry> {
  int? count;
  int waiting = 0;
  List<String> faces = const [];

  @override
  void initState() {
    super.initState();
    if (widget.local) {
      count = widget.prefs.getStringList(friendsKey)?.length ?? 0;
    } else {
      load();
    }
  }

  Future<void> load() async {
    try {
      final rows = (await widget.read('/friends') as List).whereType<Map>();
      final accepted = [
        for (final f in rows)
          if (f['accepted'] == 1 && f['name'] is String) f['name'] as String,
      ];
      if (!mounted) return;
      setState(() {
        count = accepted.length;
        faces = accepted.take(5).toList();
        waiting = rows
            .where((f) => f['accepted'] != 1 && f['outgoing'] != 1)
            .length;
      });
    } catch (_) {
      // Sin conexión se puede entrar igual; dentro se explica qué falla.
    }
  }

  String get summary {
    final n = count;
    final friends = n == null
        ? tr('Sus perfiles y solicitudes', 'Profiles and requests')
        : n == 0
        ? tr('Añade a tu primer amigo', 'Add your first friend')
        : n == 1
        ? tr('1 amigo', '1 friend')
        : tr('$n amigos', '$n friends');
    if (waiting == 0) return friends;
    return waiting == 1
        ? tr('$friends · 1 solicitud nueva', '$friends · 1 new request')
        : tr(
            '$friends · $waiting solicitudes nuevas',
            '$friends · $waiting new requests',
          );
  }

  @override
  Widget build(BuildContext context) => Panel(
    MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          key: const ValueKey('friends-entry'),
          borderRadius: BorderRadius.circular(14),
          onTap: widget.onOpen,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              children: [
                Badge(
                  isLabelVisible: waiting > 0,
                  label: ExcludeSemantics(child: Text('$waiting')),
                  child: Icon(
                    Icons.people_alt_rounded,
                    color: context.lq.lilac,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Amigos', 'Friends'),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        summary,
                        style: TextStyle(
                          color: context.lq.subtle,
                          fontSize: 13,
                        ),
                      ),
                      if (faces.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: ExcludeSemantics(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final face in faces)
                                  ProfilePhoto(
                                    key: ValueKey(face),
                                    name: face,
                                    radius: 14,
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    ),
    inset: 12,
  );
}
