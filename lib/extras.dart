import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'style.dart';
import 'i18n.dart';

class FocusTimer extends StatefulWidget {
  final SharedPreferences prefs;
  final String uid;
  const FocusTimer(this.prefs, this.uid, {super.key});
  @override
  State<FocusTimer> createState() => _FocusTimerState();
}

class _FocusTimerState extends State<FocusTimer> {
  int minutes = 25, remaining = 1500;
  DateTime? end;
  Timer? tick;
  String get key => 'focus-${widget.uid}';
  @override
  void initState() {
    super.initState();
    minutes = widget.prefs.getInt('$key-min') ?? 25;
    remaining = widget.prefs.getInt('$key-rem') ?? minutes * 60;
    final stamp = widget.prefs.getInt('$key-until');
    if (stamp != null) {
      end = DateTime.fromMillisecondsSinceEpoch(stamp);
      run();
    }
  }

  void store() {
    widget.prefs.setInt('$key-min', minutes);
    widget.prefs.setInt('$key-rem', remaining);
    if (end == null) {
      widget.prefs.remove('$key-until');
    } else {
      widget.prefs.setInt('$key-until', end!.millisecondsSinceEpoch);
    }
  }

  void run() {
    tick?.cancel();
    tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || end == null) {
        t.cancel();
        return;
      }
      setState(() {
        remaining = (end!.difference(DateTime.now()).inMilliseconds / 1000)
            .ceil()
            .clamp(0, minutes * 60);
        if (remaining == 0) {
          end = null;
          t.cancel();
          store();
        }
      });
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  void reset(int n) => setState(() {
    tick?.cancel();
    end = null;
    minutes = n;
    remaining = n * 60;
    store();
  });
  void toggle() => setState(() {
    if (end == null) {
      if (remaining == 0) remaining = minutes * 60;
      end = DateTime.now().add(Duration(seconds: remaining));
      run();
    } else {
      tick?.cancel();
      end = null;
    }
    store();
  });
  @override
  Widget build(BuildContext context) => Panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.timelapse, color: context.lq.lilac, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('Concentración', 'Focus'),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            PopupMenuButton<int>(
              tooltip: tr('Duración del bloque', 'Block length'),
              enabled: end == null,
              onSelected: reset,
              itemBuilder: (_) => [
                for (final n in [15, 25, 45])
                  PopupMenuItem(value: n, child: Text('$n min')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Text(
                      '$minutes min',
                      style: TextStyle(color: context.lq.lilac),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down,
                      size: 18,
                      color: context.lq.lilac,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${(remaining ~/ 60).toString().padLeft(2, "0")}:${(remaining % 60).toString().padLeft(2, "0")}',
                  semanticsLabel: tr(
                    'Tiempo restante, ${remaining ~/ 60} minutos y ${remaining % 60} segundos',
                    'Time left, ${remaining ~/ 60} minutes and ${remaining % 60} seconds',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 37,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            IconButton.filled(
              onPressed: toggle,
              tooltip: end == null
                  ? tr('Iniciar bloque', 'Start block')
                  : tr('Pausar', 'Pause'),
              icon: Icon(end == null ? Icons.play_arrow_rounded : Icons.pause),
            ),
            IconButton(
              tooltip: tr('Reiniciar', 'Restart'),
              onPressed: () => reset(minutes),
              icon: const Icon(Icons.restart_alt),
            ),
          ],
        ),
        const SizedBox(height: 15),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: 1 - remaining / (minutes * 60),
            color: context.lq.mint,
            borderRadius: BorderRadius.circular(9),
          ),
        ),
        if (remaining == 0)
          Padding(
            padding: EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                tr('Bloque completado', 'Block completed'),
                style: TextStyle(color: context.lq.mint),
              ),
            ),
          ),
      ],
    ),
  );
}
