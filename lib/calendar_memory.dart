import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'calendar_link.dart';
import 'phone.dart';

/// Qué calendarios elegiste se guarda también en tu servidor, para que sigan
/// puestos si borras la app y la vuelves a instalar.
typedef Server =
    Future<dynamic> Function(String path, {String method, Object? body});

Future<dynamic> _server(String path, {String method = 'GET', Object? body}) =>
    api(path, method: method, body: body);

String selectionKey(String space) => 'google-device-v1-$space';
String birthdaysKey(String space) => 'birthdays-$space';
String _linksKey(String space, Object? id, Object? account) =>
    jsonEncode([selectionKey(space), id, account]);

List<Map> selectedCalendars(SharedPreferences prefs, String space) {
  try {
    final raw = prefs.getString(selectionKey(space));
    if (raw == null) return [];
    final saved = jsonDecode(raw);
    return saved is List ? List<Map>.from(saved) : [saved as Map];
  } catch (_) {
    return [];
  }
}

Map<String, dynamic> calendarSettings(SharedPreferences prefs, String space) =>
    {
      'birthdays': prefs.getBool(birthdaysKey(space)) ?? true,
      'calendars': [
        for (final c in selectedCalendars(prefs, space))
          {
            'id': c['id'],
            'account': c['account'],
            'label': c['label'],
            'links': _decode(
              prefs.getString(_linksKey(space, c['id'], c['account'])),
            ),
          },
      ],
    };

Map _decode(String? raw) {
  try {
    return raw == null ? {} : jsonDecode(raw) as Map;
  } catch (_) {
    return {};
  }
}

Future<void>? _sending;
bool _again = false;

/// Sube la selección actual. El modo sin cuenta no sube nada.
Future<void> rememberCalendars(
  SharedPreferences prefs,
  String space, {
  Server server = _server,
}) {
  if (space.startsWith('offline:')) return Future.value();
  if (_sending != null) {
    _again = true;
    return _sending!;
  }
  // En una microtarea, para que `_sending` quede puesto antes de terminar.
  return _sending = Future.microtask(() async {
    try {
      do {
        _again = false;
        await server(
          '/settings',
          method: 'PUT',
          body: {'settings': calendarSettings(prefs, space)},
        );
        await prefs.setBool('lq-remembered-$space', true);
      } while (_again);
    } catch (_) {
      // Sin conexión o servidor antiguo: se reintenta en el próximo cambio.
    } finally {
      _sending = null;
    }
  });
}

/// Recupera la selección tras reinstalar. Devuelve `true` si ha puesto algo.
Future<bool> restoreCalendars(
  SharedPreferences prefs,
  String space, {
  Server server = _server,
}) async {
  if (!androidPhone || space.startsWith('offline:')) return false;
  if (prefs.containsKey(selectionKey(space))) {
    // Quien ya tenía calendarios antes de esta versión los sube una vez.
    if (prefs.getBool('lq-remembered-$space') != true) {
      await rememberCalendars(prefs, space, server: server);
    }
    return false;
  }
  if (prefs.getBool('lq-remembered-$space') == true) return false;
  try {
    final answer = await server('/settings');
    final settings = answer['settings'] as Map;
    if (settings['birthdays'] is bool &&
        prefs.getBool(birthdaysKey(space)) == null) {
      await prefs.setBool(birthdaysKey(space), settings['birthdays']);
    }
    final saved = List<Map>.from(settings['calendars'] as List? ?? []);
    if (saved.isEmpty) return false;
    if (await phone.invokeMethod<bool>('permission', 'calendar') != true) {
      return false;
    }
    final rows = List<Map>.from(
      await phone.invokeListMethod('calendars') ?? [],
    );
    final choice = <Map>[];
    for (final old in saved) {
      // El número del calendario puede ser otro en un teléfono nuevo.
      final same = rows
          .where(
            (r) => r['account'] == old['account'] && r['label'] == old['label'],
          )
          .toList();
      final row =
          same.where((r) => r['id'] == old['id']).firstOrNull ??
          same.firstOrNull;
      if (row == null) continue;
      choice.add(row);
      final links = await _verified(row, old);
      if (links.isNotEmpty) {
        await prefs.setString(
          _linksKey(space, row['id'], row['account']),
          jsonEncode(links),
        );
      }
    }
    if (choice.isEmpty) return false;
    await prefs.setString(selectionKey(space), jsonEncode(choice));
    await prefs.setBool('lq-remembered-$space', true);
    return true;
  } catch (e) {
    debugPrint('Calendar settings unavailable: ${e.runtimeType}');
    return false;
  }
}

/// Solo vuelve un vínculo si el evento sigue siendo exactamente el mismo: en
/// otro teléfono los números de evento no coinciden.
Future<Map> _verified(Map row, Map old) async {
  final out = {};
  final links = old['links'] is Map ? old['links'] as Map : {};
  for (final entry in links.entries) {
    final link = entry.value;
    if (link is! Map) continue;
    try {
      final remote = await phone.invokeMapMethod('event', {
        'calendar': row['id'],
        'account': row['account'],
        'id': link['event'],
      });
      if (remote == null) continue;
      if (link['copy'] == true
          ? row['id'] == old['id']
          : link['remote'] == eventStamp(remote)) {
        out[entry.key] = link;
      }
    } on PlatformException {
      continue;
    }
  }
  return out;
}
