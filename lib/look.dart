import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'manual.dart';
import 'note_data.dart';
import 'style.dart';
import 'i18n.dart';

QuestPalette readLook(
  SharedPreferences prefs,
  Brightness brightness, {
  bool highContrast = false,
}) {
  final contrast = highContrast || (prefs.getBool('access-contrast') ?? false);
  return QuestPalette(
    brightness == Brightness.light,
    tone: (prefs.getInt('look-tone') ?? 0).clamp(0, accentChoices.length - 1),
    contrast: contrast,
    glass: !contrast && (prefs.getBool('look-glass') ?? false),
    compact: !contrast && (prefs.getBool('look-compact') ?? false),
    shortNav: prefs.getBool('look-nav') ?? false,
  );
}

class OptionRow {
  final String group, title, hint, tags;
  final IconData icon;
  final VoidCallback launch;
  final bool alert;
  const OptionRow(
    this.group,
    this.icon,
    this.title,
    this.hint,
    this.tags,
    this.launch, {
    this.alert = false,
  });
}

class OptionsPage extends StatefulWidget {
  final List<OptionRow> Function(BuildContext, VoidCallback) options;
  final void Function(BuildContext, VoidCallback)? help;
  const OptionsPage({required this.options, this.help, super.key});
  @override
  State<OptionsPage> createState() => _OptionsPageState();
}

class _OptionsPageState extends State<OptionsPage> {
  final search = TextEditingController();
  final folded = <String>{};
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void reload() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final terms = noteKey(search.text);
    final rows = widget
        .options(context, reload)
        .where(
          (e) => terms
              .split(' ')
              .every(
                noteKey('${e.title} ${e.hint} ${e.tags} ${e.group}').contains,
              ),
        )
        .toList();
    final p = context.lq;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('Ajustes', 'Settings'),
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: tr('Ayuda', 'Help'),
            onPressed: () {
              if (widget.help != null) {
                widget.help!(context, reload);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const UserManual()),
                );
              }
            },
            icon: const Icon(Icons.help_outline_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Aura(
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: search,
                      onChanged: (_) => reload(),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: tr('Buscar en ajustes', 'Search settings'),
                        filled: true,
                        fillColor: p.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: tr('Borrar búsqueda', 'Clear search'),
                                onPressed: () {
                                  search.clear();
                                  reload();
                                },
                                icon: const Icon(Icons.close),
                              ),
                      ),
                    ),
                    if (rows.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 30),
                        child: Text(
                          tr(
                            'Prueba con «color», «amigos» o «avisos».',
                            'Try «color», «friends» or «reminders».',
                          ),
                        ),
                      ),
                    for (final group in rows.map((r) => r.group).toSet()) ...[
                      MergeSemantics(
                        child: Semantics(
                          header: true,
                          button: terms.isEmpty,
                          expanded: terms.isNotEmpty || !folded.contains(group),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: terms.isNotEmpty
                                ? null
                                : () => setState(() {
                                    if (!folded.remove(group))
                                      folded.add(group);
                                  }),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(8, 19, 8, 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      group,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 17,
                                        color: p.lilac,
                                      ),
                                    ),
                                  ),
                                  if (terms.isEmpty)
                                    AnimatedRotation(
                                      duration:
                                          MediaQuery.disableAnimationsOf(
                                            context,
                                          )
                                          ? Duration.zero
                                          : const Duration(milliseconds: 230),
                                      curve: Curves.easeOutCubic,
                                      turns: folded.contains(group) ? 0 : .5,
                                      child: Icon(
                                        Icons.expand_more,
                                        color: p.lilac,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedSize(
                        key: ValueKey(group),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: terms.isEmpty && folded.contains(group)
                            ? const SizedBox(width: double.infinity)
                            : OptionGroup([
                                for (final r in rows.where(
                                  (r) => r.group == group,
                                ))
                                  Builder(
                                    builder: (ctx) {
                                      final color = r.alert
                                          ? Theme.of(context).colorScheme.error
                                          : p.lilac;
                                      return ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 2,
                                            ),
                                        leading: CircleAvatar(
                                          radius: 19,
                                          backgroundColor: color.withValues(
                                            alpha: .115,
                                          ),
                                          child: Icon(
                                            r.icon,
                                            size: 21,
                                            color: color,
                                          ),
                                        ),
                                        title: Text(
                                          r.title,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: r.alert ? color : null,
                                          ),
                                        ),
                                        subtitle: r.hint.isEmpty
                                            ? null
                                            : Text(
                                                r.hint,
                                                style: TextStyle(
                                                  color: p.subtle,
                                                  fontSize: 13,
                                                ),
                                              ),
                                        trailing: Icon(
                                          Icons.chevron_right_rounded,
                                          color: p.subtle,
                                        ),
                                        onTap: () {
                                          FocusManager.instance.primaryFocus
                                              ?.unfocus();
                                          r.launch();
                                        },
                                      );
                                    },
                                  ),
                              ]),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(
                        tr('Versión 1.8.0', 'Version 1.8.0'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.subtle, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class OptionGroup extends StatelessWidget {
  final List<Widget> children;
  const OptionGroup(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Frost(
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, option) in children.indexed) ...[
            if (i != 0)
              Divider(
                color: context.lq.line,
                height: 1,
                indent: 16,
                endIndent: 16,
              ),
            option,
          ],
        ],
      ),
    ),
  );
}

