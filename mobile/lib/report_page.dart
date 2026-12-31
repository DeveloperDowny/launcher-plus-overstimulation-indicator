import 'package:material_ui/material_ui.dart';

import 'app_model.dart';
import 'backend.dart';
import 'charts.dart';
import 'js.dart';
import 'report.dart';
import 'theme.dart';

/// The day report, computed on the phone from its own copy of the history: always up to date, with or without a connection.
class ReportPage extends StatefulWidget {
  final AppModel model;
  const ReportPage(this.model, {super.key});
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  Report? _rep;
  String? _day, _savedDay;
  AppModel get model => widget.model;

  @override
  void initState() {
    super.initState();
    _load().then((_) async { // show what is on the phone at once, then what other devices logged
      await model.refresh();
      if (mounted && !model.offline) await _load();
    });
  }

  Future<void> _load() async {
    final user = model.user;
    if (user == null) return;
    final rows = await model.store.since(user, model.now() - Backend.historyDays * dayMs);
    if (!mounted) return;
    setState(() {
      _rep = Report(user, model.inventory, rows, model.now);
      if (!_rep!.days.containsKey(_day)) _day = _rep!.days.keys.lastOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rep = _rep, day = _day;
    return Scaffold(
      appBar: AppBar(title: const Text('Day report'), backgroundColor: context.pal.bg),
      body: SafeArea(
        child: rep == null ? const SizedBox.shrink()
            : day == null ? const Center(child: Text('No data in the last 60 days.'))
            : RefreshIndicator(
                onRefresh: () async {
                  await model.refresh();
                  await _load();
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _sections(context, rep, rep.analysisFor(day))),
                ),
              ),
      ),
    );
  }

  List<Widget> _sections(BuildContext context, Report rep, Json a) {
    final Json s = a['summary'];
    final today = wakeDayOf(model.now()), wake = s['wake'], saved = _savedDay == a['day'];
    final moments = rep.keyMoments(a);
    Widget bullets(List<String> items) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
          for (final t in items) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: Text(t))])
        ]);
    return [
      DropdownButton<String>(key: const Key('day'), value: _day, isExpanded: true, underline: const SizedBox.shrink(), onChanged: (k) => setState(() => _day = k),
        items: [for (final k in rep.days.keys.toList().reversed) DropdownMenuItem(value: k, child: Text('${fmtDay(k)}${k == today ? ' (today)' : ''}'))]),
      Muted('4 AM to 4 AM · first use ${fmtT(s['firstUse'])}, last ${fmtT(s['lastUse'])}${s['inProgress'] ? ' · day still in progress' : ''}'
          '${wake != null ? ' · woke ${fmtT(wake['t'])} after ${fmtMin(wake['sleepMinutes'])}' : ''}'),
      const SizedBox(height: 10),
      _Tiles(rep, a),
      const Heading('Timeline'),
      Panel(child: Timeline(rep, a, key: ValueKey('tl ${a['day']}'))),
      const Heading('Time in each band'),
      Panel(child: _BandBars(a['bandMinutes'])),
      const Heading('Dimensions'),
      Panel(child: _Dimensions(rep, a)),
      const Heading('Points by hour'),
      Panel(child: HourChart(rowsOf(a['byHour']), key: ValueKey('hours ${a['day']}'))),
      const Heading('By app'),
      Panel(child: _Apps(rowsOf(a['byApp']))),
      const Heading('Check-ins: felt vs tracker'),
      Panel(child: _Feels(rowsOf(a['feels']))),
      const Heading('Key moments'),
      Panel(child: moments.isEmpty ? const Muted('Nothing stood out.') : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        for (final m in moments) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 76, child: Text(fmtT(m['t']), style: TextStyle(color: context.pal.ink2))), Expanded(child: Text(m['text']))]),
      ])),
      const Heading('Takeaways'),
      Panel(child: bullets(rep.takeaways(a))),
      const Heading('Nudges'),
      Panel(child: _Nudges(rowsOf(a['nudges']))),
      const Heading('Logging problems'),
      Panel(child: bullets(List<String>.from(a['problems']))),
      const SizedBox(height: 4),
      WideButton(saved ? 'Saved for the website' : 'Save this analysis', onTap: saved ? null : () {
        model.saveAnalysis(a);
        setState(() => _savedDay = a['day']);
        model.toast(model.offline ? "It will be saved when you're back online." : 'Saved. The website shows it too.');
      }),
      const Padding(padding: EdgeInsets.only(top: 6), child: Muted('This page is always computed from the latest data. Saving keeps a copy for the website, where you can also compare days.')),
    ];
  }
}

