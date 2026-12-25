/// Logros y pases del perfil. Sin Flutter: solo reglas sobre el progreso.
library;

import 'model.dart';
import 'progress.dart';

enum BadgeShape {
  circle,
  hexagon,
  star,
  shield,
  diamond,
  octagon,
  pentagon,
  burst,
}

class Achievement {
  final String id, name, how, glyph;
  final BadgeShape shape;
  final int color;

  /// Los secretos no explican cómo se consiguen hasta desbloquearlos.
  final bool secret;
  const Achievement(
    this.id,
    this.name,
    this.how,
    this.glyph,
    this.shape,
    this.color, {
    this.secret = false,
  });
}

const maxPinnedAchievements = 5;
const maxPreviousPasses = 3;

const achievements = <Achievement>[
  Achievement(
    'first',
    'Primer paso',
    'Completa tu primera tarea.',
    'flag',
    BadgeShape.circle,
    0xff2fbf8f,
  ),
  Achievement(
    'done50',
    'Constante',
    'Completa 50 tareas.',
    'check',
    BadgeShape.hexagon,
    0xff3d8bfd,
  ),
  Achievement(
    'done500',
    'Imparable',
    'Completa 500 tareas.',
    'rocket',
    BadgeShape.star,
    0xffe8590c,
  ),
  Achievement(
    'day100',
    'Día productivo',
    'Gana 100 XP o más en un día.',
    'bolt',
    BadgeShape.diamond,
    0xff9775fa,
  ),
  Achievement(
    'day250',
    'Día épico',
    'Gana 250 XP o más en un día.',
    'thunder',
    BadgeShape.burst,
    0xffd6336c,
  ),
  Achievement(
    'streak7',
    'Semana de fuego',
    'Consigue una racha de 7 días.',
    'fire',
    BadgeShape.shield,
    0xfff76707,
  ),
  Achievement(
    'streak30',
    'Mes en llamas',
    'Consigue una racha de 30 días.',
    'fire',
    BadgeShape.octagon,
    0xffe03131,
  ),
  Achievement(
    'streak100',
    'Centenario',
    'Consigue una racha de 100 días.',
    'crown',
    BadgeShape.burst,
    0xfff59f00,
  ),
  Achievement(
    'level10',
    'Diez de diez',
    'Llega al nivel total 10.',
    'medal',
    BadgeShape.pentagon,
    0xff15aabf,
  ),
  Achievement(
    'xp10000',
    'Coleccionista',
    'Acumula 10 000 XP.',
    'gem',
    BadgeShape.diamond,
    0xff4c6ef5,
  ),
  Achievement(
    'notes10',
    'Todo apuntado',
    'Guarda 10 notas.',
    'note',
    BadgeShape.hexagon,
    0xfffab005,
  ),
  Achievement(
    'early',
    'Madrugador',
    'Completar una tarea entre las 05:00 y las 07:00.',
    'sun',
    BadgeShape.circle,
    0xffff922b,
    secret: true,
  ),
  Achievement(
    'night',
    'Búho',
    'Completar una tarea entre las 00:00 y las 05:00.',
    'moon',
    BadgeShape.pentagon,
    0xff5f3dc4,
    secret: true,
  ),
  Achievement(
    'turbo',
    'Modo turbo',
    'Completar 10 tareas en un mismo día.',
    'speed',
    BadgeShape.octagon,
    0xff0ca678,
    secret: true,
  ),
  Achievement(
    'comeback',
    'El regreso',
    'Volver a completar tareas tras 14 días sin hacerlo.',
    'replay',
    BadgeShape.shield,
    0xff1c7ed6,
    secret: true,
  ),
  Achievement(
    'newyear',
    'Propósito cumplido',
    'Completar una tarea un 1 de enero.',
    'party',
    BadgeShape.star,
    0xffc2255c,
    secret: true,
  ),
];

Achievement? achievement(String id) {
  for (final a in achievements) {
    if (a.id == id) return a;
  }
  return null;
}

