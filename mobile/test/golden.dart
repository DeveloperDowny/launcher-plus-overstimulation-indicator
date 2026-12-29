import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overstimulation_launcher/inventory.dart';
import 'package:overstimulation_launcher/js.dart';

/// The recordings the website's tests replay too (web/tests/golden). Run both: TZ=Asia/Kolkata and TZ=America/New_York.
final Json golden = () {
  final name = Platform.environment['TZ'] == 'America/New_York' ? 'newyork' : 'kolkata';
  return jsonDecode(utf8.decode(gzip.decode(File('../web/tests/golden/$name.json.gz').readAsBytesSync()))) as Json;
}();
final goldenInventory = Inventory(jsonDecode(File('../web/tests/golden/inventory.json').readAsStringSync()));

/// Through JSON and back, so typed lists, records and maps compare as plain data.
dynamic plain(Object? x) => jsonDecode(jsonEncode(x));

/// The first difference between two JSON values, or null. A missing key equals null; numbers must be equal, 5 and 5.0 included.
String? diff(dynamic got, dynamic want, [String at = r'$']) {
  if (got is num && want is num) return got == want ? null : '$at: got $got, want $want';
  if (got is List && want is List) {
    if (got.length != want.length) return '$at: got ${got.length} items, want ${want.length}\n got: ${jsonEncode(got)}\nwant: ${jsonEncode(want)}';
    for (var i = 0; i < got.length; i++) {
      final d = diff(got[i], want[i], '$at[$i]');
      if (d != null) return d;
    }
    return null;
  }
  if (got is Map && want is Map) {
    for (final k in {...got.keys, ...want.keys}) {
      final d = diff(got[k], want[k], '$at.$k');
      if (d != null) return d;
    }
    return null;
  }
  return got == want ? null : '$at: got ${jsonEncode(got)}, want ${jsonEncode(want)}';
}

void sameJson(Object? got, Object? want, String what) {
  final d = diff(plain(got), want);
  if (d != null) fail('$what\n$d');
}