class _Tiles extends StatelessWidget {
  final Report rep;
  final Json a;
  const _Tiles(this.rep, this.a);
  static String _s(num n) => n > 1 ? 's' : '';

  @override
  Widget build(BuildContext context) {
    final Json s = a['summary'], b = s['bands'], q = rep.quad2Of(a);
    final peak = s['peak'], w = s['work'];
    final num qTotal = q['measured'] + q['assumed'];
    final blocks = w == null ? const <Json>[] : rowsOf(w['blocks']), most = rowsOf(q['apps']).take(3).map((x) => '${x['app']} ${fmtMin(x['measured'] + x['assumed'])}').join(', ');
    final int n = q['launches'], assumed = s['assumedSessions'];
    final tiles = <(String, String, String)>[
      ('Launches', '${s['launches']}', s['backToWork'] > 0 ? '+${s['backToWork']} Back to work (not counted)' : ''),
      ('Net launch points', str(s['net']), '${str(s['added'])} added · ${str((s['removed'] as num).abs())} removed'),
      ('After glance refunds', str(s['effective']), '${str(s['glance'])} refunded'),
      ('Peak level', peak == null ? '–' : str(peak['level']), peak == null ? '' : '${fmtT(peak['t'])} · ${bandOf(peak['level'])}'),
      ('Time in apps', fmtMin(s['timeInApps']), s['timeInAppsAssumed'] > 0 ? "measured · + ${fmtMin(s['timeInAppsAssumed'])} assumed ($assumed session${_s(assumed)} whose end wasn't seen)" : 'measured'),
      ('Office work', w == null ? '–' : fmtMin(w['minutes']),
        w == null ? 'No Back to work logged' : '${blocks.length} Back to work block${_s(blocks.length)}${w['assumed'] > 0 ? ' · ${fmtMin(w['assumed'])} assumed' : ''}'),
      ('Quad 2 time', qTotal > 0 ? fmtMin(qTotal) : '–', n == 0 ? 'none launched in quad 2 mode'
          : '$n launch${n > 1 ? 'es' : ''} in quad 2 mode${q['assumed'] > 0 ? ' · ${fmtMin(q['assumed'])} assumed' : ''}${most.isEmpty ? '' : ' · most: $most'}'),
      ('Work started', w == null ? '–' : fmtT(w['start']), w == null ? '' : 'first Back to work'),
      ('Work ended', w == null ? '–' : fmtT(w['end']), w == null ? '' : blocks.last['kind'] == 'ongoing' ? 'still at work' : 'end of the last Back to work'),
      ('Frayed launches', '${b['frayed']}', '${b['loaded']} loaded · ${b['steady']} steady · ${b['calm']} calm'),
      ('Idle breaks', '${s['idleBreaks']}', '${s['idleCapped']} hit the 30-min cap · ${s['manualBreaks']} manual'),
      ('Check-ins', '${s['checkins']}', s['checkinGap'] != null ? 'mean gap ${str(s['checkinGap'])} points' : 'none today'),
      ('Nudges followed', '${s['nudgesFollowed']}/${s['nudges']}', s['nudgesOpen'] > 0 ? '${s['nudgesOpen']} still open' : ''),
      ('Dimensions', '${s['dimsDone']}/${dimensions.length}', ''),
    ];
    final p = context.pal;
    Widget tile((String, String, String) t) => Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.card, border: Border.all(color: p.line), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.$1, style: TextStyle(fontSize: 12, color: p.ink2)),
            Text(t.$2, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w600, height: 1.2)),
            if (t.$3.isNotEmpty) Muted(t.$3, size: 12),
          ]));
    return LayoutBuilder(builder: (context, box) {
      final cols = (box.maxWidth / 170).floor().clamp(2, 5);
      return Column(spacing: 8, children: [
        for (var i = 0; i < tiles.length; i += cols)
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
            for (var j = i; j < i + cols; j++) Expanded(child: j < tiles.length ? tile(tiles[j]) : const SizedBox.shrink())]))
      ]);
    });
  }
}

