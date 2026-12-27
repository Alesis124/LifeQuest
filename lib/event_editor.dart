import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'agenda_picker.dart';
import 'calendar_link.dart';
import 'style.dart';
import 'i18n.dart';

EventData eventFields(
  DateTime date,
  TimeOfDay from,
  TimeOfDay until, {
  required bool all,
  required String title,
  String place = '',
  String details = '',
}) {
  if (title.trim().isEmpty)
    throw FormatException(tr('Escribe un título.', 'Write a title.'));
  DateTime at(TimeOfDay t) {
    final d = DateTime(date.year, date.month, date.day, t.hour, t.minute);
    if (d.day != date.day || d.hour != t.hour || d.minute != t.minute) {
      throw FormatException(
        tr(
          'Esa hora no existe por el cambio horario. Elige otra.',
          'That time does not exist because of the clock change. Choose another.',
        ),
      );
    }
    return d;
  }

  final start = all ? DateTime.utc(date.year, date.month, date.day) : at(from);
  final end = all
      ? DateTime.utc(date.year, date.month, date.day + 1)
      : at(until);
  if (!end.isAfter(start))
    throw FormatException(
      tr(
        'El final debe ser posterior al inicio, en el mismo día.',
        'The end must be after the start, on the same day.',
      ),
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
          title: Text(tr('¿Eliminar este evento?', 'Delete this event?')),
          content: Text(title.text),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('Cancelar', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Eliminar', 'Delete')),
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
          ? tr(
              'Revisa el permiso de calendario y el acceso a la cuenta.',
              'Check the calendar permission and access to the account.',
            )
          : tr(
              'Comprueba el calendario de destino antes de reintentar.',
              'Check the destination calendar before retrying.',
            );
    } catch (_) {
      message = tr(
        'No se ha podido guardar el cambio. Revisa el espacio disponible y el calendario.',
        'Could not save the change. Check the available space and the calendar.',
      );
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
            ? tr('Evento eliminado', 'Event deleted')
            : destination < 0
            ? tr(
                'Evento guardado en este dispositivo',
                'Event saved on this device',
              )
            : tr(
                'Evento añadido al calendario de Google en Android',
                'Event added to Google Calendar on Android',
              ),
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
          title: Text(
            editing
                ? tr('Editar evento', 'Edit event')
                : tr('Nuevo evento', 'New event'),
          ),
          actions: [
            if (editing)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: tr('Eliminar evento', 'Delete event'),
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
                      decoration: InputDecoration(
                        labelText: tr('Título del evento', 'Event title'),
                        hintText: tr(
                          'Por ejemplo, reunión de equipo',
                          'For example, team meeting',
                        ),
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
                        decoration: InputDecoration(
                          labelText: tr('Guardar en', 'Save in'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: -1,
                            child: Text(tr('Este dispositivo', 'This device')),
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
                          Expanded(
                            child: Text(
                              tr('Este dispositivo', 'This device'),
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 16),
                      child: Text(
                        destination >= 0
                            ? tr(
                                'Se añadirá a Google Calendar mediante la sincronización de Android.',
                                'It will be added to Google Calendar through Android sync.',
                              )
                            : editing
                            ? tr(
                                'Este evento solo está en LifeQuest.',
                                'This event is only in LifeQuest.',
                              )
                            : widget.destinations.isEmpty
                            ? tr(
                                'Para guardar en Google, conecta un calendario con permiso de escritura en Agenda.',
                                'To save in Google, connect a calendar with write permission in Calendar.',
                              )
                            : tr(
                                'Solo se guardará en LifeQuest. Para sincronizar, elige tu calendario de Google.',
                                'It will only be saved in LifeQuest. To sync, choose your Google calendar.',
                              ),
                        style: TextStyle(
                          color: context.lq.subtle,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(
                        tr(
                          '${pretty(day)} de ${day.year}',
                          '${pretty(day)}, ${day.year}',
                        ),
                      ),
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
                      title: Text(tr('Todo el día', 'All day')),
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
                            child: Text(
                              tr(
                                'Inicio · ${fmt(start)}',
                                'Start · ${fmt(start)}',
                              ),
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () => changeTime(false),
                            child: Text(
                              tr('Fin · ${fmt(end)}', 'End · ${fmt(end)}'),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        tr('Lugar y descripción', 'Place and description'),
                      ),
                      initiallyExpanded:
                          place.text.isNotEmpty || details.text.isNotEmpty,
                      children: [
                        const SizedBox(height: 8),
                        TextField(
                          controller: place,
                          maxLength: 200,
                          decoration: InputDecoration(
                            labelText: tr('Lugar', 'Place'),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: details,
                          maxLength: 1500,
                          minLines: 2,
                          maxLines: 5,
                          decoration: InputDecoration(
                            labelText: tr('Descripción', 'Description'),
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
                            ? tr('Guardando…', 'Saving…')
                            : destination >= 0
                            ? tr(
                                'Añadir a Google Calendar',
                                'Add to Google Calendar',
                              )
                            : tr(
                                'Guardar en el dispositivo',
                                'Save on the device',
                              ),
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
