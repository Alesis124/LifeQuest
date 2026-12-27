import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar.dart';
import 'model.dart';
import 'photo_colors.dart';
import 'style.dart';
import 'vector.dart';
import 'i18n.dart';

Color profileRing(BuildContext context, Game game) {
  final chosen = ringColor(game.avatarRing);
  if (chosen != null) return chosen;
  if (game.frame != 'default' && game.claimed.contains(game.frame)) {
    final parts = game.frame.split('|');
    final rank = parts.length == 3 ? int.tryParse(parts[1]) : null;
    if (rank != null && rank >= 0 && rank < rankColors.length) {
      return Color(int.parse(rankColors[rank].replaceFirst('#', '0xff')));
    }
  }
  return context.lq.lilac;
}

class Cosmetics extends StatelessWidget {
  final Game game;
  final SharedPreferences? store;
  final ValueChanged<String> select;
  const Cosmetics({
    super.key,
    required this.game,
    required this.select,
    this.store,
  });

  @override
  Widget build(BuildContext context) {
    final inherited =
        game.frame != 'default' &&
        game.claimed.contains(game.frame) &&
        ringColor(game.avatarRing) == null;
    final ring = profileRing(context, game);
    final choices = <String, (String, Color)>{
      'auto': (tr('Del tema', 'Theme color'), context.lq.lilac),
      ...photoColors,
    };
    final selected = inherited
        ? null
        : choices.containsKey(game.avatarRing)
        ? game.avatarRing
        : 'auto';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ProfilePhoto(localStore: store, radius: 48, frameColor: ring),
        ),
        const SizedBox(height: 10),
        Text(
          inherited
              ? tr('Color de temporada', 'Season color')
              : choices[selected]!.$1,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in choices.entries)
              ChoiceChip(
                key: ValueKey('ring-${entry.key}'),
                avatar: entry.key == 'none'
                    ? const Icon(Icons.block_outlined, size: 18)
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: entry.value.$2,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: const SizedBox.square(dimension: 18),
                      ),
                label: Text(entry.value.$1),
                selected: entry.key == selected,
                onSelected: (_) {
                  if (entry.key != selected) select(entry.key);
                },
              ),
          ],
        ),
      ],
    );
  }
}
