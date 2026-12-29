import 'a11y.dart';
import 'widget_preview.dart';
import 'model.dart';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'look.dart';
import 'friend_notices.dart';
import 'integrations.dart';
import 'reminders.dart';
import 'phone.dart';
import 'style.dart';
import 'i18n.dart';

class AlertsPage extends StatefulWidget {
  final SharedPreferences prefs;
  final String space;
  final bool local;
  final Future<void> Function() refresh;
  const AlertsPage(
    this.prefs,
    this.space,
    this.local,
    this.refresh, {
    super.key,
  });
  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> with WidgetsBindingObserver {
  bool busy = false, exact = false, blocked = false;
  String? info;
  int? count;
  String get key => 'reminders-${widget.space}';
  String get daily => 'review-${widget.space}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) load(renew: true);
  }

  Future<void> load({bool renew = false}) async {
    try {
      await Reminders.init();
      if (renew) await widget.refresh();
      final pending = await Reminders.plugin.pendingNotificationRequests();
      final allowed = await Reminders.allowed();
      final muted = await Reminders.silentChannel();
      final precise = await Reminders.precise();
      if (mounted)
        setState(() {
          count = pending.where((p) => p.id >= 1 && p.id <= 60).length;
          blocked = !allowed || muted;
          exact = precise;
        });
    } catch (_) {
      if (mounted) setState(() => count = null);
    }
  }

