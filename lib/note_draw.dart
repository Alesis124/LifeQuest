import 'package:material_ui/material_ui.dart';
import 'note_data.dart';
import 'i18n.dart';

const colorsInk = [
  Color(0xff303349),
  Color(0xff6353b9),
  Color(0xffbc3549),
  Color(0xff0f7867),
  Color(0xff2966ac),
  Color(0xffce6712),
];

class InkArt extends CustomPainter {
  final List<InkLine> lines;
  InkArt(this.lines);
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..strokeWidth = (size.width / 135).clamp(1.4, 6.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final l in lines) {
      pen.color = colorsInk[l.color];
      final p = l.points;
      Offset at(int i) =>
          Offset(p[i] / 1000 * size.width, p[i + 1] / 1000 * size.height);
      if (p.isEmpty) continue;
      final start = at(0);
      if (p.length == 2) {
        pen.style = PaintingStyle.fill;
        canvas.drawCircle(start, pen.strokeWidth / 2, pen);
        continue;
      }
      final path = Path()..moveTo(start.dx, start.dy);
      for (int i = 2; i < p.length; i += 2) {
        final a = at(i);
        path.lineTo(a.dx, a.dy);
      }
      pen.style = PaintingStyle.stroke;
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(InkArt old) => true;
}

class Sketch extends StatelessWidget {
  final List<InkLine> lines;
  const Sketch(this.lines, {super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: tr('Dibujo', 'Drawing'),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ColoredBox(
        color: const Color(0xfffffaf1),
        child: AspectRatio(
          aspectRatio: 1,
          child: CustomPaint(painter: InkArt(lines)),
        ),
      ),
    ),
  );
}

class DrawScreen extends StatefulWidget {
  final List<InkLine> lines;
  final ValueChanged<List<InkLine>> onChange;
  const DrawScreen(this.lines, {super.key, required this.onChange});
  @override
  State<DrawScreen> createState() => _DrawState();
}

class _DrawState extends State<DrawScreen> {
  late final strokes = [...widget.lines];
  final List<InkLine> future = [];
  int active = 0;
  int? pointer;
  void changed(VoidCallback action) {
    setState(action);
    widget.onChange(strokes);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Dibujo', 'Drawing')),
      actions: [
        IconButton(
          tooltip: tr('Deshacer', 'Undo'),
          onPressed: strokes.isEmpty
              ? null
              : () => changed(() => future.add(strokes.removeLast())),
          icon: const Icon(Icons.undo),
        ),
        IconButton(
          tooltip: tr('Rehacer', 'Redo'),
          onPressed: future.isEmpty
              ? null
              : () => changed(() => strokes.add(future.removeLast())),
          icon: const Icon(Icons.redo),
        ),
      ],
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: LayoutBuilder(
                    builder: (c, box) {
                      void add(Offset p) {
                        final x = (1000 * p.dx / box.maxWidth).round().clamp(
                              0,
                              1000,
                            ),
                            y = (1000 * p.dy / box.maxHeight).round().clamp(
                              0,
                              1000,
                            );
                        final data = strokes.last.points;
                        if (data.length >= 2 &&
                            (data.last - y).abs() +
                                    (data[data.length - 2] - x).abs() <
                                3)
                          return;
                        changed(() => data.addAll([x, y]));
                      }

                      return Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) {
                          if (pointer != null) return;
                          pointer = e.pointer;
                          future.clear();
                          strokes.add(InkLine(active, []));
                          add(e.localPosition);
                        },
                        onPointerMove: (e) {
                          if (pointer == e.pointer && strokes.isNotEmpty)
                            add(e.localPosition);
                        },
                        onPointerUp: (e) {
                          if (pointer == e.pointer) pointer = null;
                        },
                        onPointerCancel: (e) {
                          if (pointer == e.pointer) pointer = null;
                        },
                        child: Sketch(strokes),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (int i = 0; i < colorsInk.length; i++)
                  MergeSemantics(
                    child: Semantics(
                      selected: active == i,
                      child: IconButton(
                        tooltip: [
                          tr('Grafito', 'Graphite'),
                          tr('Violeta', 'Violet'),
                          tr('Rojo', 'Red'),
                          tr('Verde', 'Green'),
                          tr('Azul', 'Blue'),
                          tr('Naranja', 'Orange'),
                        ][i],
                        onPressed: () => setState(() => active = i),
                        icon: CircleAvatar(
                          radius: 15,
                          backgroundColor: colorsInk[i],
                          child: active == i
                              ? const Icon(
                                  Icons.check,
                                  color: Colors.white,
                                  size: 19,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: tr('Borrar dibujo', 'Delete drawing'),
                  onPressed: strokes.isEmpty
                      ? null
                      : () => changed(() {
                          future.addAll(strokes.reversed);
                          strokes.clear();
                        }),
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
