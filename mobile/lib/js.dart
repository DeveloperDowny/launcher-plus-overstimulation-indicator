// The rules were written in JavaScript first, and both apps must log the same numbers and texts.
// These helpers give Dart the same rounding, number text and dates.
typedef Json = Map<String, dynamic>;

const int minMs = 60000, hourMs = 60 * minMs, dayMs = 24 * hourMs;

/// Math.round: halves go up, also below zero.
int jsRound(num x) => (x + 0.5).floor();

/// 5.0 -> 5: whole numbers are integers, as in JSON made by JavaScript (integer database columns need that).
num whole(num x) => x is double && x.isFinite && x == x.truncateToDouble() ? x.toInt() : x;
num round1(num x) => whole(jsRound(x * 10) / 10);
num round2(num x) => whole(jsRound(x * 100) / 100);

/// A number as text: 5, 5.5
String str(num? x) => x == null ? '' : '${whole(x)}';

/// +value || 0
num numOf(Object? v) => v is num ? v : v is String ? num.tryParse(v) ?? 0 : 0;

int parseTs(String s) => DateTime.parse(s).millisecondsSinceEpoch;
String iso(num ms) => DateTime.fromMillisecondsSinceEpoch(ms.truncate(), isUtc: true).toIso8601String();
DateTime local(num ms) => DateTime.fromMillisecondsSinceEpoch(ms.truncate());
String _pad(int n) => '$n'.padLeft(2, '0');
String dateKey(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

/// The day runs 4 AM to 4 AM local time.
String wakeDayOf(num ms) => dateKey(local(ms - 4 * hourMs));

/// 10 PM to 5 AM: likely under-rested, stimulating launches count more.
bool lateNight(num ms) {
  final h = local(ms).hour;
  return h >= 22 || h < 5;
}

extension StableSort<T> on Iterable<T> {
  /// List.sort may reorder equal items; the rules rely on equal items keeping their order.
  List<T> sortedStable(int Function(T a, T b) compare) {
    final items = toList(), order = List.generate(items.length, (i) => i);
    order.sort((i, j) {
      final c = compare(items[i], items[j]);
      return c != 0 ? c : i - j;
    });
    return [for (final i in order) items[i]];
  }
}

extension FirstWhereOrNull<T> on Iterable<T> {
  T? firstOrNullWhere(bool Function(T) test) {
    for (final x in this) {
      if (test(x)) return x;
    }
    return null;
  }
}
