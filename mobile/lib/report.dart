// The day report's analysis: rows of one tester in, plain JSON maps out (an analysis is saved as it is).
// The same rules as web/lib/report.ts, in the same order: change both, then run both tests. Comparing days is only on the website.
import 'dart:math' as math;

import 'inventory.dart';
import 'js.dart';

typedef Point = (num, num); // ms, level

const analysisVersion = '4';
const bandNames = ['calm', 'steady', 'loaded', 'frayed'];
String bandOf(num l) => l <= 25 ? 'calm' : l <= 50 ? 'steady' : l <= 75 ? 'loaded' : 'frayed';

class Dimension {
  final String key, name, what;
  final bool Function(Json) test;
  final int need;
  final bool Function(Json)? alsoDoneBy;
  const Dimension(this.key, this.name, this.what, this.test, this.need, [this.alsoDoneBy]);
}

final dimensions = [
  Dimension('mental', 'Mental', '7 Habits logged', (o) => o['app'] == '7-habits', 1),
  Dimension('physical', 'Physical', 'Surya namaskar or Pickleball logged, or Roulette physical care done',
    (o) => o['app'] == 'surya namaskar' || o['app'] == 'pickleball' || (o['app'] == 'roulette' && o['activity'] == 'roulette_physical_care'), 1),
  Dimension('spiritual', 'Spiritual', 'Bhagwat Gita launched', (o) => o['app'] == 'gita a day', 1),
  Dimension('social', 'Social', 'WhatsApp trusted mode more than 10 times, or a trusted call or video call',
    (o) => o['app'] == 'whatsapp' && o['activity'] == 'trusted_msg', 11, (o) => o['app'] == 'whatsapp' && (o['activity'] == 'trusted_call' || o['activity'] == 'trusted_vc')),
  Dimension('water', 'Water', 'Drink water logged more than 12 times', (o) => o['app'] == 'drink water', 13),
];
const _rests = ['auto_break', 'break_end', 'wake'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

// ---------- small helpers ----------
int dayStartOf(String key) {
  final [y, m, d] = key.split('-').map(int.parse).toList();
  return DateTime(y, m, d, 4).millisecondsSinceEpoch;
}

String fmtT(num ms) { // always 12-hour with AM/PM
  final d = local(ms), h = d.hour % 12;
  return '${h == 0 ? 12 : h}:${'${d.minute}'.padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String fmtHour(num ms) {
  final d = local(ms), h = d.hour % 12;
  return '${h == 0 ? 12 : h} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String fmtDay(String key) {
  final d = local(dayStartOf(key));
  return '${_days[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
}

String weekdayLetter(String key) => _days[local(dayStartOf(key)).weekday - 1][0];
String fmtMin(num? m) => m == null ? '–' : m < 60 ? '${jsRound(m)} min' : '${(m / 60).floor()} h ${jsRound(m % 60)} min';
num sum<T>(Iterable<T> a, num? Function(T) f) => a.fold<num>(0, (s, x) => s + (f(x) ?? 0));
String signed(num x, [int d = 1]) => (x > 0 ? '+' : x < 0 ? '−' : '') + str((d > 0 ? round1(x) : jsRound(x)).abs());
List<Json> rowsOf(Object? v) => (v as List).cast<Json>();
String _s(num n) => n > 1 ? 's' : '';

num? levelAt(List<Point> curve, num t) {
  if (curve.isEmpty || t < curve.first.$1 || t > curve.last.$1) return null;
  var lo = 0, hi = curve.length - 1;
  while (hi - lo > 1) {
    final m = (lo + hi) >> 1;
    if (curve[m].$1 <= t) {
      lo = m;
    } else {
      hi = m;
    }
  }
  final (t0, v0) = curve[lo];
  final (t1, v1) = curve[hi];
  return t1 == t0 ? v1 : v0 + ((v1 - v0) * (t - t0)) / (t1 - t0);
}

/// The level curve of an analysis, which JSON keeps as [[ms, level], ...].
List<Point> curveOf(Json a) => [for (final p in a['curve'] as List) (p[0] as num, p[1] as num)];

class Report {
  final String user;
  final Inventory? inv;
  final int Function() clock;
  final Map<String, List<Json>> days = {};
  final Map<String, Json> _analyzed = {};

  /// rows: oldest first.
  Report(this.user, this.inv, List<Json> rows, this.clock) {
    for (final r in rows) {
      final t = parseTs(r['ts']);
      (days[wakeDayOf(t)] ??= []).add({...r, 't': t});
    }
  }

  bool isApp(Object? app) => (inv?.apps[app]?.url ?? '').isNotEmpty;

  ({String mode, String label}) _modeOf(String? app, String? activity) {
    final a = inv?.apps[app], act = inv?.activities[activity];
    final label = act?.label ?? activity ?? '';
    if (a == null || a.defaultMode == activity) return (mode: 'default', label: label);
    return (mode: act?.modes.firstOrNull ?? activity ?? '', label: label);
  }

  bool _isQuad2(Object? app, Object? activity) {
    if (activity is String && activity.startsWith('quad2_')) return true;
    final d = app is String ? inv?.quad2Default(app) : null;
    return d == '*' || (d is List && d.contains(activity));
  }

  Json quad2Of(Json a) {
    final ss = [for (final s in rowsOf(a['sessions'])) if (_isQuad2(s['app'], s['activity'])) s], by = <String, Json>{};
    for (final s in ss) {
      final x = by.putIfAbsent(s['app'], () => {'app': s['app'], 'measured': 0, 'assumed': 0, 'n': 0});
      final k = s['endedBy'] == 'default' ? 'assumed' : 'measured';
      x[k] += s['minutes'];
      x['n']++;
    }
    final apps = by.values.sortedStable((p, q) => ((q['measured'] + q['assumed']) as num).compareTo(p['measured'] + p['assumed']));
    return {'launches': rowsOf(a['launches']).where((o) => _isQuad2(o['app'], o['activity'])).length, 'sessions': ss.length,
      'measured': round1(sum(apps, (x) => x['measured'])), 'assumed': round1(sum(apps, (x) => x['assumed'])), 'apps': apps};
  }

  List<Json> dimsOf(List<Json> opens) => [
        for (final d in dimensions)
          () {
            final n = opens.where(d.test).length, calls = d.alsoDoneBy == null ? 0 : opens.where(d.alsoDoneBy!).length;
            return {'key': d.key, 'name': d.name, 'what': d.what, 'count': n, 'need': d.need, 'calls': calls, 'done': n >= d.need || calls > 0};
          }()
      ];

  Json analysisFor(String day) => _analyzed[day] ??= analyze(days[day] ?? [], day);

  static num _startOf(Json r) =>
      (r['session_key'] ?? '') != '' ? numOf((r['session_key'] as String).split('|')[0]) : r['t'] - numOf(r['session_minutes']) * minMs;

  ({List<Json> rows, List<Json> identical, List<Json> dupSessions}) _dedupe(List<Json> rows) {
    // 1. identical rows posted twice
    final seen = <String>{}, out = <Json>[], identical = <Json>[];
    for (final r in rows) {
      final k = ['event', 'ts', 'app', 'activity', 'nudge_id', 'session_key', 'tag', 'felt'].map((f) => r[f] ?? '').join('|');
      (seen.add(k) ? out : identical).add(r);
    }
    // 2. the same session closed twice, with keys a few ms apart: keep the first close
    final kept = <Json>[], dup = <Json>[];
    for (final r in out) {
      final twin = r['event'] == 'session_end' &&
          kept.any((k) => k['event'] == 'session_end' && k['app'] == r['app'] && (_startOf(k) - _startOf(r)).abs() <= 2000);
      (twin ? dup : kept).add(r);
    }
    return (rows: kept, identical: identical, dupSessions: dup);
  }

  /// Level over time: a step at each event; rests are a slope, since the level came down over the rest.
  static List<Point> _buildCurve(List<Json> rows) {
    final pts = <Point>[];
    for (final r in rows) {
      if (r['level_after'] == null) continue;
      if (!_rests.contains(r['event']) && r['level_before'] != null) pts.add((r['t'], r['level_before']));
      pts.add((r['t'], r['level_after']));
    }
    return [for (var i = 0; i < pts.length; i++) if (i == 0 || pts[i] != pts[i - 1]) pts[i]];
  }

  Json analyze(List<Json> dayRows, String day) {
    final start = dayStartOf(day), end = start + dayMs;
    final d = _dedupe(dayRows), rows = d.rows;
    List<Json> ev(String n) => [for (final r in rows) if (r['event'] == n) r];
    final opens = <Json>[
      for (final r in ev('open'))
        () {
          final m = _modeOf(r['app'], r['activity']);
          return <String, dynamic>{'t': r['t'], 'app': r['app'], 'activity': r['activity'], 'label': m.label, 'mode': m.mode, 'weight': r['weight'] ?? 0,
            'points': numOf(r['points_added']), 'before': r['level_before'], 'after': r['level_after'], 'band': r['band_after'],
            'sw': numOf(r['switch_penalty']), 'ck': numOf(r['check_penalty'])};
        }()
    ];
    final counted = [for (final o in opens) if (o['app'] != 'back to work') o]; // "Back to work" is a marker, not a launch
    final sessions = <Json>[
      for (final r in ev('session_end'))
        {'start': _startOf(r), 'end': _startOf(r) + numOf(r['session_minutes']) * minMs, 'app': r['app'], 'activity': r['activity'],
          'minutes': numOf(r['session_minutes']), 'endedBy': r['ended_by'], 'weight': r['weight'] ?? 0, 'refund': numOf(r['glance_refund']),
          'levelStart': r['level_before'], 'levelEnd': r['level_after'], 'points': numOf(r['points_added']), 'workBuildup': numOf(r['work_buildup']),
          'workStretch': numOf(r['work_stretch_min'])}
    ];
    // "time in apps" is time in apps with a link. A session whose end was never seen counts its assumed default length, kept apart.
    final appSessions = [for (final x in sessions) if (isApp(x['app'])) x];
    for (final o in opens) {
      final s = sessions.firstOrNullWhere((x) => x['app'] == o['app'] && ((x['start'] as num) - o['t']).abs() <= 2000);
      o['session'] = s == null ? null : {'minutes': s['minutes'], 'endedBy': s['endedBy'], 'refund': s['refund']};
    }
    final curve = _buildCurve(rows);
    final int first = rows.isEmpty ? start : rows.first['t'], last = rows.isEmpty ? start : rows.last['t'];
    final now = clock(), inProgress = now >= start && now < end;

    final bandMinutes = <String, dynamic>{for (final b in bandNames) b: 0};
    for (var t = first; t < last; t += minMs) {
      final l = levelAt(curve, t);
      if (l != null) bandMinutes[bandOf(l)]++;
    }

    final wakeRow = ev('wake').firstOrNull;
    Json? peakRow;
    for (final r in rows) {
      if (r['level_after'] != null && (peakRow == null || r['level_after'] > peakRow['level_after'])) peakRow = r;
    }
    Json? peak;
    if (peakRow != null) {
      final o = opens.firstOrNullWhere((x) => x['t'] == peakRow!['t']);
      final refund = o == null ? null
          : sessions.firstOrNullWhere((s) => s['app'] == o['app'] && ((s['start'] as num) - o['t']).abs() <= 2000 && s['refund'] != 0);
      peak = {'level': peakRow['level_after'], 't': peakRow['t'], 'app': o?['app'], 'mode': o?['mode'], 'afterRefund': refund?['levelEnd']};
    }
    final feels = <Json>[
      for (final r in ev('feel'))
        {'t': r['t'], 'felt': numOf(r['felt']), 'computed': r['computed_level'], 'gap': numOf(r['felt']) - numOf(r['computed_level']),
          'confirmed': r['feel_confirmed'], 'source': r['feel_source'] ?? 'self'}
    ];
    final nudgeIds = {for (final r in ev('nudge')) r['nudge_id']};
    final nudges = <Json>[
      for (final id in nudgeIds)
        () {
          final n = rows.firstWhere((r) => r['event'] == 'nudge' && r['nudge_id'] == id);
          final o = rows.where((r) => r['event'] == 'nudge_outcome' && r['nudge_id'] == id).lastOrNull;
          return {'id': id, 't': n['t'], 'reason': n['nudge_reason'], 'outcome': o == null ? 'open' : o['nudge_outcome'], 'responseMin': o?['response_min']};
        }()
    ];
    final rests = <Json>[
      for (final r in rows)
        if (_rests.contains(r['event']))
          {'t': r['t'], 'kind': r['event'], 'minutes': numOf(r['break_minutes']), 'credited': r['rest_credited_minutes'], 'capped': r['rest_capped'] == true,
            'before': r['level_before'], 'after': r['level_after'], 'sleepMinutes': r['sleep_minutes']}
    ];
    final autoBreaks = [for (final r in rests) if (r['kind'] == 'auto_break') r];

    // by hour, from 4 AM
    final byHour = <Json>[
      for (var i = 0; i < 24; i++) {'i': i, 't': start + i * hourMs, 'launches': 0, 'net': 0, 'added': 0, 'removed': 0, 'peak': null, 'minutes': 0}
    ];
    Json slot(num t) => byHour[((t - start) / hourMs).floor().clamp(0, 23)];
    for (final o in counted) {
      final h = slot(o['t']);
      h['launches']++;
      h['net'] += o['points'];
      h[o['points'] > 0 ? 'added' : 'removed'] += o['points'];
    }
    for (final r in rows) {
      if (r['level_after'] != null) {
        final h = slot(r['t']);
        h['peak'] = math.max<num>(h['peak'] ?? 0, r['level_after']);
      }
    }
    for (final s in appSessions) {
      if (s['endedBy'] != 'default') slot(s['start'])['minutes'] += s['minutes'];
    }

    // by app
    final apps = <String, Json>{};
    for (final o in counted) {
      final a = apps.putIfAbsent(o['app'], () => {'app': o['app'], 'launches': 0, 'net': 0, 'minutes': 0, 'noSession': 0});
      a['launches']++;
      a['net'] += o['points'];
      if (o['session'] == null && o['activity'] != 'going_to_sleep') a['noSession']++;
    }
    for (final s in appSessions) {
      final a = apps[s['app']];
      if (a == null) continue;
      if (s['endedBy'] == 'default') {
        a['assumed'] = (a['assumed'] ?? 0) + s['minutes'];
      } else {
        a['minutes'] += s['minutes'];
      }
    }
    final byApp = apps.values.sortedStable((a, b) {
      final c = (b['net'] as num).compareTo(a['net']);
      return c != 0 ? c : (b['launches'] as num).compareTo(a['launches']);
    });

    final dims = dimsOf(opens);
    final assumed = [for (final x in appSessions) if (x['endedBy'] == 'default') x];
    final s = <String, dynamic>{
      'firstUse': first, 'lastUse': last, 'inProgress': inProgress,
      'wake': wakeRow == null ? null : {'t': wakeRow['t'], 'sleepMinutes': wakeRow['sleep_minutes']},
      'launchesAll': opens.length, 'launches': counted.length, 'backToWork': opens.length - counted.length,
      'net': round1(sum(counted, (o) => o['points'])), 'added': round1(sum(counted.where((o) => o['points'] > 0), (o) => o['points'])),
      'removed': round1(sum(counted.where((o) => o['points'] < 0), (o) => o['points'])),
      'glance': round1(sum(sessions, (x) => x['refund'])),
      'bands': {for (final b in bandNames) b: opens.where((o) => o['band'] == b).length},
      'peak': peak, 'timeInApps': round1(sum(appSessions.where((x) => x['endedBy'] != 'default'), (x) => x['minutes'])),
      'timeInAppsAssumed': round1(sum(assumed, (x) => x['minutes'])), 'assumedSessions': assumed.length,
      'work': _officeWork(rows, opens, now, inProgress),
      'manualBreaks': rests.where((r) => r['kind'] == 'break_end').length,
      'idleBreaks': autoBreaks.length, 'idleCapped': autoBreaks.where((r) => r['capped']).length,
      'checkins': feels.length, 'checkinGap': feels.isEmpty ? null : round1(sum(feels, (f) => (f['gap'] as num).abs()) / feels.length),
      'nudges': nudges.length, 'nudgesFollowed': nudges.where((n) => followed(n['outcome'])).length,
      'nudgesOpen': nudges.where((n) => n['outcome'] == 'open').length,
      'dimsDone': dims.where((d) => d['done']).length,
    };
    s['effective'] = round1(s['net'] - s['glance']);
    final out = <String, dynamic>{'version': analysisVersion, 'day': day, 'user': user, 'computedAt': now, 'start': start, 'end': end, 'summary': s,
      'bandMinutes': bandMinutes, 'curve': [for (final (t, v) in curve) [t, v]], 'launches': opens, 'sessions': sessions, 'rests': rests, 'byHour': byHour,
      'byApp': byApp, 'feels': feels, 'nudges': nudges, 'dims': dims};
    out['moments'] = keyMoments(out);
    out['problems'] = _loggingProblems(out, d.identical, d.dupSessions, ev('nudge').length - nudgeIds.length);
    return out;
  }

  static bool followed(Object? outcome) => const ['break', 'calming', 'roulette'].contains(outcome);

  /// Office work: each "Back to work" runs until your next action, since the phone wasn't used in between.
  Json? _officeWork(List<Json> rows, List<Json> opens, int now, bool inProgress) {
    final actions = [for (final r in rows) if (const ['open', 'break', 'feel', 'context'].contains(r['event'])) r['t'] as int];
    final blocks = <Json>[];
    for (final o in opens.where((x) => x['app'] == 'back to work')) {
      final int t = o['t'];
      final next = actions.firstOrNullWhere((x) => x > t);
      final s = o['session'] as Json?;
      num minutes;
      String kind;
      if (s != null && s['endedBy'] == 'answered') {
        (minutes, kind) = (s['minutes'], 'answered');
      } else if (next != null && next - t < 300 * minMs) {
        (minutes, kind) = ((next - t) / minMs, 'measured');
      } else if (next == null && inProgress) {
        (minutes, kind) = (math.min(now - t, 300 * minMs) / minMs, 'ongoing');
      } else {
        (minutes, kind) = (s != null ? s['minutes'] : inv?.sessionDefaultMin('back to work') ?? 20, 'assumed');
      }
      blocks.add({'start': t, 'end': t + minutes * minMs, 'minutes': round1(minutes), 'kind': kind});
    }
    if (blocks.isEmpty) return null;
    return {'start': blocks.first['start'], 'end': blocks.last['end'], 'minutes': round1(sum(blocks, (b) => b['minutes'])), 'blocks': blocks,
      'assumed': round1(sum(blocks.where((b) => b['kind'] == 'assumed'), (b) => b['minutes']))};
  }

  List<Json> keyMoments(Json a) {
    final m = <Json>[], launches = rowsOf(a['launches']), stim = [for (final o in launches) if (o['weight'] > 0) o];
    final feels = rowsOf(a['feels']), nudges = rowsOf(a['nudges']);
    void add(num t, String text) => m.add({'t': t, 'text': text});
    final wake = a['summary']['wake'];
    if (wake != null) {
      final morning = nudges.any((n) => n['reason'] == 'morning_roulette' && ((n['t'] as num) - wake['t']).abs() < 30 * minMs);
      add(wake['t'], 'Wake after ${fmtMin(wake['sleepMinutes'])} of sleep.${morning ? ' The morning roulette fired on the first launch.' : ''}');
    }
    // bursts: 4+ stimulating launches, each within 3 min of the last
    for (var i = 0; i < stim.length;) {
      var j = i;
      while (j + 1 < stim.length && stim[j + 1]['t'] - stim[j]['t'] <= 3 * minMs) {
        j++;
      }
      if (j - i + 1 >= 4) {
        final b = stim.sublist(i, j + 1), ck = sum(b, (o) => o['ck']), sw = sum(b, (o) => o['sw']);
        var text = '${b.length} launches in ${math.max(1, jsRound((b.last['t'] - b.first['t']) / minMs))} min (${{for (final o in b) o['app']}.join(', ')}). '
            'Level ${str(b.first['before'])} → ${str(b.last['after'])}';
        if (ck != 0 || sw != 0) {
          text += ', including ${[if (ck != 0) '${str(round1(ck))} checking-loop', if (sw != 0) '${str(round1(sw))} switching'].join(' and ')} penalty points';
        }
        final f = feels.firstOrNullWhere((x) => x['t'] > b.first['t'] && x['t'] - b.last['t'] < 30 * minMs);
        if (f != null) text += '. You reported felt ${str(f['felt'])} at ${fmtT(f['t'])} (tracker ${str(f['computed'])})';
        add(b.first['t'], '$text.');
      }
      i = j + 1;
    }
    for (var i = 1; i < launches.length; i++) { // long quiet stretches
      final num gap = launches[i]['t'] - launches[i - 1]['t'];
      if (gap >= 2 * hourMs) add(launches[i - 1]['t'], 'No launches for ${fmtMin(gap / minMs)} (until ${fmtT(launches[i]['t'])}).');
    }
    final lateFirst = stim.firstOrNullWhere((o) => lateNight(o['t']) && o['t'] > a['start'] + 12 * hourMs);
    if (lateFirst != null) {
      add(lateFirst['t'], '${lateFirst['app']} (${lateFirst['label']}). From here the late-night 1.5× applies to every stimulating launch.');
    }
    for (final o in launches) {
      if (!(numOf(o['after']) > 75 && numOf(o['before']) <= 75)) continue;
      final n = nudges.firstOrNullWhere((x) => ((x['t'] as num) - o['t']).abs() < 5000);
      final follow = n == null ? '' : n['outcome'] == 'open' ? ' A frayed nudge fired and is still open.'
          : ' A frayed nudge fired: ${n['outcome']}${n['responseMin'] != null ? ' after ${str(n['responseMin'])} min' : ''}.';
      add(o['t'], '${o['app']} (${o['mode'] == 'default' ? o['label'] : o['mode']}) took the level to ${str(o['after'])} (frayed).$follow');
    }
    for (final s in rowsOf(a['sessions'])) {
      final num w = s['weight'], min = s['minutes'];
      if (w < 0 && min >= 8 && s['levelStart'] - s['levelEnd'] >= 3) {
        add(s['start'], '${s['app']} for ~${jsRound(min)} min. Level ${str(s['levelStart'])} → ${str(s['levelEnd'])}.');
      }
      if (w > 0 && min >= 15) {
        final len = s['endedBy'] == 'default' ? "${jsRound(min)} min (assumed: the real end wasn't seen)" : '~${jsRound(min)} min';
        add(s['start'], '${s['app']} for $len, ${signed(s['points'])} for the time.');
      }
    }
    for (final f in feels) {
      if ((f['gap'] as num).abs() >= 30) {
        add(f['t'], 'Check-in: felt ${str(f['felt'])} vs tracker ${str(f['computed'])} (${f['gap'] > 0 ? 'tracker too low' : 'tracker too high'}).');
      }
    }
    return m.sortedStable((x, y) => (x['t'] as num).compareTo(y['t']));
  }

  List<String> _loggingProblems(Json a, List<Json> identical, List<Json> dupSessions, int dupNudgeRows) {
    final p = <String>[];
    if (dupNudgeRows > 0) p.add('$dupNudgeRows nudge row(s) were logged twice (counted once here).');
    if (identical.isNotEmpty) {
      String what(Json r) => (r['nudge_reason'] ?? '') != '' ? ' (${(r['nudge_reason'] as String).replaceAll('_', ' ')})' : (r['app'] ?? '') != '' ? ' (${r['app']})' : '';
      p.add('${identical.length} row(s) were posted twice, identically (counted once here): '
          '${identical.map((r) => '${r['event']}${what(r)} at ${fmtT(r['t'])}').join(', ')}.');
    }
    if (dupSessions.isNotEmpty) {
      p.add('${dupSessions.length} session end(s) were written twice: ${{for (final r in dupSessions) r['app']}.join(', ')} (the first close is kept).');
    }
    final launches = rowsOf(a['launches']);
    final missing = [
      for (final o in launches)
        if (o['session'] == null && o['activity'] != 'going_to_sleep' && o['app'] != 'back to work' && !(a['summary']['inProgress'] && o['t'] == launches.last['t'])) o
    ];
    if (missing.isNotEmpty) {
      final by = <String, int>{};
      for (final o in missing) {
        by[o['app']] = (by[o['app']] ?? 0) + 1;
      }
      p.add('${missing.length} launch(es) have no session end, so their time is unknown: ${by.entries.map((e) => '${e.key}${e.value > 1 ? ' ×${e.value}' : ''}').join(', ')}.');
    }
    if (p.isEmpty) p.add('None found.');
    return p;
  }

  List<String> takeaways(Json a) {
    final t = <String>[], hours = rowsOf(a['byHour']), sessions = rowsOf(a['sessions']), launches = rowsOf(a['launches']);
    final Json s = a['summary'];
    // spikes: runs of hours with 15+ net points
    var wins = <({int from, int to, num net})>[];
    for (var i = 0; i < 24; i++) {
      final num net = hours[i]['net'];
      if (net < 15) continue;
      if (wins.isNotEmpty && wins.last.to == i - 1) {
        final w = wins.removeLast();
        wins.add((from: w.from, to: i, net: w.net + net));
      } else {
        wins.add((from: i, to: i, net: net));
      }
    }
    wins = wins.sortedStable((x, y) => y.net.compareTo(x.net));
    if (wins.isNotEmpty && s['net'] > 0) {
      final top = wins.take(2).toList(), share = jsRound((100 * sum(top, (w) => w.net)) / s['net']);
      String name(({int from, int to, num net}) w) =>
          w.from == w.to ? fmtT(hours[w.from]['t']) : '${fmtT(hours[w.from]['t'])}–${fmtT(hours[w.to]['t'] + hourMs)}';
      t.add("${top.length > 1 ? 'Two spikes' : 'One spike'}: ${top.map((w) => '${name(w)} (${signed(w.net)})').join(' and ')}, $share% of the day's ${str(s['net'])} net points.");
    }
    // the longest stretch at or under 50
    final curve = curveOf(a);
    (num, num)? best;
    num? runStart;
    for (num x = s['firstUse']; x <= s['lastUse']; x += minMs) {
      final l = levelAt(curve, x);
      if (l != null && l <= 50) {
        final from = runStart ??= x;
        if (best == null || x - from > best.$2 - best.$1) best = (from, x);
      } else {
        runStart = null;
      }
    }
    if (best != null && best.$2 - best.$1 >= 2 * hourMs) t.add('Calm stretch: from ${fmtT(best.$1)} to ${fmtT(best.$2)} the level stayed at or under 50.');
    final q = quad2Of(a), n = q['launches'] as int, apps = (q['apps'] as List).length;
    t.add(n > 0
        ? 'Quad 2 (important, not urgent): $n launch${n > 1 ? 'es' : ''}, ${fmtMin(q['measured'] + q['assumed'])} across $apps app${apps == 1 ? '' : 's'}'
            '${q['assumed'] != 0 ? ' (${fmtMin(q['assumed'])} of it assumed)' : ''}.'
        : 'No quad 2 time today: nothing was launched in quad 2 mode.');
    final wb = sum(sessions, (x) => x['workBuildup']), longest = sessions.fold<num>(0, (p, x) => math.max(p, x['workStretch'] ?? 0));
    if (wb > 0) {
      t.add('Long work stretches added ${str(round1(wb))} points (the longest ran ${fmtMin(longest)} without a break; the build-up starts after 25 min).');
    } else if (longest > 0) {
      t.add('Work stretches stayed under the 25-minute build-up (longest ${fmtMin(longest)}).');
    }
    final w = s['work'];
    if (w != null) {
      final blocks = (w['blocks'] as List).length;
      t.add('Office work: ${fmtMin(w['minutes'])} between ${fmtT(w['start'])} and ${fmtT(w['end'])}, in $blocks Back to work block${_s(blocks)}'
          '${w['assumed'] != 0 ? ' (${fmtMin(w['assumed'])} of it assumed)' : ''}.');
    }
    if (numOf(s['timeInAppsAssumed']) != 0) {
      t.add("Time in apps: ${fmtMin(s['timeInApps'])} measured. Another ${fmtMin(s['timeInAppsAssumed'])} is assumed: ${s['assumedSessions']} session${_s(s['assumedSessions'])} "
          "where you didn't come back to the launcher, so each counts its default length (20 min, 45 for streaming).");
    }
    if (s['glance'] > 0 && s['added'] > 0) {
      t.add('${str(s['glance'])} points (${jsRound((100 * s['glance']) / s['added'])}% of those added) came back as glance refunds: many launches were quick looks of under 10 seconds.');
    }
    final lateNet = sum(launches.where((o) => lateNight(o['t']) && o['t'] > a['start'] + 12 * hourMs && o['app'] != 'back to work'), (o) => o['points']);
    if (lateNet > 0 && s['net'] > 0) {
      t.add('${str(round1(lateNet))} points (${jsRound((100 * lateNet) / s['net'])}%) came after 10 PM, where each stimulating launch counts 1.5×.');
    }
    final peak = s['peak'];
    if (peak != null && peak['app'] != null) {
      t.add('Peak ${str(peak['level'])} at ${fmtT(peak['t'])} came from ${peak['app']}${(peak['mode'] ?? 'default') != 'default' ? ' (${peak['mode']})' : ''}'
          '${peak['afterRefund'] != null ? '; ${str(peak['afterRefund'])} after its glance refund' : ''}.');
    }
    if (s['nudges'] > 0) t.add('Nudges: ${s['nudgesFollowed']} of ${s['nudges']} followed${s['nudgesOpen'] > 0 ? ', ${s['nudgesOpen']} still open' : ''}.');
    final feels = rowsOf(a['feels']);
    if (feels.isEmpty) {
      t.add('No check-ins today, so the tracker is uncalibrated for this day.');
    } else {
      final hi = feels.reduce((p, f) => f['gap'] < p['gap'] ? f : p), lo = feels.reduce((p, f) => f['gap'] > p['gap'] ? f : p);
      t.add('${feels.length} check-in(s), mean gap ${str(s['checkinGap'])} points. Biggest misses: tracker too high at ${fmtT(hi['t'])} (${str(hi['computed'])} vs felt ${str(hi['felt'])}), '
          'too low at ${fmtT(lo['t'])} (${str(lo['computed'])} vs felt ${str(lo['felt'])}).');
    }
    final frayed = [for (final o in launches) if (numOf(o['after']) > 75) o['t'] as num];
    if (frayed.isNotEmpty && !frayed.any((ft) => feels.any((f) => f['t'] >= ft && f['t'] - ft < 30 * minMs))) {
      t.add('No check-in within 30 min of any frayed reading, so the frayed level is unconfirmed.');
    }
    final missing = [for (final d in rowsOf(a['dims'])) if (!d['done']) d['name']];
    t.add('${s['dimsDone']} of ${dimensions.length} dimensions done${missing.isNotEmpty ? ' (missing: ${missing.join(', ')})' : ''}.');
    return t;
  }
}
