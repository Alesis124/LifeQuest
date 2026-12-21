import 'reward.dart';
// Separate Android demo entry point. The full app starts in lib/main.dart.
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'friends.dart';
import 'integrations.dart';
import 'model.dart';
import 'motion.dart';
import 'profile_summary.dart';
import 'progress.dart';
import 'ranking.dart';
import 'spark.dart';
import 'style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(Preview(await SharedPreferences.getInstance()));
}

class Preview extends StatefulWidget {
  final SharedPreferences prefs;
  const Preview(this.prefs, {super.key});
  @override
  State<Preview> createState() => _PreviewState();
}

class _PreviewState extends State<Preview> {
  int tab = 0, travel = 0, event = 0;
  final rewards = GlobalKey<RewardLayerState>();
  void toggle(int i) {
    rewards.currentState?.clear();
    setState(() {
      done[i] = !done[i];
      if (done[i]) event++;
    });
    if (done[i])
      rewards.currentState?.show(
        earned: 50,
        days: count == 3 ? 8 : null,
        left: count < 3 ? 3 - count : null,
      );
  }

  bool visible = false;
  bool solo = false;
  final done = [true, false, false];
  final scroll = ScrollController();
  static const labels = ['Hoy', 'Clasificación', 'Perfil'];
  static const demoCode = 'LQDEMO82V7RA';
  int get count => done.where((v) => v).length;
  int get points => count * 50;
  int get total => 2470 + points;
  int get season => 1110 + points;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void go(int i) {
    if (scroll.hasClients) scroll.jumpTo(0);
    rewards.currentState?.clear();
    setState(() {
      travel = (i - tab).sign;
      tab = i;
    });
  }

  Future<dynamic> read(String path) async {
    if (path == '/profile')
      return {'name': 'vera_norte', 'code': demoCode, 'visible': visible};
    if (path.startsWith('/seasons/')) return [];
    final index = rankPeriods.keys.toList().indexOf(path.split('=').last);
    return [
      {
        'name': 'vera_norte',
        'level': Progress(total).level,
        'season_level': Progress(season, pass: true).level,
        'xp': [points, points + 150, points + 770, season][index],
      },
      if (!solo) ...[
        {
          'name': 'sol_27',
          'level': 14,
          'season_level': 7,
          'xp': [125, 225, 805, 1400][index],
        },
        {
          'name': 'leo',
          'level': 11,
          'season_level': 5,
          'xp': [25, 125, 920, 970][index],
        },
        {
          'name': 'dani_93',
          'level': 7,
          'season_level': 4,
          'xp': [25, 125, 565, 760][index],
        },
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'LifeQuest Demo',
    locale: const Locale('es', 'ES'),
    supportedLocales: const [Locale('es', 'ES')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: lifeTheme(),
    home: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: const Text(
            'LifeQuest Demo',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Reiniciar demo',
              icon: const Icon(Icons.replay_rounded),
              onPressed: () {
                done.setAll(0, [true, false, false]);
                visible = false;
                solo = false;
                go(0);
              },
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: go,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Hoy',
            ),
            NavigationDestination(
              icon: Icon(Icons.leaderboard_outlined),
              label: 'Ranking',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              label: 'Perfil',
            ),
          ],
        ),
        body: RewardLayer(
          key: rewards,
          child: SafeArea(
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Datos de ejemplo · Sin conexión a tu cuenta',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.lq.mint,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        labels[tab],
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 28,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TabArrival(
                        direction: travel,
                        key: ValueKey(tab),
                        child: switch (tab) {
                          0 => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Adventure(total, points),
                              const SizedBox(height: 14),
                              Panel(
                                Column(
                                  children: [
                                    Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'Misiones de hoy',
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        Pulse(
                                          value: count,
                                          child: Text(
                                            '$count/3',
                                            style: TextStyle(
                                              color: context.lq.lilac,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    TweenAnimationBuilder<double>(
                                      tween: Tween(begin: 0, end: count / 3),
                                      duration:
                                          MediaQuery.disableAnimationsOf(
                                            context,
                                          )
                                          ? Duration.zero
                                          : const Duration(milliseconds: 330),
                                      builder: (c, v, _) =>
                                          LinearProgressIndicator(
                                            value: v,
                                            color: context.lq.mint,
                                          ),
                                    ),
                                    for (var i = 0; i < done.length; i++)
                                      ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        onTap: () => toggle(i),
                                        leading: Pulse(
                                          value: done[i],
                                          burst: done[i],
                                          child: Icon(
                                            done[i]
                                                ? Icons.check_circle_rounded
                                                : Icons.circle_outlined,
                                            color: done[i]
                                                ? context.lq.mint
                                                : context.lq.subtle,
                                          ),
                                        ),
                                        title: Text(
                                          ['Estudiar', 'Caminar', 'Leer'][i],
                                          style: TextStyle(
                                            decoration: done[i]
                                                ? TextDecoration.lineThrough
                                                : null,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        trailing: const Text('+50 XP'),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              Panel(
                                Row(
                                  children: [
                                    LiveFlame(
                                      days: count == 3 ? 8 : 7,
                                      event: event,
                                      lit: count == 3,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${count == 3 ? 8 : 7} días de racha',
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            count == 3
                                                ? '¡Objetivos cumplidos!'
                                                : 'Completa las tres tareas para encender la llama de hoy.',
                                            style: TextStyle(
                                              color: context.lq.subtle,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          1 => Column(
                            children: [
                              SocialPage(
                                key: ValueKey(solo),
                                sync: () async {},
                                read: read,
                                changeVisibility: (v) async {
                                  visible = v;
                                },
                                sendInvite: (v) async =>
                                    'Demo. No se envían solicitudes reales.',
                                openFriends: () => go(2),
                              ),
                              SwitchListTile(
                                value: solo,
                                onChanged: (v) => setState(() => solo = v),
                                title: const Text('Probar sin amigos visibles'),
                              ),
                            ],
                          ),
                          _ => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ProfileSummary(
                                name: 'Vera',
                                handle: 'vera_norte',
                                localStore: widget.prefs,
                                career: Progress(total),
                                pass: Progress(season, pass: true),
                                season: Season.at(DateTime.now()),
                                frame: context.lq.lilac,
                                streak: count == 3 ? 8 : 7,
                                lit: count == 3,
                                completed: 48 + count,
                                onPass: () => showDialog<void>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Pase de ejemplo'),
                                    content: Text(
                                      'Llevas $season XP esta temporada.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(c),
                                        child: const Text('Cerrar'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Panel(
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Text(
                                      'Amigos',
                                      style: TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (!solo)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        child: Text(
                                          '@sol_27  ·  @leo  ·  @dani_93',
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        FilledButton(
                                          onPressed: () async {
                                            final to = await askFriend(
                                              context,
                                              ownCode: demoCode,
                                              handle: 'vera_norte',
                                            );
                                            if (to != null && context.mounted)
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Demo. No se envían solicitudes reales.',
                                                  ),
                                                ),
                                              );
                                          },
                                          child: const Text('Añadir amigo'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => showFriendCard(
                                            context,
                                            demoCode,
                                            '@vera_norte · Demo',
                                          ),
                                          icon: const Icon(
                                            Icons.qr_code_rounded,
                                          ),
                                          label: const Text('Mi código'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                inset: 16,
                              ),
                              ProfileArchives(read: read),
                            ],
                          ),
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
