import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'style.dart';
import 'i18n.dart';

/// Conversaciones anteriores del asistente. Se guardan solo en este
/// dispositivo, al empezar una nueva.
class AiHistory {
  static const _max = 20, _maxSize = 400000;
  final SharedPreferences prefs;
  final String uid;
  AiHistory(this.prefs, this.uid);
  String get key => 'lifequest-ai-history-$uid';

  List<Map<String, dynamic>> read() {
    try {
      return [
        for (final e in jsonDecode(prefs.getString(key) ?? '[]') as List)
          Map<String, dynamic>.from(e as Map),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> add(List<Map<String, String>> messages, DateTime at) async {
    if (!messages.any((m) => m['role'] == 'Tú')) return;
    final all = read()
      ..insert(0, {'at': at.toIso8601String(), 'messages': messages});
    if (all.length > _max) all.length = _max;
    while (all.length > 1 && jsonEncode(all).length > _maxSize) {
      all.removeLast();
    }
    await prefs.setString(key, jsonEncode(all));
  }

  Future<void> remove(String at) async {
    final all = read()..removeWhere((e) => e['at'] == at);
    await prefs.setString(key, jsonEncode(all));
  }
}

class AiHistoryPage extends StatefulWidget {
  final AiHistory history;
  const AiHistoryPage(this.history, {super.key});
  @override
  State<AiHistoryPage> createState() => _AiHistoryPageState();
}

class _AiHistoryPageState extends State<AiHistoryPage> {
  List<Map> messagesOf(Map entry) =>
      (entry['messages'] as List? ?? const []).whereType<Map>().toList();

  String when(Map entry) {
    final d = DateTime.tryParse('${entry['at']}');
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} · ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> remove(Map entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Borrar del historial', 'Delete from history')),
        content: Text(
          tr(
            'Las tareas que ya creaste se conservan.',
            'Tasks you already created are kept.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Borrar', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.history.remove('${entry['at']}');
    if (mounted) setState(() {});
  }

  void open(Map entry) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (c) => Scaffold(
        appBar: AppBar(title: Text(when(entry))),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final m in messagesOf(entry))
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trData('${m['role']}'),
                        style: TextStyle(
                          color: c.lq.lilac,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText('${m['text']}'),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final entries = widget.history.read();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Historial', 'History'))),
      body: SafeArea(
        child: entries.isEmpty
            ? Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    tr(
                      'Cuando empieces una conversación nueva, la anterior aparecerá aquí.',
                      'When you start a new conversation, the previous one will appear here.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final entry in entries)
                    ListTile(
                      leading: const Icon(Icons.forum_outlined),
                      title: Text(
                        '${messagesOf(entry).where((m) => m['role'] == 'Tú').firstOrNull?['text'] ?? tr('Conversación', 'Conversation')}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(when(entry)),
                      onTap: () => open(entry),
                      trailing: IconButton(
                        tooltip: tr('Borrar', 'Delete'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => remove(entry),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
