import 'model.dart' show ranks;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

const rankColors = [
  '#c58e68',
  '#b9c9df',
  '#e7c171',
  '#83cdbb',
  '#91b9f4',
  '#b49cf1',
  '#e6a1cb',
  '#f2a186',
  '#f5d485',
];
const _depth = [
  '#7a3a22',
  '#445477',
  '#98550f',
  '#12695e',
  '#2349a5',
  '#5431a7',
  '#922360',
  '#a63121',
  '#a6610b',
];
const _centers = [
  'M60 14 A40 40 0 1 1 59.99 14 Z',
  'M60 8 L100 31 V77 L60 100 L20 77 V31 Z',
  'M60 7 L101 23 L96 70 Q91 90 60 105 Q29 90 24 70 L19 23 Z',
  'M60 9 L91 30 L88 71 L60 103 L32 71 L29 30 Z',
  'M60 6 L94 44 L60 105 L26 44 Z',
  'M60 24 L91 34 L83 78 L60 103 L37 78 L29 34 Z',
  'M60 18 L93 39 L84 81 L60 106 L36 81 L27 39 Z',
  'M60 24 L83 31 L93 53 L77 91 L60 105 L43 91 L27 53 L37 31 Z',
  'M60 20 L96 42 L86 82 L60 106 L34 82 L24 42 Z',
];
const _sigils = [
  'M37 57 L60 34 L83 57 V72 L60 51 L37 72 Z',
  'M36 51 L60 29 L84 51 V61 L60 42 L36 61 Z M39 69 L60 51 L81 69 L74 77 L60 65 L46 77 Z',
  'M35 37 L50 49 L60 29 L70 49 L85 37 L78 66 H42 Z M44 71 H76 L73 78 H47 Z',
  'M60 29 L78 49 L60 80 L42 49 Z M60 43 L53 51 L60 64 L67 51 Z',
  'M60 24 L78 46 L60 81 L42 46 Z',
  'M60 41 L75 54 L66 66 L60 85 L54 66 L45 54 Z',
  'M60 35 L69 51 L81 43 L77 65 L66 71 L60 86 L54 71 L43 65 L39 43 L51 51 Z',
  'M53 81 Q32 66 49 47 Q48 59 55 60 Q65 53 60 34 Q91 58 67 81 Q71 68 61 62 Q51 70 53 81 Z',
  'M60 34 L67 51 L83 56 L69 66 L73 82 L60 73 L47 82 L51 66 L37 56 L53 51 Z',
];

String shieldSvg(int rank, String season, String year) {
  final c = rankColors[rank],
      shadow = _depth[rank],
      plate = _centers[rank],
      glyph = _sigils[rank];
  final sides = StringBuffer();
  if (rank >= 3) {
    for (final transform in [
      'translate(0 0)',
      'translate(120 0) scale(-1 1)',
    ]) {
      sides.write(
        '<g transform="$transform" fill="url(#metal)" stroke="#242135" stroke-width="1.5" stroke-linejoin="round">',
      );
      if (rank == 3) {
        sides.write(
          '<path d="M37 41 L5 32 L13 51 L35 62 Z M38 66 L12 55 L21 72 L43 82 Z"/>',
        );
      } else if (rank == 4) {
        sides.write(
          '<path d="M39 32 L7 21 L13 44 L37 54 Z M34 58 L14 49 L19 68 L48 87 Z"/>',
        );
      } else {
        sides.write(
          '<path d="M39 39 Q21 38 3 19 Q1 47 35 58 Z M37 61 Q20 57 6 46 Q10 67 39 76 Z M40 79 L16 68 Q21 83 48 94 Z"/>',
        );
        if (rank >= 6)
          sides.write(
            '<path d="M34 36 Q13 22 17 7 L44 31 Z M40 91 Q27 89 21 86 L35 100 L55 105 Z"/>',
          );
        if (rank >= 7)
          sides.write(
            '<path d="M10 65 L4 77 L10 86 L16 77 Z M24 19 L28 5 L35 16 L31 23 Z" fill="#ffda91"/>',
          );
      }
      sides.write('</g>');
    }
  }
  final crown = rank < 5
      ? ''
      : '''<path d="M35 14 L49 22 L60 4 L71 22 L85 14 L79 34 L60 29 L41 34 Z" fill="url(#metal)" stroke="#221939" stroke-width="1.4"/>
    <path d="M60 12 L65 21 L60 26 L55 21 Z" fill="$shadow"/>''';
  final facets = rank != 4
      ? ''
      : '''<path d="M42 46 H78 L60 81 Z" fill="$shadow" fill-opacity=".72"/>
    <path d="M60 24 L68 46 L60 81 L52 46 Z" fill="#eafbff" fill-opacity=".8"/>''';
  final halo = rank == 8
      ? '''<ellipse cx="60" cy="52" rx="50" ry="47" fill="none" stroke="$c" stroke-width="2.6"/>
    <path d="M9 35 L1 50 L10 54 L18 44 Z M111 35 L119 50 L110 54 L102 44 Z" fill="#fff3ac"/>'''
      : '';
  return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 112">
    <defs><linearGradient id="metal" x1="0" y1="0" x2=".28" y2="1">
      <stop stop-color="#fff5dd"/><stop offset=".34" stop-color="$c"/>
      <stop offset=".67" stop-color="$shadow"/><stop offset="1" stop-color="$c"/>
    </linearGradient><linearGradient id="face" x1="0" y1="0" x2="0" y2="1">
      <stop stop-color="$shadow"/><stop offset="1" stop-color="#121126"/>
    </linearGradient></defs>
    $halo$sides
    <path d="$plate" stroke="#26233c" stroke-width="2.5" stroke-linejoin="round" fill="url(#metal)"/>
    <path d="$plate" transform="translate(60 55) scale(.8) translate(-60 -55)" fill="url(#face)" stroke="$c" stroke-width="2"/>
    <path d="$glyph" fill-rule="evenodd" fill="url(#metal)" stroke="$c" stroke-linejoin="round" stroke-width="1.2"/>
    $facets$crown
    </svg>''';
}

class Crest extends StatelessWidget {
  final int rank;
  final String season, year;
  final double size;
  const Crest({
    super.key,
    required this.rank,
    required this.season,
    required this.year,
    this.size = 112,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: ranks[rank] + ' · $season · $year',
    child: ExcludeSemantics(
      child: SizedBox(
        width: size,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.string(
              shieldSvg(rank, season, year),
              width: size,
              height: size * 112 / 120,
            ),
            if (size >= 90)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$season · $year',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

String fireSvg(bool active) =>
    '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 120"><defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#f34d42"/><stop offset="1" stop-color="#ffb650"/></linearGradient></defs><path d="M52 3C58 33 88 43 90 76C91 100 73 115 50 115C24 115 9 99 10 76C12 54 28 44 31 25C35 49 48 43 52 3Z" fill="${active ? 'url(#f)' : '#484b59'}"/><path d="M51 58C58 78 71 83 66 99C61 113 40 115 35 100C30 87 45 77 51 58Z" fill="${active ? '#ffe9ae' : '#656877'}"/></svg>''';
