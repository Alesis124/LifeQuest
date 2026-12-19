import 'package:material_ui/material_ui.dart';
import 'model.dart';
import 'vector.dart';

class Cosmetics extends StatelessWidget {
  final Game game;
  final void Function(String) select;
  const Cosmetics({super.key, required this.game, required this.select});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Marcos de colección'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Original'),
            selected: game.frame == 'default',
            onSelected: (_) => select('default'),
          ),
          for (final badge in game.claimed)
            ChoiceChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Crest(
                    rank: int.parse(badge.split('|')[1]),
                    season: badge.split('|')[0],
                    year: badge.split('|')[2],
                    size: 40,
                  ),
                  Text(badge.split('|')[0]),
                ],
              ),
              selected: game.frame == badge,
              onSelected: (_) => select(badge),
            ),
        ],
      ),
    ],
  );
}