class SettingsBody extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const SettingsBody(this.title, this.children, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Aura(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class LookPage extends StatefulWidget {
  final SharedPreferences prefs;
  final ValueChanged<ThemeMode> changeMode;
  final VoidCallback changeLook;
  const LookPage(this.prefs, this.changeMode, this.changeLook, {super.key});
  @override
  State<LookPage> createState() => _LookPageState();
}

class _LookPageState extends State<LookPage> {
  SharedPreferences get prefs => widget.prefs;
  Future<void> put(String key, Object v) async {
    try {
      final ok = v is int
          ? await prefs.setInt(key, v)
          : await prefs.setBool(key, v as bool);
      if (!ok) throw StateError('write');
      if (!mounted) return;
      widget.changeLook();
      setState(() {});
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'No se pudo guardar la preferencia.',
                'Could not save the preference.',
              ),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lq;
    final mode = prefs.getString('lifequest-appearance') ?? 'system';
    const title = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);
    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 9, left: 4),
      child: Text(s, style: title.copyWith(color: p.lilac)),
    );
    return SettingsBody(tr('Interfaz', 'Interface'), [
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.palette_outlined, color: p.lilac),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${accentChoices[p.tone].$1} · ${p.glass ? tr('Cristal', 'Glass') : tr('Sólido', 'Solid')}',
                    style: title,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final x in [
                  (
                    ThemeMode.system,
                    Icons.brightness_auto_outlined,
                    tr('Sistema', 'System'),
                  ),
                  (
                    ThemeMode.light,
                    Icons.light_mode_outlined,
                    tr('Claro', 'Light'),
                  ),
                  (
                    ThemeMode.dark,
                    Icons.dark_mode_outlined,
                    tr('Oscuro', 'Dark'),
                  ),
                ])
                  ChoiceChip(
                    key: ValueKey('theme-' + x.$1.name),
                    avatar: Icon(x.$2, size: 17),
                    showCheckmark: false,
                    selected: mode == x.$1.name,
                    label: Text(x.$3),
                    onSelected: (_) {
                      widget.changeMode(x.$1);
                      setState(() {});
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 4,
              runSpacing: 6,
              children: [
                for (final (i, c) in accentChoices.indexed)
                  MergeSemantics(
                    child: Semantics(
                      selected: p.tone == i,
                      child: IconButton(
                        tooltip: c.$1,
                        onPressed: () => put('look-tone', i),
                        icon: CircleAvatar(
                          radius: 17,
                          backgroundColor: Color(p.light ? c.$2 : c.$3),
                          child: p.tone == i
                              ? Icon(
                                  Icons.check_rounded,
                                  color: p.ink,
                                  size: 22,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      OptionGroup([
        SwitchListTile(
          value: p.glass,
          onChanged: p.contrast ? null : (v) => put('look-glass', v),
          title: Text(tr('Efecto cristal', 'Glass effect')),
          subtitle: Text(
            p.contrast
                ? tr(
                    'En pausa por el contraste alto.',
                    'Paused because of high contrast.',
                  )
                : tr(
                    'Paneles translúcidos sobre un fondo de color difuminado.',
                    'Translucent panels over a blurred colour background.',
                  ),
          ),
        ),
        SwitchListTile(
          value: p.compact,
          onChanged: p.contrast ? null : (v) => put('look-compact', v),
          title: Text(tr('Diseño compacto', 'Compact layout')),
          subtitle: Text(
            p.contrast
                ? tr(
                    'En pausa por el contraste alto.',
                    'Paused because of high contrast.',
                  )
                : tr(
                    'Reduce los espacios entre controles.',
                    'Reduces the space between controls.',
                  ),
          ),
        ),
      ]),
      label(tr('Movimiento', 'Motion')),
      OptionGroup([
        SwitchListTile(
          value: prefs.getBool('look-still') ?? false,
          onChanged: (v) => put('look-still', v),
          title: Text(tr('Reducir movimiento', 'Reduce motion')),
          subtitle: Text(
            tr(
              'Limita las animaciones. Se respeta también el ajuste del sistema.',
              'Limits animations. The system setting is respected too.',
            ),
          ),
        ),
      ]),
      label(tr('Navegación', 'Navigation')),
      OptionGroup([
        SwitchListTile(
          value: p.shortNav,
          onChanged: (v) => put('look-nav', v),
          title: Text(tr('Solo la etiqueta activa', 'Only the active label')),
          subtitle: Text(
            tr(
              'En la barra inferior se muestra el nombre de la sección abierta.',
              'The bottom bar shows the name of the open section.',
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: [0, 1, 2, 3, 5].contains(prefs.getInt('look-home'))
                ? prefs.getInt('look-home')
                : 0,
            decoration: InputDecoration(
              labelText: tr('Página al iniciar', 'Start page'),
            ),
            key: ValueKey(prefs.getInt('look-home') ?? 0),
            items: [
              for (final entry in {
                0: tr('Hoy', 'Today'),
                1: tr('Agenda', 'Calendar'),
                2: tr('Notas', 'Notes'),
                3: tr('Pase', 'Pass'),
                5: tr('Perfil', 'Profile'),
              }.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (v) {
              if (v != null) put('look-home', v);
            },
          ),
        ),
      ]),
      const SizedBox(height: 14),
      TextButton.icon(
        icon: const Icon(Icons.restart_alt_rounded),
        label: Text(tr('Restablecer interfaz', 'Reset interface')),
        onPressed: () async {
          for (final key in [
            'look-still',
            'look-tone',
            'look-glass',
            'look-compact',
            'look-nav',
            'look-home',
          ]) {
            await prefs.remove(key);
          }
          if (!mounted) return;
          widget.changeMode(ThemeMode.system);
          widget.changeLook();
          setState(() {});
        },
      ),
    ]);
  }
}

const accessScales = [0.0, 1.2, 1.4];
int accessSize(SharedPreferences prefs) =>
    (prefs.getInt('access-size') ?? 0).clamp(0, accessScales.length - 1);

MediaQueryData accessMedia(MediaQueryData source, SharedPreferences prefs) {
  final size = accessSize(prefs);
  return source.copyWith(
    alwaysUse24HourFormat: true,
    disableAnimations:
        source.disableAnimations || (prefs.getBool('look-still') ?? false),
    highContrast:
        source.highContrast || (prefs.getBool('access-contrast') ?? false),
    boldText: source.boldText || (prefs.getBool('access-bold') ?? false),
    textScaler: size == 0
        ? source.textScaler
        : source.textScaler.clamp(minScaleFactor: accessScales[size]),
  );
}

class AccessibilityPage extends StatefulWidget {
  final SharedPreferences prefs;
  final VoidCallback changeLook;
  const AccessibilityPage(this.prefs, this.changeLook, {super.key});
  @override
  State<AccessibilityPage> createState() => _AccessibilityPageState();
}

class _AccessibilityPageState extends State<AccessibilityPage> {
  Future<void> put(String key, Object value) async {
    try {
      final ok = value is int
          ? await widget.prefs.setInt(key, value)
          : await widget.prefs.setBool(key, value as bool);
      if (!ok) throw StateError('storage');
      widget.changeLook();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'No se pudo guardar la preferencia.',
                'Could not save the preference.',
              ),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.prefs;
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 10),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: context.lq.lilac,
          ),
        ),
      ),
    );
    Widget toggle(
      String key,
      String title,
      String help, {
      bool initial = false,
    }) => SwitchListTile.adaptive(
      title: Text(title),
      subtitle: Text(help),
      value: prefs.getBool(key) ?? initial,
      onChanged: (v) => put(key, v),
    );
    return SettingsBody(tr('Accesibilidad', 'Accessibility'), [
      heading(tr('Lectura', 'Reading')),
      OptionGroup([
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Tamaño del texto', 'Text size'),
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                tr(
                  'Si la letra del sistema es mayor, se conserva su tamaño.',
                  'If the system font is larger, its size is kept.',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final (i, name) in [
                    tr('Sistema', 'System'),
                    tr('Grande', 'Large'),
                    tr('Muy grande', 'Very large'),
                  ].indexed)
                    ChoiceChip(
                      label: Text(name),
                      selected: accessSize(prefs) == i,
                      onSelected: (_) => put('access-size', i),
                    ),
                ],
              ),
            ],
          ),
        ),
        toggle(
          'access-bold',
          tr('Texto en negrita', 'Bold text'),
          tr(
            'Destaca el texto en toda la aplicación.',
            'Makes text stand out across the whole app.',
          ),
        ),
        toggle(
          'access-contrast',
          tr('Contraste alto', 'High contrast'),
          tr(
            'Refuerza el texto y los bordes. Suspende el cristal y el diseño compacto sin perder tus preferencias.',
            'Strengthens text and borders. Pauses glass and compact layout without losing your preferences.',
          ),
        ),
      ]),
      heading(tr('Movimiento y navegación', 'Motion and navigation')),
      OptionGroup([
        toggle(
          'look-still',
          tr('Reducir movimiento', 'Reduce motion'),
          tr(
            'La llama y los cambios de sección quedan sin animación.',
            'The flame and section changes are not animated.',
          ),
        ),
        toggle(
          'lq-swipe',
          tr('Deslizar entre pestañas', 'Swipe between tabs'),
          tr(
            'Hacia la derecha para volver a la pestaña anterior y hacia la izquierda para avanzar.',
            'To the right to go back to the previous tab and to the left to move forward.',
          ),
          initial: true,
        ),
      ]),
      heading(tr('Lector de pantalla y teclado', 'Screen reader and keyboard')),
      Panel(
        Text(
          tr(
            'Con TalkBack o VoiceOver, recorre los controles y toca dos veces para activarlos. Puedes cambiar de sección con la barra de pestañas. Al detectar la navegación accesible del sistema, LifeQuest reserva los gestos para el lector.\n\nCon teclado, usa Tab para recorrer los controles y Entrar para activarlos. Ctrl + Re Pág vuelve a la pestaña anterior y Ctrl + Av Pág avanza.',
            'With TalkBack or VoiceOver, move through the controls and double-tap to activate them. You can change section with the tab bar. When system accessible navigation is detected, LifeQuest leaves the gestures to the reader.\n\nWith a keyboard, use Tab to move through the controls and Enter to activate them. Ctrl + Page Up goes back to the previous tab and Ctrl + Page Down moves forward.',
          ),
        ),
      ),
    ]);
  }
}
