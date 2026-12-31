// The Dart report must compute exactly what the website's does.
import 'package:flutter_test/flutter_test.dart';
import 'package:overstimulation_launcher/js.dart';
import 'package:overstimulation_launcher/report.dart';

import 'golden.dart';

void main() {
  List<Json> byTime(List rows) => rows.cast<Json>().sortedStable((a, b) {
        final c = parseTs(a['ts']).compareTo(parseTs(b['ts']));
        return c != 0 ? c : (a['id'] as int) - (b['id'] as int);
      });
  for (final Json g in golden['reports']) {
    test(g['scenario'], () {
      final rows = byTime((golden['scenarios'] as List).firstWhere((s) => s['name'] == g['scenario'])['rows']);
      final rep = Report('tester09', goldenInventory, rows, () => g['now']);
      expect(rep.days.keys.toList(), [for (final d in g['days']) d['day']]);
      for (final Json d in g['days']) {
        final a = rep.analysisFor(d['day']);
        sameJson(a, d['analysis'], '${d['day']}: analysis');
        sameJson(rep.quad2Of(a), d['quad2'], '${d['day']}: quad 2');
        sameJson(rep.takeaways(a), d['takeaways'], '${d['day']}: takeaways');
      }
      final dirty = Report('tester09', goldenInventory, byTime([...rows, ...g['dirtyExtra']]), () => g['now']);
      for (final e in (g['dirtyProblems'] as Json).entries) {
        sameJson(dirty.analysisFor(e.key)['problems'], e.value, '${e.key}: problems');
      }
    });
  }
}
