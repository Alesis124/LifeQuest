import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'agenda_picker.dart';
import 'calendar_link.dart';
import 'style.dart';

EventData eventFields(
  DateTime date,
  TimeOfDay from,
  TimeOfDay until, {
  required bool all,
  required String title,
  String place = '',
  String details = '',
}) {
  if (title.trim().isEmpty) throw const FormatException('Escribe un título.');
  DateTime at(TimeOfDay t) {
    final d = DateTime(date.year, date.month, date.day, t.hour, t.minute);
    if (d.day != date.day || d.hour != t.hour || d.minute != t.minute) {
      throw const FormatException(
        'Esa hora no existe por el cambio horario. Elige otra.',
      );
    }
    return d;
  }

  final start = all ? DateTime.utc(date.year, date.month, date.day) : at(from);
  final end = all
      ? DateTime.utc(date.year, date.month, date.day + 1)
      : at(until);
  if (!end.isAfter(start))
    throw const FormatException(
      'El final debe ser posterior al inicio, en el mismo día.',
    );
  return {
    'title': title.trim(),
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'all': all,
    if (place.trim().isNotEmpty) 'location': place.trim(),
    if (details.trim().isNotEmpty) 'description': details.trim(),
  };
}

class EventEditor extends StatefulWidget {
  final DateTime day;
  final List<String> destinations;
  final Map? existing;
  final Future<String?> Function(int, EventData) save;
  final Future<void> Function()? remove;
  const EventEditor({
    super.key,
    required this.day,
    required this.destinations,
    required this.save,
    this.existing,
    this.remove,
  });
  @override
  State<EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<EventEditor> {
  late DateTime day = widget.day;
  late final title = TextEditingController(text: widget.existing?['title']),
      place = TextEditingController(text: widget.existing?['location']),
      details = TextEditingController(text: widget.existing?['description']);
  late bool all = widget.existing?['all'] == true;
  TimeOfDay start = const TimeOfDay(hour: 9, minute: 0),
      end = const TimeOfDay(hour: 10, minute: 0);
  int destination = -1;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null && !all) {
      start = TimeOfDay.fromDateTime(eventDate(e));
      end = TimeOfDay.fromDateTime(
        DateTime.fromMillisecondsSinceEpoch(e['end']),
      );
    }
  }

  @override
  void dispose() {
    title.dispose();
    place.dispose();
    details.dispose();
    super.dispose();
  }

  Future<void> commit({bool remove = false}) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    if (remove) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Eliminar este evento?'),
          content: Text(title.text),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Eliminar'),
            ),
          ],
        ),
      );
      if (!mounted || yes != true) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    String? message;
    try {
      if (remove) {
        await widget.remove!();
      } else {
        final data = eventFields(
          day,
          start,
          end,
          all: all,
          title: title.text,
          place: place.text,
          details: details.text,
        );
        message = await widget.save(destination, data);
      }
    } on FormatException catch (e) {
      message = e.message;
    } on PlatformException catch (e) {
      message = e.code == 'permission'
          ? 'Revisa el permiso de calendario y el acceso a la cuenta.'
          : 'Comprueba el calendario de destino antes de reintentar.';
    } catch (_) {
      message =
          'No se ha podido guardar el cambio. Revisa el espacio disponible y el calendario.';
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      error = message;
    });
    if (message == null)
      Navigator.of(context).pop((
        remove ? widget.day : day,
        remove
            ? 'Evento eliminado'
            : destination < 0
            ? 'Evento guardado en este dispositivo'
            : 'Evento añadido al calendario de Google en Android',
      ));
  }

  Future<void> changeTime(bool first) async {
    FocusScope.of(context).unfocus();
    final selected = await showTimePicker(
      context: context,
      initialTime: first ? start : end,
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (first) {
        start = selected;
        end = selected.hour == 23
            ? const TimeOfDay(hour: 23, minute: 59)
            : TimeOfDay(hour: selected.hour + 1, minute: selected.minute);
      } else {
        end = selected;
      }
      error = null;
    });
  }

  String fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? 'Editar evento' : 'Nuevo evento'),
          actions: [
            if (editing)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Eliminar evento',
                onPressed: busy ? null : () => commit(remove: true),
              ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: AbsorbPointer(
                absorbing: busy,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    TextField(
                      controller: title,
                      maxLength: 150,
                      textInputAction: TextInputAction.done,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Título del evento',
                        hintText: 'Por ejemplo, reunión de equipo',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (!editing && widget.destinations.isNotEmpty)
                      DropdownButtonFormField<int>(
                        key: const ValueKey('event-calendar'),
                        initialValue: destination,
                        isExpanded: true,
                        itemHeight: null,
                        decoration: const InputDecoration(
                          labelText: 'Guardar en',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: -1,
                            child: Text('Este dispositivo'),
                          ),
                          for (final (i, name) in widget.destinations.indexed)
                            DropdownMenuItem(
                              value: i,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Text(name),
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          destination = v ?? -1;
                          error = null;
                        }),
                      )
                    else
                      Row(
                        children: [
                          Icon(
                            Icons.phone_android_rounded,
                            color: context.lq.mint,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Este dispositivo',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 16),
                      child: Text(
                        destination >= 0
                            ? 'Se añadirá a Google Calendar mediante la sincronización de Android.'
                            : editing
                            ? 'Este evento solo está en LifeQuest.'
                            : widget.destinations.isEmpty
                            ? 'Para guardar en Google, conecta un calendario con permiso de escritura en Agenda.'
                            : 'Solo se guardará en LifeQuest. Para sincronizar, elige tu calendario de Google.',
                        style: TextStyle(
                          color: context.lq.subtle,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text('${pretty(day)} de ${day.year}'),
                      onPressed: () async {
                        FocusScope.of(context).unfocus();
                        final d = await chooseQuestDate(context, day);
                        if (mounted && d != null)
                          setState(() {
                            day = d;
                            error = null;
                          });
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Todo el día'),
                      value: all,
                      onChanged: (v) => setState(() {
                        all = v;
                        error = null;
                      }),
                    ),
                    if (!all)
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          OutlinedButton(
                            onPressed: () => changeTime(true),
                            child: Text('Inicio · ${fmt(start)}'),
                          ),
                          OutlinedButton(
                            onPressed: () => changeTime(false),
                            child: Text('Fin · ${fmt(end)}'),
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Lugar y descripción'),
                      initiallyExpanded:
                          place.text.isNotEmpty || details.text.isNotEmpty,
                      children: [
                        const SizedBox(height: 8),
                        TextField(
                          controller: place,
                          maxLength: 200,
                          decoration: const InputDecoration(
                            labelText: 'Lugar',
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: details,
                          maxLength: 1500,
                          minLines: 2,
                          maxLines: 5,
                          decoration: const InputDecoration(
                            labelText: 'Descripción',
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (error != null)
                      Semantics(
                        liveRegion: true,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ),
                    FilledButton.icon(
                      onPressed: busy ? null : () => commit(),
                      icon: const Icon(Icons.check),
                      label: Text(
                        busy
                            ? 'Guardando…'
                            : destination >= 0
                            ? 'Añadir a Google Calendar'
                            : 'Guardar en el dispositivo',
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
