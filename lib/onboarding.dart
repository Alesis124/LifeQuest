import 'a11y.dart';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'avatar.dart';
import 'birthdays.dart';
import 'calendar_memory.dart';
import 'phone.dart';
import 'session.dart';
import 'i18n.dart';
import 'language.dart';

/// Propone un nombre de usuario a partir del nombre o del correo de Google.
String suggestUsername(String? name, String? email) {
  String clean(String value) {
    var text = value;
    const from = 'áàäâãéèëêíìïîóòöôõúùüûñçÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑÇ';
    const to = 'aaaaaeeeeiiiiooooouuuuncAAAAAEEEEIIIIOOOOOUUUUNC';
    for (var i = 0; i < from.length; i++) {
      text = text.replaceAll(from[i], to[i]);
    }
    text = text.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '');
    return text.length > 24 ? text.substring(0, 24) : text;
  }

  var base = clean(name ?? '');
  if (base.length < 3) base = clean((email ?? '').split('@').first);
  return base.length < 3 ? 'aventurero' : base;
}

/// Avatares incluidos, para quien no quiera usar una foto.
List<(String, String, Color)> get avatarPresets => [
  (tr('Zorro', 'Fox'), '🦊', Color(0xff7c5cff)),
  ('Panda', '🐼', Color(0xff1f9d8a)),
  (tr('Rana', 'Frog'), '🐸', Color(0xffd9822b)),
  (tr('Búho', 'Owl'), '🦉', Color(0xff3565c9)),
  (tr('Gato', 'Cat'), '🐱', Color(0xffc2417a)),
  (tr('Perro', 'Dog'), '🐶', Color(0xff4f8f3a)),
  (tr('León', 'Lion'), '🦁', Color(0xff8a3fc7)),
  (tr('Dragón', 'Dragon'), '🐲', Color(0xffc23b3b)),
];

Future<Uint8List> drawPreset(String emoji, Color color) async {
  const side = 512.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, side, side),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(side, side), [
        color,
        Color.lerp(color, const Color(0xff000000), .4)!,
      ]),
  );
  final text = TextPainter(
    text: TextSpan(text: emoji, style: const TextStyle(fontSize: 270)),
    textDirection: TextDirection.ltr,
  )..layout();
  text.paint(canvas, Offset((side - text.width) / 2, (side - text.height) / 2));
  final picture = recorder.endRecording();
  final image = await picture.toImage(512, 512);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  text.dispose();
  return data!.buffer.asUint8List();
}

Future<void> uploadAvatar(List<int> bytes, String uid) => api(
  '/avatar',
  method: 'PUT',
  body: {'avatar_base64': base64Encode(bytes)},
  expectedUser: uid,
);

/// La foto de Google en grande: por defecto llega a 96 píxeles.
Uri? googlePhoto(String? url) {
  final uri = Uri.tryParse(
    (url ?? '').replaceFirst(RegExp(r'=s\d+(-c)?$'), '=s512-c'),
  );
  return uri != null && uri.isScheme('https') ? uri : null;
}

/// Segundo paso de la bienvenida: el idioma.
class LanguageStep extends StatelessWidget {
  final VoidCallback onNext;
  const LanguageStep({super.key, required this.onNext});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        tr('Elige tu idioma', 'Choose your language'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text(
        tr(
          'Podrás cambiarlo cuando quieras en Ajustes.',
          'You can change it whenever you like in Settings.',
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 20),
      const LanguagePicker(),
      const SizedBox(height: 24),
      FilledButton(onPressed: onNext, child: Text(tr('Continuar', 'Continue'))),
    ],
  );
}

/// Tercer paso de la bienvenida: la foto de perfil.
class PhotoStep extends StatefulWidget {
  final LifeUser user;
  final VoidCallback onNext;
  const PhotoStep({super.key, required this.user, required this.onNext});
  @override
  State<PhotoStep> createState() => _PhotoStepState();
}

class _PhotoStepState extends State<PhotoStep> {
  bool busy = false;
  int version = 0;
  String? error;
  Uri? get google => googlePhoto(widget.user.photo);

  @override
  void initState() {
    super.initState();
    if (google != null) _useGoogle(onlyIfEmpty: true);
  }

