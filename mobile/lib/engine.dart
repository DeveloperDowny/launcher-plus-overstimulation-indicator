// The launcher's rules: levels, sessions, breaks, nudges, prompts and held-launch cards.
// The same rules as web/lib/engine.ts, in the same order: change both, then run both tests (test/engine_test.dart replays
// about 2,000 recorded taps). Everything outside comes in through Env.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'inventory.dart';
import 'js.dart';

abstract class Env {
  int now();
  double random();
  String newId();
  String? get(String key); // small settings on this phone
  void set(String key, String value);
  void del(String key);
  void post(String table, Json row); // store a row and queue it for the server
  void openUrl(String url, [String? app, String? activity]);
  Future<void> copy(String text);
  void later(void Function() fn, int ms);
  void toast(String message);
}

class Session {
  final String app, activity;
  final num weight, mult, levelAtStart, launchPoints;
  final int startedAt;
  final String? device;
  num? workStart;
  Session({required this.app, required this.activity, required this.weight, required this.mult, required this.startedAt,
    required this.levelAtStart, required this.launchPoints, required this.device, this.workStart});
  String get key => '$startedAt|$app';
  Json toJson() => {'app': app, 'activity': activity, 'weight': weight, 'mult': mult, 'startedAt': startedAt, 'levelAtStart': levelAtStart,
    'launchPoints': launchPoints, 'device': device, 'workStart': ?workStart};
}

class Nudge {
  final String id, reason;
  final int at;
  const Nudge(this.id, this.reason, this.at);
  Json toJson() => {'id': id, 'reason': reason, 'at': at};
}

typedef Work = ({num min, num endedAt});
typedef Launch = (int, String); // ms, app

class LauncherState {
  num level = 0, updatedAt;
  int startedAt;
  int? lastEventAt;
  num? lastBreakAt;
  List<Launch> opens = []; // stimulating launches since the last rest, last 10 min
  int? lastSwitchPenaltyAt;
  Map<String, int> lastCheckPenaltyAt = {};
  int doomStreak = 0;
  String? lastOpenWakeDay;
  Session? session;
  String? lastClosedSessionKey; // "<startedAt>|<app>" of the last session_end, so a session is closed once
  Work? work; // minutes in the current Back to work stretch and when its last block ended
  Session? orphan; // a launch from long ago whose session_end was never logged; closed with the default length
  int? breakStartedAt;
  num? levelAtBreakStart, restStartAt;
  String? wakeDay, lastWakeDay;
  int? wakeAt, lastSleepLogAt;
  ({String day, String value})? sleepQuality;
  bool highPrompted = false; // prompt_high already queued in this burst
  int? lastLaunchAt; // for the active time between launches (random prompts)
  Nudge? nudge;
  LauncherState(int t) : updatedAt = t, startedAt = t;

  Json toJson() => {'level': level, 'updatedAt': updatedAt, 'startedAt': startedAt, 'lastEventAt': lastEventAt, 'lastBreakAt': lastBreakAt,
    'opens': [for (final o in opens) [o.$1, o.$2]], 'lastSwitchPenaltyAt': lastSwitchPenaltyAt, 'lastCheckPenaltyAt': lastCheckPenaltyAt,
    'doomStreak': doomStreak, 'lastOpenWakeDay': lastOpenWakeDay, 'session': session?.toJson(), 'lastClosedSessionKey': lastClosedSessionKey,
    'work': work == null ? null : {'min': work!.min, 'endedAt': work!.endedAt}, 'orphan': orphan?.toJson(), 'breakStartedAt': breakStartedAt,
    'levelAtBreakStart': levelAtBreakStart, 'restStartAt': restStartAt, 'wakeDay': wakeDay, 'lastWakeDay': lastWakeDay, 'wakeAt': wakeAt,
    'lastSleepLogAt': lastSleepLogAt, 'sleepQuality': sleepQuality == null ? null : {'day': sleepQuality!.day, 'value': sleepQuality!.value},
    'highPrompted': highPrompted, 'lastLaunchAt': lastLaunchAt, 'nudge': nudge?.toJson()};
}

/// A held launch. key is the app or activity in launchExtras, or an automatic nudge.
class ExtraCard {
  final String key, app, act;
  final int at;
  final Map<String, dynamic> done;
  final List<String> seen;
  final Json? info; // the texts as they were when it was held
  ExtraCard({required this.key, required this.app, required this.act, required this.at, required this.done, required this.seen, required this.info});
  ExtraCard.fromJson(Json j)
      : key = j['key'], app = j['app'], act = j['act'] ?? '', at = j['at'], done = Map.of(j['done'] as Json), seen = List<String>.from(j['seen'] ?? const []), info = j['info'];
  Json toJson() => {'key': key, 'app': app, 'act': act, 'at': at, 'done': done, 'seen': seen, 'info': info};
}

enum FeelCard { self, prompt }

typedef Step = ({String label, bool primary});
typedef ExtraView = ({String text, String? hold, String done, Step? go, Step? open, Step roulette});

/// What the screen shows.
class LauncherView {
  final num level;
  final int pct;
  final String band, comment, since, breakLabel;
  final bool onBreak, roulette, morning, prompt;
  final String? sessionQuestion, accuracyQuestion;
  final Map<String, String> morningAns;
  final ExtraView? extra;
  const LauncherView({required this.level, required this.pct, required this.band, required this.comment, required this.since, required this.breakLabel,
    required this.onBreak, required this.roulette, required this.morning, required this.prompt, required this.sessionQuestion,
    required this.accuracyQuestion, required this.morningAns, required this.extra});
}

const _pointsPerWeight = 1.5, _decayPerMin = 0.3, _breakRelief = 0.6;
const _switchWindowMin = 5, _switchApps = 3, _autoBreakIdleMin = 20;
const _lateNightMult = 1.5;
const _sessionGraceMin = 5; // the first 5 min of a session are covered by the launch cost
const _perMinPerWeight = 0.1;
const _sessionDefaultMin = 20, _sessionMaxMin = 90;
const _workGraceMin = 25, _workBasePerMin = 0.1, _workGrowth = 0.005, _workResetGapMin = 5, _workAnswerMaxMin = 240;
const _checkRepeats = 3, _checkWindowMin = 10;
const breakFullMin = 15;
const _sleepGapMin = 300;
const restCapMin = 30;
const _glanceSec = 10, _glanceKeep = 0.5;
const _promptAfterRestMin = 60, _promptHighLevel = 75, _promptRandomEveryMin = 180, _promptMaxPerDay = 4, _promptMinGapMin = 90;
const _feelConfirmDelta = 30, _doubleTapMs = 2000, _nudgeWindowMin = 10, _extraCardHours = 3;
const scoringVersion = '2026-11-cap-glance';
const bands = [(25, 'calm', 'Plenty of room. Go ahead.'), (50, 'steady', "Fine, but you're warming up."),
  (75, 'loaded', 'Getting heavy. A break would help.'), (100, 'frayed', 'Overstimulated. Stop adding input; take a break.')];