/// A plain table: the first column on the left, numbers on the right.
class _Table extends StatelessWidget {
  final List<String> head;
  final List<List<Widget>> rows;
  final Set<int> left;
  final Map<int, TableColumnWidth> widths;
  const _Table(this.head, this.rows, {this.left = const {0}, this.widths = const {0: FlexColumnWidth()}});
  @override
  Widget build(BuildContext context) {
    Widget cell(int i, Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), child: Align(alignment: left.contains(i) ? Alignment.centerLeft : Alignment.centerRight, child: w));
    return DefaultTextStyle.merge(style: const TextStyle(fontSize: 13), child: Table(columnWidths: widths, defaultColumnWidth: const IntrinsicColumnWidth(), defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: BorderSide(color: context.pal.grid)), children: [
        TableRow(children: [for (final (i, h) in head.indexed) cell(i, Text(h, style: TextStyle(fontWeight: FontWeight.w600, color: context.pal.ink2)))]),
        for (final r in rows) TableRow(children: [for (final (i, w) in r.indexed) cell(i, w)]),
      ]));
  }
}

class _BandBars extends StatelessWidget {
  final Json minutes;
  const _BandBars(this.minutes);
  @override
  Widget build(BuildContext context) {
    final total = sum(bandNames, (b) => minutes[b]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Muted('${fmtMin(total)} between first and last use'),
      const SizedBox(height: 6),
      if (total > 0) SizedBox(height: 22, child: Row(spacing: 2, children: [
        for (final b in bandNames) if (minutes[b] > 0) Expanded(flex: minutes[b], child: DecoratedBox(decoration: BoxDecoration(color: context.pal.chartBand(b), borderRadius: BorderRadius.circular(4)), child: const SizedBox.expand())),
      ])),
      const SizedBox(height: 6),
      _Table(const ['Band', 'Time', 'Share'], [
        for (final b in bandNames) [Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [Swatch(context.pal.chartBand(b)), Text(b)]), Text(fmtMin(minutes[b])),
          Text(total > 0 ? '${jsRound(100 * (minutes[b] as num) / total)}%' : '–')]
      ]),
    ]);
  }
}

class _Dimensions extends StatelessWidget {
  final Report rep;
  final Json a;
  const _Dimensions(this.rep, this.a);

  static Widget _box(BuildContext context, bool done, {double size = 22}) => Container(width: size, height: size, alignment: Alignment.center,
        decoration: BoxDecoration(color: done ? context.pal.calm : null, border: Border.all(width: 2, color: done ? context.pal.calm : context.pal.axis), borderRadius: BorderRadius.circular(6)),
        child: done ? Icon(Icons.check, size: size - 6, color: Colors.white) : null);