/// Lo que se cumple ahora mismo con los datos guardados.
Set<String> computedAchievements(Game g, DateTime now) {
  final perDay = <String, int>{};
  var early = false, night = false, newYear = false;
  for (final v in g.completions.values) {
    final date = v['date'] as String;
    perDay[date] = (perDay[date] ?? 0) + 1;
    if (date.endsWith('-01-01')) newYear = true;
    final at = DateTime.tryParse(v['at']?.toString() ?? '');
    if (at == null) continue;
    if (at.hour < 5) night = true;
    if (at.hour >= 5 && at.hour < 7) early = true;
  }
  final dates = perDay.keys.toList()..sort();
  var comeback = false;
  for (var i = 1; i < dates.length; i++) {
    if (dayDistance(DateTime.parse(dates[i - 1]), DateTime.parse(dates[i])) >
        14) {
      comeback = true;
    }
  }
  final done = g.completions.length;
  final xp = g.xp, best = g.bestDay, streak = g.streak(now);
  return {
    if (done >= 1) 'first',
    if (done >= 50) 'done50',
    if (done >= 500) 'done500',
    if (best >= 100) 'day100',
    if (best >= 250) 'day250',
    if (streak >= 7) 'streak7',
    if (streak >= 30) 'streak30',
    if (streak >= 100) 'streak100',
    if (Progress(xp).level >= 10) 'level10',
    if (xp >= 10000) 'xp10000',
    if (g.notes.length >= 10) 'notes10',
    if (early) 'early',
    if (night) 'night',
    if (perDay.values.any((n) => n >= 10)) 'turbo',
    if (comeback) 'comeback',
    if (newYear) 'newyear',
  };
}

/// Un logro ganado se conserva aunque luego se borren tareas o baje la racha.
Set<String> unlockedAchievements(Game g, DateTime now) => {
  ...g.showcase.earned,
  ...computedAchievements(g, now),
};

/// Guarda los logros nuevos y los devuelve para poder anunciarlos.
List<Achievement> collectAchievements(Game g, DateTime now) {
  final fresh = computedAchievements(g, now).difference(g.showcase.earned);
  g.showcase.earned.addAll(fresh);
  return [
    for (final a in achievements)
      if (fresh.contains(a.id)) a,
  ];
}

/// Los que se ven en el perfil, en el orden elegido.
List<Achievement> pinnedAchievements(Game g, Set<String> unlocked) {
  final chosen =
      g.showcase.pinned ??
      [
        for (final a in achievements)
          if (unlocked.contains(a.id)) a.id,
      ];
  return [
    for (final id in chosen)
      if (unlocked.contains(id)) ?achievement(id),
  ].take(maxPinnedAchievements).toList();
}

class PassRecord {
  final Season season;
  final int xp;
  const PassRecord(this.season, this.xp);
  String get key => dayKey(season.start);
  int get level => Progress(xp, pass: true).level;
  int get rank => rankIndex(level);
}

/// El pase actual primero y después los anteriores en los que ganaste XP.
List<PassRecord> passHistory(Game g, DateTime now) {
  final seasons = <String, Season>{};
  final totals = <String, int>{};
  final current = Season.at(now);
  seasons[dayKey(current.start)] = current;
  totals[dayKey(current.start)] = 0;
  for (final v in g.completions.values) {
    final season = Season.at(DateTime.parse(v['date'] as String));
    if (season.start.isAfter(current.start)) continue;
    final key = dayKey(season.start);
    seasons[key] = season;
    totals[key] = (totals[key] ?? 0) + (v['xp'] as int);
  }
  final keys = seasons.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final k in keys) PassRecord(seasons[k]!, totals[k]!)];
}

/// El actual se muestra siempre; de los anteriores, como mucho tres.
List<PassRecord> shownPasses(Game g, DateTime now) {
  final history = passHistory(g, now);
  final current = history.first;
  final chosen = g.showcase.passes;
  if (chosen == null) {
    return history.take(maxPreviousPasses + 1).toList();
  }
  final byKey = {for (final p in history) p.key: p};
  final out = <PassRecord>[for (final key in chosen) ?byKey[key]];
  if (!out.any((p) => p.key == current.key)) out.insert(0, current);
  var previous = 0;
  return [
    for (final p in out)
      if (p.key == current.key || ++previous <= maxPreviousPasses) p,
  ];
}
