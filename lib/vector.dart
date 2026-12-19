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
String shieldSvg(int rank, String season, String year) {
  final c = rankColors[rank];
  return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 135"><path d="M60 4L106 28V79L60 112L14 79V28Z" fill="$c" fill-opacity=".15" stroke="$c" stroke-width="2"/><path d="M60 13L96 33V74L60 101L24 74V33Z" fill="none" stroke="$c" stroke-opacity=".5"/><path d="M60 24L69 43L90 46L75 61L79 82L60 72L41 82L45 61L30 46L51 43Z" fill="$c"/><rect x="27" y="87" width="66" height="22" rx="5" fill="#181a27" stroke="$c"/><path d="M40 118H80" stroke="$c" stroke-width="2"/></svg>''';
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
    this.size = 100,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size * 1.14,
    child: Stack(
      alignment: Alignment.center,
      children: [
        SvgPicture.string(
          shieldSvg(rank, season, year),
          width: size,
          height: size * 1.12,
        ),
        Positioned(
          top: size * .75,
          child: Text(
            season,
            style: TextStyle(
              fontSize: size * .105,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          child: Text(year, style: TextStyle(fontSize: size * .10)),
        ),
      ],
    ),
  );
}

String fireSvg(bool active) =>
    '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 120"><defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#f34d42"/><stop offset="1" stop-color="#ffb650"/></linearGradient></defs><path d="M52 3C58 33 88 43 90 76C91 100 73 115 50 115C24 115 9 99 10 76C12 54 28 44 31 25C35 49 48 43 52 3Z" fill="${active ? 'url(#f)' : '#484b59'}"/><path d="M51 58C58 78 71 83 66 99C61 113 40 115 35 100C30 87 45 77 51 58Z" fill="${active ? '#ffe9ae' : '#656877'}"/></svg>''';