  @override
  Widget build(BuildContext context) {
    final all = rep.days.keys.where((k) => k.compareTo(a['day']) <= 0).toList(), days = all.sublist(all.length > 7 ? all.length - 7 : 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final d in rowsOf(a['dims']))
        Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: MergeSemantics(child: Row(spacing: 10, children: [
          Semantics(label: d['done'] ? 'done' : 'not done', child: _box(context, d['done'])),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${d['name']} dimension${d['done'] ? ' done' : ''}'),
            Muted('${d['what']}${d['need'] > 1 ? ' · ${d['count']} of ${d['need']}${d['key'] == 'social' ? ' messages' : ''}${d['calls'] > 0 ? ' · ${d['calls']} call${d['calls'] > 1 ? 's' : ''}' : ''}' : d['count'] > 0 ? ' · ${d['count']}×' : ''}'),
          ])),
        ]))),
      const SizedBox(height: 8),
      const Muted('Last 7 days'),
      Table(columnWidths: const {0: IntrinsicColumnWidth()}, defaultVerticalAlignment: TableCellVerticalAlignment.middle, children: [
        TableRow(children: [const SizedBox.shrink(), for (final k in days) Center(child: Muted(weekdayLetter(k), size: 11))]),
        for (final (i, dim) in dimensions.indexed)
          TableRow(children: [
            Padding(padding: const EdgeInsets.only(right: 8), child: Muted(dim.name, size: 12)),
            for (final k in days)
              () {
                final bool done = rep.analysisFor(k)['dims'][i]['done'];
                return Semantics(label: '${dim.name}, ${fmtDay(k)}: ${done ? 'done' : 'not done'}', child: Container(height: 18, margin: const EdgeInsets.all(1.5), alignment: Alignment.center,
                  decoration: BoxDecoration(color: done ? context.pal.calm : context.pal.grid, borderRadius: BorderRadius.circular(4)), child: done ? const Icon(Icons.check, size: 13, color: Colors.white) : null));
              }()
          ]),
      ]),
    ]);
  }
}

class _Apps extends StatelessWidget {
  final List<Json> apps;
  const _Apps(this.apps);
  static String _time(Json x) => x['minutes'] > 0 || x['assumed'] != null
      ? [if (x['minutes'] > 0) fmtMin(x['minutes']), if (x['assumed'] != null) '${fmtMin(x['assumed'])} assumed'].join(' + ')
      : x['noSession'] > 0 ? 'not logged' : '~0';
  @override
  Widget build(BuildContext context) {
    if (apps.isEmpty) return const Muted('No launches this day.');
    final top = apps.fold<num>(1, (m, x) => (x['net'] as num).abs() > m ? (x['net'] as num).abs() : m);
    return _Table(const ['App', '', 'Net', 'Launches', 'Time'], widths: const {0: FlexColumnWidth(3), 1: FlexColumnWidth(2), 4: FlexColumnWidth(2.6)}, left: const {0, 1}, [
      for (final x in apps) [
        Text(x['app']),
        FractionallySizedBox(widthFactor: ((x['net'] as num).abs() / top).clamp(.03, 1), child: Container(height: 10, decoration: BoxDecoration(color: context.pal.kind(x['net']), borderRadius: const BorderRadius.horizontal(right: Radius.circular(4))))),
        Text(signed(x['net'])), Text('${x['launches']}'), Text(_time(x), textAlign: TextAlign.right),
      ]
    ]);
  }
}

class _Feels extends StatelessWidget {
  final List<Json> feels;
  const _Feels(this.feels);
  @override
  Widget build(BuildContext context) => feels.isEmpty ? const Muted('No check-ins this day.') : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FeelChart(feels),
        const Muted('Dots above the line: you felt more than the tracker said; below: less.'),
        _Table(const ['Time', 'Felt', 'Tracker', 'Gap', 'Source'], [
          for (final f in feels) [Text(fmtT(f['t'])), Text(str(f['felt'])), Text(str(f['computed'])), Text(signed(f['gap'], 0)), Text('${f['source']}'.replaceAll('_', ' '))]
        ]),
      ]);
}

class _Nudges extends StatelessWidget {
  final List<Json> nudges;
  const _Nudges(this.nudges);
  @override
  Widget build(BuildContext context) => nudges.isEmpty ? const Muted('No nudges this day.') : _Table(const ['Time', 'Reason', 'Outcome'], left: const {0, 1, 2}, widths: const {1: FlexColumnWidth(), 2: FlexColumnWidth()}, [
        for (final n in nudges) [Text(fmtT(n['t'])), Text('${n['reason']}'.replaceAll('_', ' ')),
          Text('${Report.followed(n['outcome']) ? '✓ followed: ' : ''}${n['outcome']}${n['responseMin'] != null ? ' · ${str(n['responseMin'])} min' : ''}')]
      ]);
}
