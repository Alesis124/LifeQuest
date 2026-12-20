/// XP needed to enter a level. The pass is shorter and has a gentler slope.
int thresholdXp(int level, {bool pass = false}) {
  final n = level - 1;
  return n * 200 + (pass ? 1 : 5) * n * (n - 1) ~/ 2;
}

class Progress {
  final int xp, level, earned, needed;
  int get left => needed - earned;
  double get fraction => earned / needed;
  const Progress._(this.xp, this.level, this.earned, this.needed);
  factory Progress(int xp, {bool pass = false}) {
    if (xp < 0) throw RangeError.value(xp);
    int threshold(int l) => thresholdXp(l, pass: pass);
    var lo = 1, hi = 2;
    while (threshold(hi) <= xp) {
      lo = hi;
      hi *= 2;
    }
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (threshold(mid) <= xp) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final base = threshold(lo);
    return Progress._(xp, lo, xp - base, threshold(lo + 1) - base);
  }
}