  Future<void> run(Future<void> Function() job) async {
    if (busy) return;
    setState(() {
      busy = true;
      info = null;
    });
    try {
      await job();
    } catch (_) {
      info = tr(
        'No se pudo completar la operación. Revisa los permisos.',
        'Could not complete the operation. Check the permissions.',
      );
    } finally {
      if (mounted) await load();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> allow() async {
    if (!await Reminders.permission() || await Reminders.silentChannel()) {
      info = androidPhone
          ? tr(
              'Activa las notificaciones y el canal Recordatorios en el sistema.',
              'Turn on the notifications and the Reminders channel in the system.',
            )
          : tr(
              'Permite las notificaciones de LifeQuest en los ajustes del sistema.',
              'Allow LifeQuest notifications in the system settings.',
            );
      return false;
    }
    return true;
  }

  Future<void> toggleFriends(bool value) => run(() async {
    if (value && !await Reminders.permission()) {
      info = tr(
        'Activa las notificaciones de LifeQuest en el sistema.',
        'Turn on LifeQuest notifications in the system.',
      );
      return;
    }
    if (!await widget.prefs.setBool(friendNoticesPref, value)) {
      throw StateError('storage');
    }
    await syncFriendNotices(widget.prefs, widget.space);
  });

  Future<void> toggle(String id, bool value) => run(() async {
    if (id == key && value && !await allow()) return;
    if (!await widget.prefs.setBool(id, value)) throw StateError('storage');
    await widget.refresh();
  });
  @override
  Widget build(BuildContext context) {
    final enabled = widget.prefs.getBool(key) ?? false;
    final review = widget.prefs.getBool(daily) ?? true;
    final minute = (widget.prefs.getInt('evening-${widget.space}') ?? 1350)
        .clamp(0, 1439);
    final time = TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
    final clock = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(time, alwaysUse24HourFormat: true);
    return SettingsBody(tr('Notificaciones', 'Notifications'), [
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              blocked
                  ? Icons.notifications_off_outlined
                  : Icons.notifications_active_outlined,
              size: 38,
              color: context.lq.lilac,
            ),
            const SizedBox(height: 10),
            Text(
              blocked
                  ? tr('Avisos bloqueados', 'Reminders blocked')
                  : enabled
                  ? (count != null
                        ? tr(
                            '$count avisos programados',
                            '$count reminders scheduled',
                          )
                        : tr('Comprueba tus avisos', 'Check your reminders'))
                  : tr('Recordatorios desactivados', 'Reminders turned off'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
            ),
            const SizedBox(height: 8),
            Text(
              blocked
                  ? tr(
                      'Revisa el permiso del sistema y el canal Recordatorios.',
                      'Check the system permission and the Reminders channel.',
                    )
                  : enabled
                  ? tr(
                      'Los avisos se actualizan cuando cambias tus tareas.',
                      'Reminders update when you change your tasks.',
                    )
                  : tr(
                      'Activa los recordatorios para recibir avisos de tus tareas con hora.',
                      'Turn on reminders to be notified about your timed tasks.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.lq.subtle),
            ),
            if (busy || info != null) const SizedBox(height: 12),
            if (busy) const LoadingBar(),
            if (info != null)
              Announce(Text(info!, textAlign: TextAlign.center)),
          ],
        ),
      ),
      const SizedBox(height: 14),
      OptionGroup([
        SwitchListTile.adaptive(
          title: Text(tr('Recordatorios locales', 'Local reminders')),
          subtitle: Text(
            tr(
              'Para tareas pendientes con hora. Los registros de medicación usan un texto discreto.',
              'For pending tasks with a time. Medication logs use a discreet text.',
            ),
          ),
          value: enabled,
          onChanged: busy ? null : (v) => toggle(key, v),
        ),
        SwitchListTile.adaptive(
          title: Text(tr('Revisión de las $clock', '$clock review')),
          subtitle: Text(
            tr(
              'Solo si te faltan tareas para la racha de hoy.',
              'Only if you still have tasks left for today\'s streak.',
            ),
          ),
          value: review,
          onChanged: !enabled || busy ? null : (v) => toggle(daily, v),
        ),
        if (enabled && review) ...[
          ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: Text(tr('Hora de revisión', 'Review time')),
            trailing: Text(clock),
            onTap: busy
                ? null
                : () async {
                    final chosen = await showTimePicker(
                      context: context,
                      initialTime: time,
                      helpText: tr('Revisión de la racha', 'Streak review'),
                    );
                    if (!mounted || chosen == null || chosen == time) return;
                    await run(() async {
                      if (!await widget.prefs.setInt(
                        'evening-${widget.space}',
                        chosen.hour * 60 + chosen.minute,
                      )) {
                        throw StateError('storage');
                      }
                      await widget.refresh();
                    });
                  },
          ),
          SwitchListTile.adaptive(
            title: Text(tr('Nombrar la última tarea', 'Name the last task')),
            subtitle: Text(
              tr(
                'En el aviso de racha, si solo falta una. La medicación siempre se oculta.',
                'In the streak reminder, if only one is left. Medication is always hidden.',
              ),
            ),
            value: widget.prefs.getBool('review-names-${widget.space}') ?? true,
            onChanged: busy
                ? null
                : (v) => toggle('review-names-${widget.space}', v),
          ),
        ],
        if (androidPhone)
          ListTile(
            leading: const Icon(Icons.alarm),
            title: Text(tr('Alarmas exactas', 'Exact alarms')),
            subtitle: Text(
              exact
                  ? tr('Permitidas por Android', 'Allowed by Android')
                  : tr(
                      'Opcional. Sin este permiso Android puede retrasar los avisos.',
                      'Optional. Without this permission Android may delay reminders.',
                    ),
            ),
            trailing: Icon(
              exact ? Icons.check_circle_outline : Icons.chevron_right,
            ),
            onTap: busy || exact
                ? null
                : () => run(() async {
                    await Reminders.android?.requestExactAlarmsPermission();
                    await widget.refresh();
                  }),
          ),
        if (androidPhone)
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(tr('Ajustes de Android', 'Android settings')),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => run(() async {
              await phone.invokeMethod('settings');
            }),
          ),
      ]),
      // Sin cuenta en línea no hay solicitudes ni retos de los que avisar.
      if (androidPhone && !widget.local) ...[
        const SizedBox(height: 14),
        OptionGroup([
          SwitchListTile.adaptive(
            title: Text(tr('Avisos de amigos', 'Friend alerts')),
            subtitle: Text(
              tr(
                'Solicitudes de amistad y retos. Se miran cada media hora más o menos y necesitan conexión.',
                'Friend requests and challenges. Checked about every half hour, with an internet connection.',
              ),
            ),
            value: friendNoticesOn(widget.prefs),
            onChanged: busy ? null : toggleFriends,
          ),
        ]),
      ],
      const SizedBox(height: 14),
      Text(
        tr(
          'Se programan hasta 60 avisos del próximo año. Abre LifeQuest periódicamente para renovar la lista.',
          'Up to 60 reminders for the next year are scheduled. Open LifeQuest from time to time to renew the list.',
        ),
        style: TextStyle(color: context.lq.subtle),
      ),
    ]);
  }
}

class WidgetsPage extends StatefulWidget {
  final SharedPreferences prefs;
  final String space;
  final Future<void> Function() refresh;
  final Game? game;
  const WidgetsPage(
    this.prefs,
    this.space,
    this.refresh, {
    super.key,
    this.game,
  });
  @override
  State<WidgetsPage> createState() => _WidgetsPageState();
}