  Future<void> _apply(
    Future<List<int>?> Function() bytes, {
    bool quiet = false,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = await bytes();
      if (value != null) {
        await uploadAvatar(value, widget.user.uid);
        version++;
      }
    } catch (e) {
      debugPrint('LifeQuest onboarding photo: ${apiDiagnostic(e)}');
      if (!quiet)
        error = tr(
          'No se pudo guardar la foto. Prueba otra vez.',
          'Could not save the photo. Try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _useGoogle({bool onlyIfEmpty = false}) => _apply(() async {
    if (onlyIfEmpty) {
      final current = await api('/avatar', expectedUser: widget.user.uid);
      if (current['avatar_base64'] != null) return null;
    }
    final answer = await http.get(google!).timeout(const Duration(seconds: 15));
    if (answer.statusCode != 200) throw StateError('photo');
    return answer.bodyBytes;
  }, quiet: onlyIfEmpty);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        tr('Tu foto de perfil', 'Your profile photo'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text(
        tr(
          'Toca la foto para hacer una o elegirla de la galería, o usa un avatar.',
          'Tap the photo to take one or choose it from the gallery, or use an avatar.',
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 20),
      Center(
        child: ProfilePhoto(
          key: ValueKey(('welcome-photo', version)),
          editable: true,
          radius: 60,
        ),
      ),
      const SizedBox(height: 20),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (name, emoji, color) in avatarPresets)
            Semantics(
              button: true,
              label: 'Avatar $name',
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('avatar-$name'),
                customBorder: const CircleBorder(),
                onTap: busy
                    ? null
                    : () => _apply(() => drawPreset(emoji, color)),
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: color,
                  child: Text(emoji, style: const TextStyle(fontSize: 28)),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      if (google != null)
        TextButton.icon(
          onPressed: busy ? null : () => _useGoogle(),
          icon: const Icon(Icons.account_circle_outlined),
          label: Text(tr('Usar mi foto de Google', 'Use my Google photo')),
        ),
      if (busy) const LoadingBar(),
      if (error != null)
        Announce(
          Text(
            error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: busy ? null : widget.onNext,
        child: Text(tr('Continuar', 'Continue')),
      ),
    ],
  );
}

/// Último paso: calendarios y cumpleaños.
class CalendarStep extends StatefulWidget {
  final String uid;
  final VoidCallback onDone;
  const CalendarStep({super.key, required this.uid, required this.onDone});
  @override
  State<CalendarStep> createState() => _CalendarStepState();
}

class _CalendarStepState extends State<CalendarStep> {
  List<Map>? rows;
  final picked = <int>{};
  bool birthdays = true, busy = false;
  String? error;

  Future<void> connect() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!await permit(context, 'calendar') || !mounted) return;
      final found = List<Map>.from(
        await phone.invokeListMethod('calendars') ?? [],
      );
      if (!mounted) return;
      rows = found;
      picked.clear();
      // De entrada, el calendario principal de cada cuenta y los cumpleaños.
      for (var i = 0; i < found.length; i++) {
        final c = found[i];
        if (c['available'] != false &&
            (c['label'] == c['account'] ||
                isBirthdayCalendar('${c['label']}'))) {
          picked.add(i);
        }
      }
    } on PlatformException {
      error = tr(
        'No se pudieron leer los calendarios.',
        'Could not read the calendars.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(birthdaysKey(widget.uid), birthdays);
    final choice = [
      for (var i = 0; i < (rows?.length ?? 0); i++)
        if (picked.contains(i)) rows![i],
    ];
    if (choice.isNotEmpty) {
      await prefs.setString(selectionKey(widget.uid), jsonEncode(choice));
      await rememberCalendars(prefs, widget.uid);
    }
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final found = rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Tu calendario', 'Your calendar'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          tr(
            'Verás tus eventos en Agenda y podrás recibir una tarea para felicitar en cada cumpleaños. Se recordará aunque reinstales la app.',
            'You will see your events in Calendar and can get a task to greet people on each birthday. It will be remembered even if you reinstall the app.',
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        if (found == null)
          OutlinedButton.icon(
            onPressed: busy ? null : connect,
            icon: const Icon(Icons.calendar_month_rounded),
            label: Text(
              tr('Conectar Google Calendar', 'Connect Google Calendar'),
            ),
          )
        else if (found.isEmpty)
          Text(
            tr(
              'No hay calendarios de Google en este teléfono. Puedes conectarlos más adelante desde Agenda.',
              'There are no Google calendars on this phone. You can connect them later from Calendar.',
            ),
            textAlign: TextAlign.center,
          )
        else ...[
          for (var i = 0; i < found.length; i++)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${found[i]['label']}'),
              subtitle: Text('${found[i]['account']}'),
              value: picked.contains(i),
              onChanged: found[i]['available'] == false
                  ? null
                  : (on) => setState(
                      () => on == true ? picked.add(i) : picked.remove(i),
                    ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              tr('Felicitar en los cumpleaños', 'Greet on birthdays'),
            ),
            subtitle: Text(
              tr(
                'Crea la tarea «Felicitar a…» ese día.',
                'Creates a task to greet them that day.',
              ),
            ),
            value: birthdays,
            onChanged: (v) => setState(() => birthdays = v),
          ),
        ],
        if (error != null)
          Announce(
            Text(
              error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 16),
        if (busy) const LoadingBar(),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(tr('Comenzar mi aventura', 'Start my adventure')),
        ),
      ],
    );
  }
}