const _copyModeNames = {'roulette_morning': 'Morning reflections', 'roulette_physical_care': 'Physical care', 'roulette_fruit': 'Fruits for the train',
  'roulette_alternatives': 'Things to do instead', 'roulette_gentle': 'Gentle ideas', 'roulette_dsa': 'DSA problems'};
const _autoNudgeKeys = ['morning_roulette', 'frayed_roulette', 'doomscroll_roulette'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

(int, String, String) _bandOf(num l) => bands.firstWhere((b) => l <= b.$1);
num _clamp(num l) => math.max(0, math.min(100, l));
bool _isWorkApp(Object? app) => app == 'back to work';

/// One rest formula for breaks, auto-breaks and wake: the larger of plain decay or scaled relief, never both.
num _restRelief(num levelBefore, num minutes) {
  final scaled = levelBefore * _breakRelief * math.min(1, minutes / breakFullMin);
  return math.min(levelBefore, math.max(_decayPerMin * minutes, scaled));
}

typedef _Rest = ({num credited, bool capped, num relief, num after});
_Rest _restOutcome(num before, num minutes) {
  final credited = minutes >= _sleepGapMin ? minutes : math.min(minutes, restCapMin); // sleep is never capped
  final after = before - _restRelief(before, credited);
  return (credited: credited, capped: credited < minutes, relief: before - after, after: after);
}

/// s0: minutes already in the stretch before this block; m: this block's minutes.
({num post, num points}) _workBuildup(num s0, num m) {
  final x0 = math.max(_workGraceMin, s0), x1 = s0 + m;
  if (x1 <= x0) return (post: 0, points: 0);
  final d0 = x0 - _workGraceMin, d1 = x1 - _workGraceMin;
  return (post: x1 - x0, points: _workBasePerMin * (d1 - d0) + (_workGrowth * (d1 * d1 - d0 * d0)) / 2);
}

class Engine extends ChangeNotifier {
  final Env env;
  final String userId;
  late final String deviceId;
  late LauncherState s;
  ({Session snap, num gap})? pendingSession; // closed after a long gap, waiting for "how long were you on X?"
  ExtraCard? extraCard;
  String? promptQueued, promptShown;
  int promptSeq = 0; // goes up with each new prompt card, so its slider starts at 50
  ({num v, FeelCard card, num cur})? pendingFeel; // a big jump waiting for a yes
  ({num felt, int computed})? lastFeel;
  int feelSeq = 0; // goes up with each check-in, so the sliders ask to be moved again
  bool askAccuracy = false;
  Map<String, String> morningAns = {};
  int? leftAt; // when the launcher last went out of view
  Inventory? _inv;
  List<String> _doomActivities = ['short_videos', 'social_profiles', 'news'];
  int _doomStreakLen = 3;
  ({String key, int at})? _lastTap;
  String? _rouletteText;
  bool _showRoulette = false;
  bool _acting = false; // while a tap is handled, so a prompt never shows before that tap's nudge
  bool _disposed = false;

  Engine(this.env, this.userId) {
    var id = env.get('deviceId');
    if (id == null || id.isEmpty) {
      id = env.newId();
      env.set('deviceId', id);
    }
    deviceId = id;
    s = LauncherState(env.now());
  }
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Inventory? get inventory => _inv;
  void setInventory(Inventory inv) {
    _inv = inv;
    final d = inv.raw['doomscroll'] as Map?;
    if (d != null) {
      _doomActivities = List<String>.from(d['activities']);
      _doomStreakLen = d['streak'];
    }
    render();
  }

  /// Begin with a state rebuilt from the tester's events, plus the cards that were on screen before.
  void start(LauncherState state) {
    s = state;
    final t = env.now();
    try {
      final p = jsonDecode(env.get('promptShown_$userId') ?? 'null') as Json?;
      if (p != null && t - (p['at'] as int) < 30 * minMs) {
        promptShown = p['source'];
        promptSeq++;
      } else {
        env.del('promptShown_$userId');
      }
    } catch (_) {/* unreadable: no prompt */}
    try {
      final c = jsonDecode(env.get('extraCard_$userId') ?? 'null') as Json?;
      extraCard = c != null && t - (c['at'] as int) < _extraCardHours * hourMs ? ExtraCard.fromJson(c) : null;
    } catch (_) {
      extraCard = null;
    }
    render();
  }

  /// Another device may have logged something newer: adopt it, but keep a question or nudge that is on screen.
  bool adopt(LauncherState st) {
    if (st.lastEventAt == null || st.lastEventAt! <= (s.lastEventAt ?? 0)) return false;
    final p = pendingSession;
    pendingSession = p != null && st.lastClosedSessionKey != p.snap.key ? p : null;
    if (s.nudge != null && st.nudge == null && env.now() - s.nudge!.at <= _nudgeWindowMin * minMs) st.nudge = s.nudge;
    s = st;
    render();
    return true;
  }

  /// Every 30 s and after every change: shows a waiting prompt when nothing else is on screen, then updates the UI.
  void render() {
    if (_disposed) return;
    _maybeShowPrompt(env.now());
    notifyListeners();
  }

  // ---------- inventory lookups ----------
  num _defaultMinFor(String app) => _inv?.sessionDefaultMin(app) ?? _sessionDefaultMin;
  num _multAt(num t, String? actId, num? weight) => (weight ?? 0) > 0 && lateNight(t) ? _inv?.nightMult(actId ?? '') ?? _lateNightMult : 1;

  // ---------- level ----------
  ({num gap, num before, _Rest rest})? _idleRest(num t) {
    if (s.session != null || pendingSession != null || s.breakStartedAt != null || s.restStartAt == null) return null;
    final gap = (t - s.restStartAt!) / minMs;
    if (gap <= _autoBreakIdleMin) return null;
    final before = math.max<num>(0, s.level - (_decayPerMin * math.max<num>(0, s.restStartAt! - s.updatedAt)) / minMs); // level at rest start
    return (gap: gap, before: before, rest: _restOutcome(before, gap));
  }

  num decayed([int? at]) {
    final t = at ?? env.now(), ses = s.session;
    if (s.breakStartedAt != null) return _restOutcome(s.levelAtBreakStart!, (t - s.breakStartedAt!) / minMs).after; // projected
    if (ses != null && _isWorkApp(ses.app)) { // a work block: the level rises live once the stretch passes 25 min
      final m = math.min<num>(_workAnswerMaxMin, math.max<num>(0, (t - ses.startedAt) / minMs)), w = _workBuildup(ses.workStart ?? 0, m);
      return _clamp(ses.levelAtStart - _decayPerMin * (m - w.post) + w.points);
    }
    if (ses != null && ses.weight > 0) { // no decay while still in a stimulating app, up to its default length
      final past = (t - ses.startedAt) / minMs - _defaultMinFor(ses.app);
      return past <= 0 ? s.level : math.max<num>(0, s.level - _decayPerMin * past);
    }
    final rest = _idleRest(t);
    if (rest != null) return rest.rest.after; // what the next action will log; frozen once the cap is reached
    return math.max<num>(0, s.level - (_decayPerMin * math.max<num>(0, t - s.updatedAt)) / minMs);
  }

  num _settle(int t) {
    s.level = decayed(t);
    s.updatedAt = t;
    return s.level;
  }

  int _minsSinceBreak() => ((env.now() - (s.lastBreakAt ?? s.startedAt)) / minMs).floor();

  /// The wake day of the latest wake; the 4 AM date when there is none, or it's 2+ days stale.
  String _currentWakeDay() {
    final fallback = wakeDayOf(env.now()), day = s.wakeDay;
    if (day == null || day.isEmpty) return fallback;
    return DateTime.parse('${fallback}T00:00:00Z').difference(DateTime.parse('${day}T00:00:00Z')).inDays >= 2 ? fallback : day;
  }

  void _resetWindows() {
    s
      ..work = null
      ..opens = []
      ..lastSwitchPenaltyAt = null
      ..lastCheckPenaltyAt = {}
      ..doomStreak = 0
      ..highPrompted = false;
  }

  // ---------- rebuild state from the newest events ----------
  static bool _isRest(Json e) => const ['break_end', 'auto_break', 'wake'].contains(e['event']) || (e['event'] == 'break' && e['scoring_version'] == null);

  /// events: newest first.
  LauncherState deriveState(List<Json> events, int nowMs, [int? firstTs]) {
    final st = LauncherState(nowMs);
    if (events.isEmpty) return st;
    final ev = [for (final e in events) {...e, 't': parseTs(e['ts'])}];
    final e0 = ev.first;
    st.startedAt = firstTs ?? ev.last['t'];
    st.lastEventAt = e0['t'];
    st.level = e0['level_after'] ?? 0;
    st.updatedAt = e0['t'];
    st.restStartAt = e0['t'];
    if (e0['event'] == 'session_end') { // rest starts when the session ended, not when it was logged
      final o = ev.skip(1).firstOrNullWhere((x) => x['event'] == 'open' && x['app'] == e0['app']);
      if (o != null) st.updatedAt = st.restStartAt = (o['t'] as int) + numOf(e0['session_minutes']) * minMs;
    }
    for (final e in ev) { // the work stretch: the newest Back to work session_end since the last break or rest
      if (_isRest(e) || e['event'] == 'break') break;
      if (e['event'] == 'session_end' && _isWorkApp(e['app']) && e['work_stretch_min'] != null) {
        final key = e['session_key'] as String?;
        final num start = key != null && key.isNotEmpty ? numOf(key.split('|')[0]) : e['t'] - numOf(e['session_minutes']) * minMs;
        st.work = (min: numOf(e['work_stretch_min']), endedAt: start + numOf(e['session_minutes']) * minMs);
        break;
      }
    }
    for (final e in ev) { // open session: newest launch not closed by anything later (a bedtime log opens none)
      if (const ['session_end', 'break', 'break_end', 'auto_break', 'wake', 'feel'].contains(e['event'])) break;
      if (e['event'] != 'open') continue;
      if (e['activity'] != 'going_to_sleep') {
        final int t = e['t'];
        final num weight = e['weight'] ?? 0, mult = _multAt(t, e['activity'], e['weight']);
        final snap = Session(app: e['app'], activity: e['activity'], weight: weight, levelAtStart: e['level_after'], startedAt: t, mult: mult,
          launchPoints: weight * _pointsPerWeight * mult, device: numOf(env.get('sessionStart_${e['user_id']}')) == t ? deviceId : null);
        final w = st.work;
        if (_isWorkApp(e['app'])) snap.workStart = w != null && t - w.endedAt < _workResetGapMin * minMs && t >= w.endedAt ? w.min : 0;
        if (nowMs - t < _sessionMaxMin * minMs) {
          st.session = snap;
        } else {
          st.orphan = snap; // nobody came back to close it: log it with the default length at the next action
        }
      }
      break;
    }
    for (final e in ev) { // open break: newest break with no later break_end
      if (_isRest(e)) break;
      if (e['event'] == 'break') {
        st.breakStartedAt = e['t'];
        st.levelAtBreakStart = e['level_after'];
        break;
      }
    }
    st.wakeDay = e0['wake_day'];
    final wake = ev.firstOrNullWhere((e) => e['event'] == 'wake');
    st.lastWakeDay = wake?['wake_day'];
    st.wakeAt = wake?['t'];
    final sq = ev.firstOrNullWhere((e) => e['event'] == 'context' && e['tag'] == 'sleep_quality');
    if (sq != null && sq['wake_day'] != null) st.sleepQuality = (day: sq['wake_day'], value: sq['tag_value']);
    st.lastClosedSessionKey = ev.firstOrNullWhere((e) => e['event'] == 'session_end' && (e['session_key'] ?? '') != '')?['session_key'];
    final sinceRest = ev.takeWhile((e) => !_isRest(e));
    final opens = [for (final e in sinceRest) if (e['event'] == 'open' && numOf(e['weight']) > 0 && nowMs - (e['t'] as int) < _checkWindowMin * minMs) e];
    st.opens = [for (final e in opens.reversed) (e['t'], e['app'])];
    st.lastSwitchPenaltyAt = opens.firstOrNullWhere((e) => numOf(e['switch_penalty']) > 0 && nowMs - (e['t'] as int) < _switchWindowMin * minMs)?['t'];
    for (final e in opens) {
      if (numOf(e['check_penalty']) > 0) st.lastCheckPenaltyAt.putIfAbsent(e['app'], () => e['t']);
    }
    for (final e in ev) { // back-to-back doomscroll launches, stopping at any other launch or a rest
      if (e['event'] == 'open') {
        if (!_doomActivities.contains(e['activity'])) break;
        st.doomStreak++;
      } else if (_isRest(e)) {
        break;
      }
    }
    st.lastLaunchAt = ev.firstOrNullWhere((e) => e['event'] == 'open')?['t'];
    final lastOpen = ev.firstOrNullWhere((e) => e['event'] == 'open' && e['activity'] != 'going_to_sleep');
    st.lastOpenWakeDay = lastOpen == null ? null : lastOpen['wake_day'] ?? wakeDayOf(lastOpen['t']); // the oldest rows have no wake_day
    st.lastSleepLogAt = ev.firstOrNullWhere((e) => e['event'] == 'open' && e['activity'] == 'going_to_sleep')?['t'];
    final rest = ev.firstOrNullWhere(_isRest);
    st.lastBreakAt = rest == null ? null : rest['break_at'] != null ? parseTs(rest['break_at']) : rest['t'];
    final n = ev.firstOrNullWhere((e) => e['event'] == 'nudge');
    if (n != null && !ev.any((e) => e['event'] == 'nudge_outcome' && e['nudge_id'] == n['nudge_id'])) st.nudge = Nudge(n['nudge_id'], n['nudge_reason'], n['t']);
    return st;
  }

  // ---------- logging ----------
  int _log(String event, num before, num after, [Json extra = const {}]) {
    final t = env.now(), d = local(t);
    s.lastEventAt = t;
    env.post('events', {
      'user_id': userId, 'ts': iso(t), 'date': dateKey(d), 'hour': d.hour, 'weekday': _weekdays[d.weekday - 1], // the tester's local time
      'event': event, 'level_before': jsRound(before), 'band_before': _bandOf(before).$2, 'level_after': jsRound(after), 'band_after': _bandOf(after).$2,
      'mins_since_break': _minsSinceBreak(), 'last_break_at': s.lastBreakAt == null ? null : iso(s.lastBreakAt!), 'break_taken_yet': s.lastBreakAt != null,
      'wake_day': _currentWakeDay(), 'scoring_version': scoringVersion,
      for (final e in extra.entries) e.key: e.value is num ? whole(e.value) : e.value,
    });
    return t; // the row's own timestamp, to the millisecond
  }

  // ---------- sessions ----------
  ({num cost, num? stretch, num? buildup}) _applySession(Session snap, num minutes) {
    var cost = math.max<num>(0, minutes - _sessionGraceMin) * snap.weight * _perMinPerWeight * snap.mult;
    num level;
    num? stretch, buildup;
    if (_isWorkApp(snap.app)) {
      final w = _workBuildup(snap.workStart ?? 0, minutes);
      stretch = (snap.workStart ?? 0) + minutes;
      buildup = w.points;
      cost += w.points;
      level = _clamp(snap.levelAtStart - _decayPerMin * (minutes - w.post) + cost);
    } else {
      level = _clamp(snap.weight > 0 ? snap.levelAtStart + cost : snap.levelAtStart - _decayPerMin * minutes + cost);
    }
    s.level = level;
    s.updatedAt = s.restStartAt = snap.startedAt + minutes * minMs; // decay and rest start when the session ended
    return (cost: cost, stretch: stretch, buildup: buildup);
  }

  void _logSessionEnd(Session snap, num minutes, String endedBy) {
    if (s.lastClosedSessionKey == snap.key) return; // already closed
    final r = _applySession(snap, minutes);
    if (r.stretch != null) s.work = (min: r.stretch!, endedAt: snap.startedAt + minutes * minMs);
    num refund = 0; // a glance hands back part of the launch points (penalties are kept)
    if ((endedBy == 'return' || endedBy == 'next_action') && snap.weight > 0 && minutes * 60 < _glanceSec) {
      refund = (1 - _glanceKeep) * snap.launchPoints;
      s.level = _clamp(s.level - refund);
    }
    s.lastClosedSessionKey = snap.key;
    _log('session_end', snap.levelAtStart, s.level, {'command': '(session end)', 'app': snap.app, 'activity': snap.activity,
      'activity_label': _inv?.activities[snap.activity]?.label, 'weight': snap.weight, 'points_added': round1(r.cost), 'session_minutes': round1(minutes),
      'ended_by': endedBy, 'session_key': snap.key, 'glance_refund': refund != 0 ? round1(refund) : null,
      'work_stretch_min': r.stretch == null ? null : round1(r.stretch!), 'work_buildup': r.buildup == null ? null : round1(r.buildup!)});
  }

  void _closeSession(int t, String reason) { // reason: return | next_action
    final snap = s.session;
    if (snap == null) return;
    s.session = null;
    if (s.lastClosedSessionKey == snap.key) return;
    final gap = (t - snap.startedAt) / minMs, dflt = _defaultMinFor(snap.app);
    if (gap <= dflt) return _logSessionEnd(snap, gap, reason);
    if (reason == 'return') { // ask; the default until answered
      pendingSession = (snap: snap, gap: gap);
      _applySession(snap, dflt);
      return;
    }
    _logSessionEnd(snap, dflt, 'default');
  }

  void _closeOrphan() {
    final snap = s.orphan;
    if (snap == null) return;
    s.orphan = null;
    _logSessionEnd(snap, _defaultMinFor(snap.app), 'default');
  }

  void _resolvePending(num minutes, String endedBy) {
    final p = pendingSession;
    if (p == null) return;
    pendingSession = null;
    _logSessionEnd(p.snap, minutes, endedBy);
  }

  /// minutes: 5, 15 or 30; null = the whole time.
  void answerSession(int? minutes) {
    final p = pendingSession;
    if (p == null) return;
    final cap = _isWorkApp(p.snap.app) ? _workAnswerMaxMin : _sessionMaxMin;
    _resolvePending(math.min<num>(minutes ?? cap, p.gap), 'answered');
    render();
  }

  void dismissSession() {
    final p = pendingSession;
    if (p != null) _resolvePending(_defaultMinFor(p.snap.app), 'default');
    render();
  }

  // ---------- rest: auto-break and wake ----------
  String _sleepSource(num sleepStart) {
    final at = s.lastSleepLogAt;
    return at != null && at <= sleepStart && sleepStart - at <= 60 * minMs ? 'logged' : 'inferred';
  }

  void _restCheck(int t, int? lastEventBefore) {
    final r = _idleRest(t);
    if (r == null) return;
    final gap = r.gap, before = r.before, relief = r.rest.relief, after = r.rest.after;
    final breakAt = s.restStartAt! + _autoBreakIdleMin * minMs;
    s.level = after;
    s.updatedAt = t;
    s.restStartAt = t; // the rest is used up
    if (gap >= _sleepGapMin) {
      final num sleepStart = lastEventBefore ?? t - gap * minMs;
      s.wakeDay = s.lastWakeDay = wakeDayOf(t); // a wake at 1 AM still belongs to the previous day
      s.wakeAt = t;
      s.lastBreakAt = t;
      _log('wake', before, after, {'command': '(wake)', 'break_minutes': round2(gap), 'relief': round1(relief),
        'sleep_start': iso(sleepStart), 'sleep_minutes': jsRound(gap), 'sleep_source': _sleepSource(sleepStart)});
      env.toast('Good morning. ${jsRound(before)}% → ${jsRound(after)}%');
    } else {
      s.lastBreakAt = breakAt;
      _log('auto_break', before, after, {'command': '(idle gap)', 'idle_minutes': jsRound(gap), 'inferred': true, 'break_at': iso(breakAt),
        'break_minutes': round2(gap), 'relief': round1(relief), 'rest_credited_minutes': round2(r.rest.credited), 'rest_capped': r.rest.capped, 'floor_applied': null});
      env.toast('Auto-break: ${jsRound(gap)} min idle. ${jsRound(before)}% → ${jsRound(after)}%');
      if (gap >= _promptAfterRestMin) _queuePrompt('prompt_rest');
    }
    _resetWindows();
  }

  // ---------- breaks ----------
  void _endBreak(int t) {
    final start = s.breakStartedAt, before = s.levelAtBreakStart;
    if (start == null || before == null) return;
    final minutes = (t - start) / minMs, rest = _restOutcome(before, minutes), after = rest.after;
    s.breakStartedAt = null;
    s.levelAtBreakStart = null;
    s.level = after;
    s.updatedAt = t;
    s.restStartAt = t;
    s.lastBreakAt = t;
    _resetWindows();
    _log('break_end', before, after, {'command': 'end break', 'break_minutes': round2(minutes), 'relief': round1(rest.relief),
      'rest_credited_minutes': round2(rest.credited), 'rest_capped': rest.capped, 'floor_applied': null});
    if (minutes >= _sleepGapMin) { // slept through an open break: the break already brought the level down
      s.wakeDay = s.lastWakeDay = wakeDayOf(t);
      s.wakeAt = t;
      _log('wake', after, after, {'command': '(wake)', 'break_minutes': round2(minutes), 'relief': 0, 'sleep_start': iso(start),
        'sleep_minutes': jsRound(minutes), 'sleep_source': _sleepSource(start)});
    } else if (minutes >= _promptAfterRestMin) {
      _queuePrompt('prompt_rest');
    }
  }

  void takeBreak() {
    if (!_tapOk('break')) return;
    final t0 = env.now();
    if (s.breakStartedAt != null) {
      final before = s.levelAtBreakStart!;
      _endBreak(t0);
      _resolveNudge('break_end', t0); // ending a break only expires an old nudge
      env.toast('Break ended: ${jsRound(before)}% → ${jsRound(s.level)}%');
      return _finishAction(t0);
    }
    final t = _beginAction('break'), level = _settle(t);
    _log('break', level, level, {'command': 'take break', 'break_at': iso(t)});
    s.breakStartedAt = t;
    s.levelAtBreakStart = level;
    s.work = null;
    env.toast('Break started. Counts up to $restCapMin min. Full effect at $breakFullMin min.');
    _finishAction(t);
  }

  // ---------- nudges ----------
  void _newNudge(String reason) {
    final t = env.now();
    if (s.nudge != null) _logNudgeOutcome('superseded', t);
    final n = s.nudge = Nudge(env.newId(), reason, t), l = decayed(t);
    _log('nudge', l, l, {'command': '(nudge)', 'nudge_id': n.id, 'nudge_reason': reason});
  }

  void _logNudgeOutcome(String outcome, int t) {
    final n = s.nudge!, l = decayed(t);
    s.nudge = null;
    _log('nudge_outcome', l, l, {'command': '(nudge outcome)', 'nudge_id': n.id, 'nudge_reason': n.reason, 'nudge_outcome': outcome,
      'response_min': outcome == 'none' ? null : round1((t - n.at) / minMs)});
  }

  /// Logged before the deciding action's own event: nudge -> outcome -> action.
  void _resolveNudge(String kind, int t, {String? app, num? weight}) {
    if (s.nudge == null) return;
    if ((t - s.nudge!.at) / minMs > _nudgeWindowMin) return _logNudgeOutcome('none', t);
    final outcome = switch (kind) {
      'break' => 'break',
      'roulette_btn' => 'roulette',
      'launch' => app == 'roulette' ? 'roulette' : weight! < 0 ? 'calming' : weight > 0 ? 'ignored' : null,
      _ => null, // check-ins, context and other weight-0 launches keep waiting
    };
    if (outcome != null) _logNudgeOutcome(outcome, t);
  }

  // ---------- the action pipeline: every tap goes through here, in this order ----------
  bool _tapOk(String key) { // ignore an identical tap within 2 s
    final t = env.now(), last = _lastTap;
    if (last != null && last.key == key && t - last.at < _doubleTapMs) return false;
    _lastTap = (key: key, at: t);
    return true;
  }

  int _beginAction(String kind, {String? app, num? weight}) {
    final t = env.now(), lastEventBefore = s.lastEventAt;
    if (!_acting) {
      _acting = true;
      scheduleMicrotask(() { // runs once the whole tap is done
        _acting = false;
        render();
      });
    }
    if (kind != 'context') { // context chips don't close a session or end a break
      if (pendingSession != null) _resolvePending(_defaultMinFor(pendingSession!.snap.app), 'default');
      _closeOrphan();
      _closeSession(t, 'next_action');
      if (kind != 'break') _endBreak(t);
    }
    _restCheck(t, lastEventBefore);
    _resolveNudge(kind, t, app: app, weight: weight);
    return t;
  }

  void _finishAction(int t) {
    if (s.session == null) s.restStartAt = t;
    render();
  }

  // ---------- the roulette ----------
  void _openRoulette(String? text, String why, {bool siteOpen = false, int delayMs = 0}) {
    final inv = _inv;
    if (inv == null) return;
    final list = (text ?? '').isEmpty ? inv.roulette['clipboard'] as String : text!;
    _rouletteText = list;
    _showRoulette = true;
    void open() {
      if (!siteOpen) env.openUrl(inv.roulette['url']);
    }

    final copy = env.copy(list).then((_) => true, onError: (_) => false);
    if (delayMs == 0) {
      copy.then((ok) => env.toast(ok ? '$why: list copied, opening the roulette.' : "$why: opening the roulette (couldn't copy the list)."));
      open();
    } else {
      copy.then((ok) {
        env.toast(ok ? '$why: list copied. Opening the roulette in a second.' : "$why: opening the roulette (couldn't copy the list).");
        env.later(open, delayMs);
      });
    }
    render();
  }

  bool _maybeRoulette(num before, num after, {bool doomscrolling = false, bool firstOfDay = false, bool siteOpen = false, List<String> seen = const []}) {
    final frayed = _bandOf(before).$2 != 'frayed' && _bandOf(after).$2 == 'frayed';
    final key = frayed ? 'frayed_roulette' : doomscrolling ? 'doomscroll_roulette' : firstOfDay ? 'morning_roulette' : null;
    if (key == null) return false;
    if (seen.contains(key)) return true; // its card was shown before this launch
    final n = _autoNudge(key)!;
    _openRoulette(n.list, n.why, siteOpen: siteOpen, delayMs: n.delayMs);
    _newNudge(key);
    return true;
  }

  void tapRoulette() {
    if (!_tapOk('roulette_btn')) return;
    _openRoulette(_rouletteText, 'Roulette');
    _finishAction(_beginAction('roulette_btn'));
  }

  // ---------- held launches ----------
  ({String nudge, String rouletteLabel, String why, String? list, int delayMs})? _autoNudge(String key) {
    const calming = 'Open roulette: calming ideas (copies the list)';
    return switch (key) {
      'morning_roulette' => (nudge: 'First launch of the day. Start with the morning reflections.', rouletteLabel: 'Open roulette: morning reflections (copies the list)',
        why: 'First launch of the day', list: _inv?.roulette['morning'] as String?, delayMs: _inv?.roulette['delayMs'] as int? ?? 0),
      'frayed_roulette' => (nudge: 'Lots of overstimulation. Try something calming first.', rouletteLabel: calming, why: 'Lots of overstimulation', list: null, delayMs: 0),
      'doomscroll_roulette' => (nudge: '$_doomStreakLen doomscroll launches in a row. Try something calming instead.', rouletteLabel: calming,
        why: '$_doomStreakLen doomscroll launches in a row', list: null, delayMs: 0),
      _ => null,
    };
  }

  Json? _extraOf(String key, [ExtraCard? card]) {
    final own = _inv?.launchExtras[key] as Map?;
    if (own != null) return Json.from(own);
    final auto = _autoNudge(key);
    return auto != null ? {'nudge': auto.nudge, 'rouletteLabel': auto.rouletteLabel} : card?.info;
  }

  /// The nudge that must be shown before this launch: the mode's own, then an automatic roulette one.
  String? _pendingNudge(String appKey, String actId, List<String> seen) {
    final x = _inv!.launchExtras, own = x.containsKey(appKey) ? appKey : x.containsKey(actId) ? actId : null;
    final covered = own == null ? null : (x[own] as Map)['covers']; // the mode's own card already offers a roulette
    return [own, _predictAutoNudge(appKey, actId)].firstOrNullWhere((k) => k != null && k != covered && !seen.contains(k));
  }

  void _setExtraCard(ExtraCard? c) {
    extraCard = c;
    if (c != null) {
      env.set('extraCard_$userId', jsonEncode(c));
    } else {
      env.del('extraCard_$userId');
    }
    render();
  }

  void _holdLaunch(String key, String app, String act, List<String> seen) {
    final x = _extraOf(key)!, auto = _autoNudgeKeys.contains(key);
    _newNudge(auto ? key : '${key}_card'); // logged, so its outcome (roulette, ignored...) can be measured
    _setExtraCard(ExtraCard(key: key, app: app, act: act, at: env.now(), done: {}, seen: seen, info: auto ? null : x));
    env.toast('${x['nudge']} Your $app launch waits until you continue.');
    render();
  }

  void continueHeld() {
    final c = extraCard;
    if (c == null || c.act.isEmpty) return;
    final covers = _extraOf(c.key, c)?['covers'] as String?;
    _setExtraCard(null);
    openApp(c.app, c.act, fromCard: true, seen: [...c.seen, c.key, ?covers]);
  }

  void extraStep(String step) { // opens | roulette
    final c = extraCard;
    if (c == null) return;
    final x = _extraOf(c.key, c);
    if (x == null) return;
    final auto = _autoNudge(c.key);
    if (auto != null) { // copy the list and open the roulette, like the level card's roulette button
      if (!_tapOk('auto_roulette')) return;
      _openRoulette(auto.list, auto.why, delayMs: auto.delayMs);
      _finishAction(_beginAction('roulette_btn'));
    } else {
      final opens = x['opens'] as String?;
      if (step == 'opens' && opens != null) {
        openApp(opens, _inv!.apps[opens]!.defaultMode);
      } else {
        openApp('roulette', x['roulette']);
      }
    }
    c.done[step] = true;
    _setExtraCard(c);
  }

  void closeExtraCard() => _setExtraCard(null);

  // ---------- launches ----------
  /// What a launch at t costs, given the recent launches (opens already holds this one).
  ({num sw, num ck, int? repeat, num mult, num points}) _scoreLaunch(int t, String appKey, String actId, List<Launch> opens) {
    final acts = _inv!.activities, act = acts[actId]!;
    num sw = 0, ck = 0;
    int? repeat;
    if (act.weight > 0) {
      // 3+ distinct apps in 5 min, penalised at most once per window
      final distinct = {for (final r in opens) if (r.$1 >= t - _switchWindowMin * minMs) r.$2}.length;
      if (distinct >= _switchApps && (s.lastSwitchPenaltyAt == null || t - s.lastSwitchPenaltyAt! >= _switchWindowMin * minMs)) {
        sw = acts['app_switching']!.weight * _pointsPerWeight;
      }
      // the same app 3+ times in 10 min is a checking loop, penalised at most once per window per app
      repeat = opens.where((r) => r.$2 == appKey).length;
      final lastCheck = s.lastCheckPenaltyAt[appKey];
      if (repeat >= _checkRepeats && (lastCheck == null || t - lastCheck >= _checkWindowMin * minMs)) {
        ck = (acts['checking_loop']?.weight ?? 6) * _pointsPerWeight;
      }
    }
    final mult = _multAt(t, actId, act.weight);
    return (sw: sw, ck: ck, repeat: repeat, mult: mult, points: (act.weight * _pointsPerWeight + sw + ck) * mult);
  }

  /// The wake day of the last launch; kept on the phone too, since the newest rows may not reach back that far.
  String? _lastOpenDay() {
    final days = [s.lastOpenWakeDay, env.get('lastOpenWD_$userId')].whereType<String>().where((d) => d.isNotEmpty).toList()..sort();
    return days.lastOrNull;
  }

  List<Launch> _recentOpens(int t) => [for (final r in s.opens) if (r.$1 >= t - _checkWindowMin * minMs) r];

  /// Which roulette nudge a launch right now would trigger on its own (same rules and priority as _maybeRoulette).
  String? _predictAutoNudge(String appKey, String actId) {
    final act = _inv!.activities[actId];
    if (appKey == 'roulette' || act == null) return null; // the roulette itself is never held
    final t = env.now(), before = decayed(t), opens = _recentOpens(t);
    if (act.weight > 0) opens.add((t, appKey));
    final after = _clamp(before + _scoreLaunch(t, appKey, actId, opens).points);
    final streak = _doomActivities.contains(actId) ? s.doomStreak + 1 : 0;
    if (_bandOf(before).$2 != 'frayed' && _bandOf(after).$2 == 'frayed') return 'frayed_roulette';
    if (streak > 0 && streak % _doomStreakLen == 0) return 'doomscroll_roulette';
    return actId != 'going_to_sleep' && _lastOpenDay() != _currentWakeDay() ? 'morning_roulette' : null;
  }

  void openApp(String appKey, String actId, {bool fromCard = false, List<String> seen = const []}) {
    final inv = _inv;
    if (inv == null) return;
    if (!_tapOk('${fromCard ? 'continue' : 'launch'}:$appKey|$actId')) return;
    // a launch with a nudge is held: its card comes first and the app opens from the card's Continue tap
    final held = _pendingNudge(appKey, actId, seen);
    if (held != null) return _holdLaunch(held, appKey, actId, seen);
    final act = inv.activities[actId]!, url = (inv.urlOverrides['$appKey|$actId'] ?? inv.apps[appKey]!.url) as String;
    // roulette modes that copy their own list, wait, then open the site
    final copyList = (inv.roulette['copyLists'] as Map?)?[actId] as String?;
    if (copyList == null) env.openUrl(url, appKey, actId); // an empty url is a log-only launch
    final t = _beginAction('launch', app: appKey, weight: act.weight);
    final before = _settle(t);
    s.opens = _recentOpens(t);
    if (act.weight > 0) s.opens.add((t, appKey)); // calming launches count as neither switching nor checking
    final r = _scoreLaunch(t, appKey, actId, s.opens), points = r.points;
    if (r.sw != 0) s.lastSwitchPenaltyAt = t;
    if (r.ck != 0) s.lastCheckPenaltyAt[appKey] = t;
    s.level = _clamp(before + points);
    s.doomStreak = _doomActivities.contains(actId) ? s.doomStreak + 1 : 0; // any other launch restarts the count
    final wd = _currentWakeDay(); // after _beginAction, so a wake due now has been logged
    final firstOfDay = actId != 'going_to_sleep' && _lastOpenDay() != wd; // a bedtime log doesn't use up the day's first launch
    if (actId != 'going_to_sleep') {
      s.lastOpenWakeDay = wd;
      env.set('lastOpenWD_$userId', wd);
    } else {
      s.lastSleepLogAt = t;
    }
    // prompted check-ins, the first time a burst gets high and at random during active use
    if (!s.highPrompted && before < _promptHighLevel && s.level >= _promptHighLevel) {
      s.highPrompted = true;
      _queuePrompt('prompt_high');
    }
    final activeMin = s.lastLaunchAt == null ? 0 : math.min<num>(30, (t - s.lastLaunchAt!) / minMs);
    if (env.random() < activeMin / _promptRandomEveryMin) _queuePrompt('prompt_random');
    s.lastLaunchAt = t;
    final doomscrolling = s.doomStreak > 0 && s.doomStreak % _doomStreakLen == 0;
    final loggedAt = _log('open', before, s.level, {'command': '$appKey $actId', 'app': appKey, 'activity': actId, 'activity_label': act.label,
      'weight': act.weight, 'points_added': round1(points), 'switch_penalty': round1(r.sw), 'check_penalty': round1(r.ck * r.mult), 'repeat_count': r.repeat, 'url': url});
    env.toast('$appKey: ${points > 0 ? '+' : ''}${jsRound(points)}%${r.sw != 0 ? ' (app-switching penalty)' : ''}${r.ck != 0 ? ' (checking loop)' : ''}'
        '${r.mult > 1 ? ' (late night x${str(r.mult)}: prioritise sleep)' : ''}');
    if (actId != 'going_to_sleep') { // the time spent is costed when you come back or act again
      final ses = s.session = Session(app: appKey, activity: actId, weight: act.weight, mult: r.mult, startedAt: loggedAt, levelAtStart: s.level,
        launchPoints: act.weight * _pointsPerWeight * r.mult, device: deviceId);
      // Back to work continues the work stretch unless you were away 5+ min (or took a break, which cleared work)
      if (_isWorkApp(appKey)) ses.workStart = s.work != null && t - s.work!.endedAt < _workResetGapMin * minMs ? s.work!.min : 0;
      env.set('sessionStart_$userId', '$loggedAt');
    }
    _finishAction(t);
    bool nudged;
    if (copyList != null) {
      _openRoulette(copyList, _copyModeNames[actId] ?? 'Roulette', delayMs: inv.roulette['delayMs'] as int? ?? 0);
      if (firstOfDay && actId == 'roulette_morning') _newNudge('morning_roulette');
      nudged = true;
    } else {
      nudged = _maybeRoulette(before, s.level, doomscrolling: doomscrolling, firstOfDay: firstOfDay, siteOpen: appKey == 'roulette', seen: seen);
    }
    if (!nudged && before <= 50 && s.level > 50) _newNudge('loaded_band');
  }

  // ---------- check-ins ----------
  void submitFeel(FeelCard card, num v) { // big jumps need a yes
    final cur = decayed();
    if ((v - cur).abs() >= _feelConfirmDelta) {
      pendingFeel = (v: v, card: card, cur: cur);
      return render();
    }
    _setFeel(v, false, _feelSource(card));
  }

  void confirmFeel() {
    final p = pendingFeel;
    if (p != null) _setFeel(p.v, true, _feelSource(p.card));
  }

  void cancelFeel() {
    pendingFeel = null;
    render();
  }

  String _feelSource(FeelCard card) => card == FeelCard.self ? 'self' : promptShown ?? 'prompt_random';
  void _setFeel(num v, bool confirmed, String source) {
    if (!_tapOk('feel')) return;
    pendingFeel = null;
    final t = _beginAction('feel'), before = _settle(t);
    s.level = v;
    _log('feel', before, v, {'command': 'feel', 'felt': v, 'computed_level': jsRound(before), 'feel_confirmed': confirmed, 'feel_source': source});
    if (source != 'self') {
      promptShown = null;
      _savePrompt();
    }
    feelSeq++;
    lastFeel = (felt: v, computed: jsRound(before));
    askAccuracy = true;
    _finishAction(t);
    _maybeRoulette(before, v);
  }

  void sendAccuracy(bool ok) {
    final f = lastFeel;
    if (f == null) return;
    env.post('feedback', {'user_id': userId, 'kind': 'accuracy', 'accurate': ok, 'felt': f.felt, 'computed_level': f.computed});
    askAccuracy = false;
    env.toast('Thanks!');
    render();
  }

  bool sendText(String text) {
    final m = text.trim();
    if (m.isEmpty) return false;
    env.post('feedback', {'user_id': userId, 'kind': 'text', 'message': m});
    env.toast('Feedback sent. Thank you!');
    return true;
  }

  // prompts are limited per wake day and spaced out; skipping changes nothing but still counts
  int _promptCount(String day) {
    try {
      final c = jsonDecode(env.get('promptCount_$userId') ?? '{}') as Json;
      return c['day'] == day ? c['n'] : 0;
    } catch (_) {
      return 0;
    }
  }

  bool _promptAllowed(int t) =>
      _promptCount(_currentWakeDay()) < _promptMaxPerDay && t - numOf(env.get('promptLastAt_$userId')) >= _promptMinGapMin * minMs;
  void _queuePrompt(String source) {
    if (promptQueued == null && promptShown == null && _promptAllowed(env.now())) promptQueued = source;
  }

  void _maybeShowPrompt(int t) { // held while a morning card or an unresolved nudge is on screen
    final source = promptQueued;
    if (_acting || source == null || promptShown != null || _morningDue(t)) return;
    if (s.nudge != null && (t - s.nudge!.at) / minMs <= _nudgeWindowMin) return;
    final day = _currentWakeDay();
    promptQueued = null;
    if (!_promptAllowed(t)) return;
    env.set('promptCount_$userId', jsonEncode({'day': day, 'n': _promptCount(day) + 1}));
    env.set('promptLastAt_$userId', '$t');
    promptShown = source;
    promptSeq++;
    _savePrompt();
  }

  void _savePrompt() {
    if (promptShown != null) {
      env.set('promptShown_$userId', jsonEncode({'source': promptShown, 'at': env.now()}));
    } else {
      env.del('promptShown_$userId');
    }
  }

  void skipPrompt() {
    promptShown = null;
    _savePrompt();
    if (pendingFeel?.card == FeelCard.prompt) pendingFeel = null;
    render();
  }

  // ---------- context and the morning card ----------
  void _logContext(String tag, String value, int t) { // context never changes the level; it's for analysis
    final l = decayed(t);
    _log('context', l, l, {'command': 'context', 'tag': tag, 'tag_value': value});
  }

  void tapContext(String tag, [String value = 'yes']) {
    if (!_tapOk('context:$tag:$value')) return;
    final t = _beginAction('context');
    _logContext(tag, value, t);
    env.toast('Noted');
    _finishAction(t);
  }

  void answerMorning(String tag, String value) { // sleep_quality | day_load
    if (!_tapOk('context:$tag:$value')) return;
    final t = _beginAction('morning'); // counts as an action, so it logs the wake if one is due
    _logContext(tag, value, t);
    morningAns[tag] = value;
    if (tag == 'sleep_quality') s.sleepQuality = (day: _currentWakeDay(), value: value);
    if (morningAns.containsKey('sleep_quality') && morningAns.containsKey('day_load')) env.set('morningDone_$userId', _currentWakeDay());
    _finishAction(t);
  }

  void skipMorning() {
    env.set('morningDone_$userId', _currentWakeDay());
    render();
  }

  bool _morningDue(int t) {
    final doneDay = env.get('morningDone_$userId'), ses = s.session;
    // a launch that never closed (a meal logged before bed) must not hide the morning card
    final num? restStart = ses != null ? ses.startedAt : s.restStartAt;
    final resting = restStart != null && pendingSession == null && s.breakStartedAt == null && (ses == null || (t - ses.startedAt) / minMs >= _sleepGapMin);
    final byGap = resting && (t - restStart) / minMs >= _sleepGapMin && doneDay != wakeDayOf(t);
    final byWake = s.lastWakeDay != null && s.lastWakeDay == s.wakeDay && doneDay != s.wakeDay;
    return byGap || byWake;
  }

  // ---------- leaving and coming back ----------
  void leave() => leftAt = env.now();

  /// Coming back to the launcher closes the session started on this phone.
  void comeBack() {
    final t = env.now(), ses = s.session;
    if (ses != null && ses.device == deviceId && leftAt != null && leftAt! >= ses.startedAt) _closeSession(t, 'return');
    _resolveNudge('visible', t); // an expired nudge is logged as "none"
    render();
  }

  // ---------- what the screen shows ----------
  LauncherView view() {
    final t = env.now(), l = decayed(t), c = extraCard, ses = s.session;
    final (_, band, comment) = _bandOf(l);
    final onBreak = s.breakStartedAt != null, breakMin = onBreak ? ((t - s.breakStartedAt!) / minMs).floor() : 0;
    final x = c == null ? null : _extraOf(c.key, c);
    ExtraView? extra;
    if (c != null && x != null) {
      final opens = x['opens'] as String?, did = c.done['opens'] == true, spun = c.done['roulette'] == true, held = c.act.isNotEmpty;
      extra = (text: x['nudge'], hold: held ? '${c.app} is not launched yet.' : null, done: held ? 'Cancel' : 'Done',
        go: held ? (label: 'Continue to ${c.app}', primary: (opens == null || did) && spun) : null,
        open: opens != null ? (label: '${did ? '✓' : '1 ·'} Open $opens', primary: !did) : null, // the next step to take is the filled button
        roulette: (label: '${spun ? '✓' : opens != null ? '2 ·' : ''} ${x['rouletteLabel'] ?? 'Open roulette (copies the list)'}'.trim(), primary: (opens == null || did) && !spun));
    }
    final sinceBreak = _minsSinceBreak();
    return LauncherView(level: l, pct: jsRound(l), band: band, comment: comment, onBreak: onBreak,
      since: onBreak ? 'On a break · $breakMin min'
          : ses != null && (t - ses.startedAt) / minMs <= _sessionMaxMin ? 'In ${ses.app} · ${((t - ses.startedAt) / minMs).floor()} min'
          : s.lastBreakAt != null ? '$sinceBreak min since last break' : 'No break yet ($sinceBreak min since you started)',
      breakLabel: onBreak ? 'End break · $breakMin min · Counts up to $restCapMin min. Full effect at $breakFullMin min.' : 'Take a break',
      roulette: band == 'frayed' || _showRoulette,
      sessionQuestion: pendingSession == null ? null : 'How long were you on ${pendingSession!.snap.app}?',
      morning: _morningDue(t), morningAns: morningAns, prompt: promptShown != null, extra: extra,
      accuracyQuestion: askAccuracy && lastFeel != null ? 'The app estimated ${lastFeel!.computed}% and you said ${str(lastFeel!.felt)}%. Was the estimate:' : null);
  }
}
