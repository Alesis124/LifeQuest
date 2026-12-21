import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'avatar.dart';
import 'model.dart';
import 'progress.dart';
import 'style.dart';
import 'spark.dart';
import 'vector.dart';

class ProfileSummary extends StatelessWidget {
  final String name, handle, bio;
  final Color frame;
  final SharedPreferences? localStore;
  final Progress career, pass;
  final Season season;
  final int streak, completed;
  final bool lit;
  final VoidCallback onPass;
  final bool editPhoto;
  const ProfileSummary({
    super.key,
    required this.name,
    this.handle = '',
    this.bio = '',
    required this.localStore,
    required this.career,
    required this.pass,
    required this.season,
    required this.frame,
    required this.streak,
    this.lit = true,
    required this.completed,
    required this.onPass,
    this.editPhoto = false,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.lq;
    final rank = rankIndex(pass.level);
    Widget stat(String value, String label, Color color, IconData icon) =>
        Expanded(
          child: Column(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon == Icons.local_fire_department_rounded
                      ? StreakFlame(streak, lit: lit, size: 23)
                      : Icon(icon, size: 17, color: color),
                  const SizedBox(width: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.subtle, fontSize: 12),
              ),
            ],
          ),
        );
    Widget meter(Progress p, String label, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$label ${p.level}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            Text(
              '${p.earned} / ${p.needed} XP',
              style: TextStyle(color: palette.subtle, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(
            begin: MediaQuery.disableAnimationsOf(context) ? p.fraction : 0.0,
            end: p.fraction,
          ),
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 520,
          ),
          curve: Curves.easeOutCubic,
          builder: (ctx, value, _) => LinearProgressIndicator(
            value: value,
            color: color,
            backgroundColor: palette.line,
            minHeight: 7,
            borderRadius: BorderRadius.circular(10),
            semanticsLabel: '$label · ${p.left} XP para subir',
          ),
        ),
      ],
    );
    return Frost(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 19, 17, 8),
              child: Row(
                children: [
                  ProfilePhoto(
                    localStore: localStore,
                    quickEdit: editPhoto,
                    radius: 34,
                    frameColor: frame,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 23,
                            letterSpacing: -.6,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (handle.isNotEmpty)
                          Text(
                            '@$handle',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.lilac,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (bio.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(17, 4, 17, 2),
                child: Text(
                  bio.trim(),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 6, 17, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      stat(
                        '${career.xp}',
                        'XP total',
                        palette.lilac,
                        Icons.bolt_rounded,
                      ),
                      stat(
                        '$streak',
                        'Días en racha',
                        palette.gold,
                        Icons.local_fire_department_rounded,
                      ),
                      stat(
                        '$completed',
                        'Completadas',
                        palette.mint,
                        Icons.task_alt_rounded,
                      ),
                    ],
                  ),
                  const Divider(height: 30),
                  meter(career, 'Nivel total', palette.lilac),
                  const SizedBox(height: 16),
                  meter(pass, 'Nivel de pase', palette.mint),
                  const SizedBox(height: 12),
                  Material(
                    color: palette.bg,
                    borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                      ),
                      onTap: onPass,
                      leading: Crest(
                        rank: rank,
                        season: season.id,
                        year: season.year,
                        size: 42,
                      ),
                      title: Text(
                        ranks[rank],
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      subtitle: Text(
                        '${season.id} · ${pass.xp} XP de temporada',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