class _WidgetsPageState extends State<WidgetsPage> {
  String? notice;
  int expanded = 0;
  Future<void> add(int i) async {
    try {
      await widget.refresh();
      if (!mounted) return;
      final ok = await QuestWidget.pin(i);
      if (mounted)
        setState(
          () => notice = ok
              ? tr(
                  'Confirma en la pantalla de inicio si Android te lo pide.',
                  'Confirm on the home screen if Android asks you.',
                )
              : tr(
                  'Mantén pulsado el escritorio y abre Widgets › LifeQuest.',
                  'Press and hold the home screen and open Widgets › LifeQuest.',
                ),
        );
    } catch (_) {
      if (mounted)
        setState(
          () => notice = tr(
            'Añádelo desde el menú Widgets de la pantalla de inicio.',
            'Add it from the Widgets menu of the home screen.',
          ),
        );
    }
  }

  Widget privacy(String scope, String label, String hint) {
    final key = 'widget-$scope-${widget.space}';
    return SwitchListTile.adaptive(
      title: Text(label),
      subtitle: Text(hint),
      value: widget.prefs.getBool(key) ?? false,
      onChanged: (v) async {
        if (await widget.prefs.setBool(key, v)) {
          await widget.refresh();
          if (mounted) setState(() {});
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final choices = [
      (
        Icons.local_fire_department_outlined,
        tr('Racha', 'Streak'),
        tr(
          '2 × 1 · La llama se enciende al cumplir hoy',
          '2 × 1 · The flame lights up when you complete today',
        ),
      ),
      (
        Icons.task_alt,
        tr('Tareas pendientes', 'Pending tasks'),
        tr(
          '3 × 2 · Rayo con progreso o un visto bueno',
          '3 × 2 · Lightning with progress or a check mark',
        ),
      ),
      (
        Icons.sticky_note_2_outlined,
        tr('Notas', 'Notes'),
        tr(
          '3 × 2 · Recuento y notas fijadas primero',
          '3 × 2 · Count and pinned notes first',
        ),
      ),
      (
        Icons.shield_outlined,
        tr('Racha y pase', 'Streak and pass'),
        tr(
          '4 × 1 · Llama, nivel y escudo de temporada',
          '4 × 1 · Flame, level and season shield',
        ),
      ),
      (
        Icons.dashboard_outlined,
        tr('Resumen del día', 'Summary of the day'),
        tr(
          '4 × 3 · Racha, pase, tareas y notas',
          '4 × 3 · Streak, pass, tasks and notes',
        ),
      ),
    ];
    final today = DateTime.now();
    final data = QuestWidget.snapshot(
      widget.game ?? Game(),
      today,
      titles: widget.prefs.getBool('widget-titles-${widget.space}') ?? false,
      notes: widget.prefs.getBool('widget-notes-${widget.space}') ?? false,
      tone: widget.prefs.getInt('look-tone') ?? 0,
    );
    return SettingsBody('Widgets', [
      Text(
        tr(
          'Añade un widget a la pantalla de inicio',
          'Add a widget to the home screen',
        ),
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 14),
      OptionGroup([
        for (final (i, item) in choices.indexed)
          Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(13, 6, 9, 6),
                leading: Icon(item.$1, color: context.lq.lilac),
                title: Text(item.$2),
                subtitle: Text(item.$3),
                trailing: IconButton.filledTonal(
                  tooltip: tr('Añadir ${item.$2}', 'Add ${item.$2}'),
                  onPressed: () => add(i),
                  icon: const Icon(Icons.add),
                ),
                onTap: () => setState(() => expanded = expanded == i ? -1 : i),
              ),
              AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: expanded == i
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                        child: WidgetPreview(i, data, dayKey(today)),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
      ]),
      const SizedBox(height: 12),
      Text(
        notice ??
            tr(
              'Toca un nombre para ver la vista previa y + para añadirlo. El tamaño final depende del escritorio.',
              'Tap a name to see the preview and + to add it. The final size depends on the home screen.',
            ),
        style: TextStyle(color: context.lq.subtle),
      ),
      const SizedBox(height: 20),
      Heading(
        Text(
          tr('Privacidad', 'Privacy'),
          style: TextStyle(
            color: context.lq.lilac,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(height: 10),
      OptionGroup([
        privacy(
          'titles',
          tr('Mostrar títulos de tareas', 'Show task titles'),
          tr(
            'Hasta tres pendientes. Se ocultan los nombres de medicación.',
            'Up to three pending ones. Medication names are hidden.',
          ),
        ),
        privacy(
          'notes',
          tr('Mostrar títulos de notas', 'Show note titles'),
          tr(
            'Hasta tres títulos. El texto y los adjuntos quedan dentro de la app.',
            'Up to three titles. Text and attachments stay inside the app.',
          ),
        ),
      ]),
    ]);
  }
}
