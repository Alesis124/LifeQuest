/// Piezas de accesibilidad para quien usa la app con TalkBack.
library;

import 'package:material_ui/material_ui.dart';

import 'i18n.dart';

/// Título de sección: con TalkBack se puede saltar de uno a otro.
class Heading extends StatelessWidget {
  final Widget child;
  const Heading(this.child, {super.key});
  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, container: true, child: child);
}

/// Mensajes que aparecen solos (errores y avisos): se leen al aparecer.
class Announce extends StatelessWidget {
  final Widget child;
  const Announce(this.child, {super.key});
  @override
  Widget build(BuildContext context) =>
      Semantics(liveRegion: true, container: true, child: child);
}

/// Barra de espera que no se queda muda.
class LoadingBar extends StatelessWidget {
  final double? minHeight;
  final Color? color;
  const LoadingBar({super.key, this.minHeight, this.color});
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    container: true,
    label: tr('Cargando', 'Loading'),
    child: ExcludeSemantics(
      child: LinearProgressIndicator(minHeight: minHeight, color: color),
    ),
  );
}

/// Rueda de espera que no se queda muda.
class LoadingCircle extends StatelessWidget {
  const LoadingCircle({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    container: true,
    label: tr('Cargando', 'Loading'),
    child: const ExcludeSemantics(child: CircularProgressIndicator()),
  );
}
