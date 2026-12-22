import 'widget_preview.dart';
import 'model.dart';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'look.dart';
import 'integrations.dart';
import 'reminders.dart';
import 'phone.dart';
import 'style.dart';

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
      info = 'No se pudo completar la operación. Revisa los permisos.';
    } finally {
      if (mounted) await load();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> allow() async {
    if (!await Reminders.permission() || await Reminders.silentChannel()) {
      info = androidPhone
          ? 'Activa las notificaciones y el canal Recordatorios en el sistema.'
          : 'Permite las notificaciones de LifeQuest en los ajustes del sistema.';
      return false;
    }
    return true;
  }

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
    final clock = MaterialLocalizations.of(context)
        .formatTimeOfDay(time, alwaysUse24HourFormat: true);
    return SettingsBody('Notificaciones', [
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
                  ? 'Avisos bloqueados'
                  : enabled
                  ? (count != null
                        ? '$count avisos programados'
                        : 'Comprueba tus avisos')
                  : 'Recordatorios desactivados',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
            ),
            const SizedBox(height: 8),
            Text(
              blocked
                  ? 'Revisa el permiso del sistema y el canal Recordatorios.'
                  : enabled
                  ? 'Los avisos se actualizan cuando cambias tus tareas.'
                  : 'Activa los recordatorios para recibir avisos de tus tareas con hora.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.lq.subtle),
            ),
            if (busy || info != null) const SizedBox(height: 12),
            if (busy) const LinearProgressIndicator(),
            if (info != null) Text(info!, textAlign: TextAlign.center),
          ],
        ),
      ),
      const SizedBox(height: 14),
      OptionGroup([
        SwitchListTile.adaptive(
          title: const Text('Recordatorios locales'),
          subtitle: const Text(
            'Para tareas pendientes con hora. Los registros de medicación usan un texto discreto.',
          ),
          value: enabled,
          onChanged: busy ? null : (v) => toggle(key, v),
        ),
        SwitchListTile.adaptive(
          title: Text('Revisión de las $clock'),
          subtitle: const Text(
            'Solo si te faltan tareas para la racha de hoy.',
          ),
          value: review,
          onChanged: !enabled || busy ? null : (v) => toggle(daily, v),
        ),
        if (enabled && review) ...[
          ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('Hora de revisión'),
            trailing: Text(clock),
            onTap: busy
                ? null
                : () async {
                    final chosen = await showTimePicker(
                      context: context,
                      initialTime: time,
                      helpText: 'Revisión de la racha',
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
            title: const Text('Nombrar la última tarea'),
            subtitle: const Text(
              'En el aviso de racha, si solo falta una. La medicación siempre se oculta.',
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
            title: const Text('Alarmas exactas'),
            subtitle: Text(
              exact ? 'Permitidas por Android' : 'Opcional. Sin este permiso Android puede retrasar los avisos.',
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
            title: const Text('Ajustes de Android'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => run(() async {
              await phone.invokeMethod('settings');
            }),
          ),
      ]),
      const SizedBox(height: 14),
      Text(
        'Se programan hasta 60 avisos del próximo año. Abre LifeQuest periódicamente para renovar la lista.',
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
              ? 'Confirma en la pantalla de inicio si Android te lo pide.'
              : 'Mantén pulsado el escritorio y abre Widgets › LifeQuest.',
        );
    } catch (_) {
      if (mounted)
        setState(
          () => notice =
              'Añádelo desde el menú Widgets de la pantalla de inicio.',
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
    const choices = [
      (
        Icons.local_fire_department_outlined,
        'Racha',
        '2 × 1 · La llama se enciende al cumplir hoy',
      ),
      (
        Icons.task_alt,
        'Tareas pendientes',
        '3 × 2 · Rayo con progreso o un visto bueno',
      ),
      (
        Icons.sticky_note_2_outlined,
        'Notas',
        '3 × 2 · Recuento y notas fijadas primero',
      ),
      (
        Icons.shield_outlined,
        'Racha y pase',
        '4 × 1 · Llama, nivel y escudo de temporada',
      ),
      (
        Icons.dashboard_outlined,
        'Resumen del día',
        '4 × 3 · Racha, pase, tareas y notas',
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
        'Añade un widget a la pantalla de inicio',
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w800),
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
                  tooltip: 'Añadir ${item.$2}',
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
        notice ?? 'Toca un nombre para ver la vista previa y + para añadirlo. El tamaño final depende del escritorio.',
        style: TextStyle(color: context.lq.subtle),
      ),
      const SizedBox(height: 20),
      Text(
        'Privacidad',
        style: TextStyle(
          color: context.lq.lilac,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 10),
      OptionGroup([
        privacy(
          'titles',
          'Mostrar títulos de tareas',
          'Hasta tres pendientes. Se ocultan los nombres de medicación.',
        ),
        privacy(
          'notes',
          'Mostrar títulos de notas',
          'Hasta tres títulos. El texto y los adjuntos quedan dentro de la app.',
        ),
      ]),
    ]);
  }
}
