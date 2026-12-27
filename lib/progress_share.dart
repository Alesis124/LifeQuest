import 'spark.dart';

import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import 'avatar.dart';
import 'model.dart';
import 'progress.dart';
import 'style.dart';
import 'vector.dart';
import 'i18n.dart';

Future<Uint8List> pngBytes(GlobalKey key, {double ratio = 3}) async {
  final box = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await box.toImage(pixelRatio: ratio);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
  }
}

Future<void> sendPng(BuildContext context, GlobalKey key, String name) async {
  try {
    await WidgetsBinding.instance.endOfFrame;
    final bytes = await pngBytes(key);
    if (!context.mounted) return;
    final box = key.currentContext!.findRenderObject() as RenderBox;
    await Share.shareXFiles(
      [XFile.fromData(bytes, name: name, mimeType: 'image/png')],
      fileNameOverrides: [name],
      sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
    );
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'No se pudo compartir la imagen. Inténtalo otra vez.',
              'Could not share the image. Try again.',
            ),
          ),
        ),
      );
  }
}

class ProgressShare extends StatefulWidget {
  final SharedPreferences? store;
  final Color? frameColor;
  final String handle;
  final Progress career, pass;
  final int streak, completed;
  final Season season;
  const ProgressShare({
    super.key,
    required this.store,
    this.frameColor,
    required this.handle,
    required this.career,
    required this.pass,
    required this.streak,
    required this.completed,
    required this.season,
  });
  @override
  State<ProgressShare> createState() => _ProgressShareState();
}

class _ProgressShareState extends State<ProgressShare> {
  final graphic = GlobalKey();
  bool photo = true, busy = false;
  Future<void> share() async {
    setState(() => busy = true);
    try {
      await sendPng(
        context,
        graphic,
        tr('LifeQuest-progreso.png', 'LifeQuest-progress.png'),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Color(accentChoices[context.lq.tone].$3);
    final rank = rankIndex(widget.pass.level);
    const white = Colors.white;
    const muted = Color(0xffc4cbd8);
    Widget stat(String value, String label, IconData icon, Color color) =>
        Expanded(
          child: Column(
            children: [
              icon == Icons.local_fire_department_rounded
                  ? StreakFlame(widget.streak, lit: widget.streak > 0, size: 28)
                  : Icon(icon, color: color, size: 23),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              ),
            ],
          ),
        );
    final card = Container(
      width: 360,
      height: 450,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(.76, -.88),
          radius: .96,
          colors: [
            Color.lerp(const Color(0xff101521), accent, .44)!,
            const Color(0xff101521),
          ],
        ),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: 'LqSans',
          color: white,
          fontSize: 14,
        ),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.bolt_rounded, size: 24, color: accent),
                const Text(
                  'LifeQuest',
                  style: TextStyle(
                    fontSize: 19,
                    letterSpacing: -.6,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    alignment: Alignment.centerRight,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tr('MI PROGRESO', 'MY PROGRESS'),
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.55,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 25),
            Row(
              children: [
                if (photo)
                  ProfilePhoto(
                    localStore: widget.store,
                    radius: 34,
                    frameColor: widget.frameColor ?? accent,
                  )
                else
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: accent,
                    child: Text(
                      widget.handle.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: Color(0xff101521),
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '@${widget.handle}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: accent,
                          fontSize: widget.handle.length > 18 ? 15 : 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tr(
                            'Nivel ${widget.career.level}',
                            'Level ${widget.career.level}',
                          ),
                          style: const TextStyle(
                            fontSize: 33,
                            letterSpacing: -1.1,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      tr(
                        '${widget.career.xp} XP totales',
                        '${widget.career.xp} total XP',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      tr(
                        '${widget.career.left} XP para subir',
                        '${widget.career.left} XP to level up',
                      ),
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: widget.career.fraction,
                minHeight: 7,
                color: accent,
                backgroundColor: white.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            const Spacer(),
            Container(
              decoration: BoxDecoration(
                color: white.withValues(alpha: .055),
                borderRadius: BorderRadius.circular(21),
                border: Border.all(color: white.withValues(alpha: .10)),
              ),
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Row(
                children: [
                  stat(
                    '${widget.streak}',
                    widget.streak == 1
                        ? tr('Día de racha', 'Streak day')
                        : tr('Días de racha', 'Streak days'),
                    Icons.local_fire_department_rounded,
                    const Color(0xffffb16e),
                  ),
                  stat(
                    '${widget.completed}',
                    tr('Completadas', 'Completed'),
                    Icons.check_circle_outline_rounded,
                    const Color(0xff78e1be),
                  ),
                  stat(
                    '${widget.pass.level}',
                    tr('Nivel de pase', 'Pass level'),
                    Icons.shield_outlined,
                    accent,
                  ),
                ],
              ),
            ),
            const Spacer(),
            Row(
              children: [
                Crest(
                  rank: rank,
                  season: widget.season.id,
                  year: widget.season.year,
                  size: 60,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ranks[rank],
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        tr(
                          '${widget.season.id} · ${widget.pass.xp} XP de temporada',
                          '${widget.season.id} · ${widget.pass.xp} season XP',
                        ),
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Compartir progreso', 'Share progress'))),
      body: Aura(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 410),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(25),
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: MediaQuery.withNoTextScaling(
                          child: RepaintBoundary(key: graphic, child: card),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: photo,
                      onChanged: busy ? null : (v) => setState(() => photo = v),
                      title: Text(
                        tr('Incluir foto de perfil', 'Include profile photo'),
                      ),
                    ),
                    Text(
                      tr(
                        'Solo se comparte la imagen de arriba. Tu nombre personal, tus tareas y tu código quedan fuera.',
                        'Only the image above is shared. Your personal name, your tasks and your code are left out.',
                      ),
                      style: TextStyle(color: context.lq.subtle),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: busy ? null : share,
                      icon: const Icon(Icons.ios_share_rounded),
                      label: Text(tr('Compartir imagen', 'Share image')),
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
