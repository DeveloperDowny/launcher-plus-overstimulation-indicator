// The report's charts, drawn like the website's. Tap or drag on a chart for the details of that moment, shown under it.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'js.dart';
import 'report.dart';
import 'theme.dart';

class Swatch extends StatelessWidget {
  final Color color;
  const Swatch(this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2), border: Border.all(color: context.pal.line, width: .5)));
}

class _Legend extends StatelessWidget {
  final List<(Widget, String)> items;
  const _Legend(this.items);
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 4, children: [
        for (final (mark, text) in items) Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [mark, Text(text, style: TextStyle(fontSize: 12, color: context.pal.ink2))])
      ]);
}

class _Mark extends StatelessWidget {
  final num weight;
  const _Mark(this.weight);
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(12, 12), painter: _MarkPainter(weight, context.pal.kind(weight)));
}

class _MarkPainter extends CustomPainter {
  final num weight;
  final Color color;
  const _MarkPainter(this.weight, this.color);
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(_marker(weight, 6, 6), Paint()..color = color);
  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

/// Up triangle: stimulating; down: calming; diamond: neutral.
Path _marker(num w, double x, double y, [double r = 5]) => w > 0
    ? (Path()..moveTo(x, y - r)..lineTo(x + r, y + r * .8)..lineTo(x - r, y + r * .8)..close())
    : w < 0 ? (Path()..moveTo(x, y + r)..lineTo(x + r, y - r * .8)..lineTo(x - r, y - r * .8)..close())
    : (Path()..moveTo(x, y - r)..lineTo(x + r, y)..lineTo(x, y + r)..lineTo(x - r, y)..close());

enum _Anchor { start, middle, end }

/// y is the middle of the text.
void _text(Canvas canvas, String text, double x, double y, Color color, [_Anchor anchor = _Anchor.start]) {
  final t = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: 11, fontFamily: 'Roboto', color: color)), textDirection: TextDirection.ltr)..layout();
  t.paint(canvas, Offset(switch (anchor) { _Anchor.start => x, _Anchor.middle => x - t.width / 2, _Anchor.end => x - t.width }, y - t.height / 2));
  t.dispose();
}

// ---------- timeline ----------
class Timeline extends StatefulWidget {
  final Report rep;
  final Json a;
  const Timeline(this.rep, this.a, {super.key});
  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> {
  bool _full = false, _table = false;
  num? _at; // the tapped moment
  Json get a => widget.a;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final Json s = a['summary'];
    final num start = a['start'], end = a['end'];
    final num x0 = _full ? start : math.max(start, s['firstUse'] - 15 * minMs);
    final num x1 = _full ? end : math.min(end, math.max<num>(s['lastUse'] + 15 * minMs, x0 + 2 * hourMs));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Legend([
        for (final b in bandNames) (Swatch(p.chartBand(b)), b),
        (const _Mark(1), 'stimulating launch'), (const _Mark(-1), 'calming'), (const _Mark(0), 'neutral / log'), (Swatch(p.work), 'office work'), (Swatch(p.night), 'late night ×1.5'),
      ]),
      Row(children: [Checkbox(value: _full, visualDensity: VisualDensity.compact, onChanged: (v) => setState(() => _full = v!)), const Muted('Full 24 h')]),
      LayoutBuilder(builder: (context, box) {
        final width = math.max(box.maxWidth, (x1 - x0) / hourMs * 45), painter = _TimelinePainter(widget.rep, a, x0, x1, _at, p);
        void pick(Offset o) => setState(() => _at = painter.timeAt(o.dx, width).clamp(x0, x1));
        return SingleChildScrollView(scrollDirection: Axis.horizontal, child: GestureDetector(onTapDown: (d) => pick(d.localPosition),
          child: Semantics(label: 'Overstimulation level over the day', child: CustomPaint(size: Size(width, _TimelinePainter.height), painter: painter))));
      }),
      if (_at == null) const Muted('Tap the chart for details.', size: 12) else _Details(widget.rep, a, _at!, (x1 - x0) / 40),
      TextButton(onPressed: () => setState(() => _table = !_table), child: Text(_table ? 'Hide the table' : 'Show every launch as a table')),
      if (_table) for (final o in rowsOf(a['launches']))
        Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          SizedBox(width: 66, child: Muted(fmtT(o['t']))),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o['app']), Muted('${o['mode'] == 'default' ? '' : '${o['mode']} · '}${o['label']}${o['session'] != null ? ' · in app ${fmtMin(o['session']['minutes'])}' : ''}')])),
          Text('${signed(o['points'])}\n${str(o['before'])} → ${str(o['after'])}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13)),
        ])),
    ]);
  }
}

class _TimelinePainter extends CustomPainter {
  static const l = 30.0, r = 58.0, top = 8.0, plot = 230.0, lane = 14.0, height = top + plot + 8 + lane * 3 + 10 + 22;
  final Report rep;
  final Json a;
  final num x0, x1;
  final num? at;
  final Palette p;
  const _TimelinePainter(this.rep, this.a, this.x0, this.x1, this.at, this.p);

  num timeAt(double dx, double width) => x0 + (dx - l) / (width - l - r) * (x1 - x0);
  static double y(num v) => top + plot - v / 100 * plot;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, right = w - r;
    double x(num t) => l + (t - x0) / (x1 - x0) * (w - l - r);
    double cx(num t) => x(t).clamp(l, right).toDouble();
    final num start = a['start'];
    for (var d = -1; d < 2; d++) { // late night: 10 PM to 5 AM
      final s = local(start + d * dayMs), n0 = DateTime(s.year, s.month, s.day, 22).millisecondsSinceEpoch, lo = cx(n0), hi = cx(n0 + 7 * hourMs);
      if (hi > lo) canvas.drawRect(Rect.fromLTRB(lo, top, hi, top + plot), Paint()..color = p.night);
    }
    for (final v in [0, 25, 50, 75, 100]) {
      canvas.drawLine(Offset(l, y(v)), Offset(right, y(v)), Paint()..color = v == 0 ? p.axis : p.grid);
      _text(canvas, '$v', l - 6, y(v), p.muted, _Anchor.end);
    }
    for (final (i, name) in bandNames.indexed) {
      canvas.drawRRect(RRect.fromLTRBR(right + 6, y(25 * (i + 1)) + 2, right + 10, y(25 * i) - 2, const Radius.circular(2)), Paint()..color = p.chartBand(name));
      _text(canvas, name, right + 14, (y(25 * (i + 1)) + y(25 * i)) / 2, p.ink2);
    }
    final hours = (x1 - x0) / hourMs, step = hours > 14 ? 2 : 1;
    for (num t = start; t <= x1; t += hourMs) { // the day starts at 4 AM local time, so these are full local hours
      if (t < x0 || local(t).hour % step != 0) continue;
      canvas.drawLine(Offset(x(t), top + plot), Offset(x(t), top + plot + 4), Paint()..color = p.axis);
      _text(canvas, fmtHour(t), x(t), height - 10, p.muted, _Anchor.middle);
    }
    final pts = [for (final q in curveOf(a)) if (q.$1 >= x0 - hourMs && q.$1 <= x1 + hourMs) q];
    if (pts.isNotEmpty) {
      final line = Path()..moveTo(x(pts.first.$1), y(pts.first.$2));
      for (final q in pts.skip(1)) {
        line.lineTo(x(q.$1), y(q.$2));
      }
      final area = Path.from(line)..lineTo(x(pts.last.$1), y(0))..lineTo(x(pts.first.$1), y(0))..close();
      for (final (i, name) in bandNames.indexed) { // the area takes each band's colour inside that band
        canvas..save()..clipRect(Rect.fromLTRB(l, y(25 * (i + 1)), right, y(25 * i)))..drawPath(area, Paint()..color = p.chartBand(name).withValues(alpha: .42))..restore();
      }
      canvas..save()..clipRect(Rect.fromLTRB(l, 0, right, height))
        ..drawPath(line, Paint()..color = p.text..style = PaintingStyle.stroke..strokeWidth = 1.6..strokeJoin = StrokeJoin.round)..restore();
    }
    for (final o in rowsOf(a['launches'])) {
      if (o['t'] < x0 || o['t'] > x1 || o['after'] == null) continue;
      final m = _marker(o['weight'], x(o['t']), y(o['after']));
      canvas..drawPath(m, Paint()..color = p.card..style = PaintingStyle.stroke..strokeWidth = 3)..drawPath(m, Paint()..color = p.kind(o['weight']));
    }
    const laneY = top + plot + 8;
    void bar(int n, num from, num to, Color color) {
      if (to < x0 || from > x1) return;
      final xa = cx(from);
      canvas.drawRRect(RRect.fromLTRBR(xa, laneY + lane * n + 1, math.max(xa + 2, cx(to)), laneY + lane * (n + 1) - 2, const Radius.circular(2)), Paint()..color = color);
    }

    for (final (i, name) in const ['app', 'rest', 'work'].indexed) {
      _text(canvas, name, l - 4, laneY + lane * (i + .5), p.muted, _Anchor.end);
    }
    for (final s in rowsOf(a['sessions'])) {
      if (rep.isApp(s['app'])) bar(0, s['start'], s['end'], p.kind(s['weight']).withValues(alpha: .85));
    }
    for (final e in rowsOf(a['rests'])) {
      final num t = e['t'], from = t - e['minutes'] * minMs;
      bar(1, from, t, p.calm.withValues(alpha: .25));
      bar(1, from, from + (e['credited'] ?? e['minutes']) * minMs, p.calm.withValues(alpha: .8)); // the part that counted
    }
    for (final b in rowsOf(a['summary']['work']?['blocks'] ?? const [])) {
      bar(2, b['start'], b['end'], p.work.withValues(alpha: b['kind'] == 'assumed' ? .35 : .85));
    }
    if (at != null) canvas.drawLine(Offset(cx(at!), top), Offset(cx(at!), laneY + lane * 3), Paint()..color = p.ink2);
  }

  @override
  bool shouldRepaint(_TimelinePainter old) => old.a != a || old.x0 != x0 || old.x1 != x1 || old.at != at || old.p != p;
}

/// What was going on around the tapped moment.
class _Details extends StatelessWidget {
  final Report rep;
  final Json a;
  final num t, near;
  const _Details(this.rep, this.a, this.t, this.near);
  @override
  Widget build(BuildContext context) {
    final lv = levelAt(curveOf(a), t), lines = <(String, String)>[];
    final wb = rowsOf(a['summary']['work']?['blocks'] ?? const []).firstOrNullWhere((x) => t >= x['start'] && t <= x['end']);
    if (wb != null) lines.add(('Office work · ${fmtMin(wb['minutes'])}', '${fmtT(wb['start'])}–${fmtT(wb['end'])} · ${wb['kind']}'));
    final r = rowsOf(a['rests']).firstOrNullWhere((x) => t >= x['t'] - x['minutes'] * minMs && t <= x['t']);
    if (r != null) {
      lines.add(('${switch (r['kind']) { 'auto_break' => 'Idle break', 'wake' => 'Sleep', _ => 'Break' }} · ${fmtMin(r['minutes'])}',
        '${r['credited'] != null ? '${fmtMin(r['credited'])} credited${r['capped'] ? ' (capped)' : ''} · ' : ''}level ${str(r['before'])} → ${str(r['after'])}'));
    }
    final launches = [for (final o in rowsOf(a['launches'])) if ((o['t'] - t).abs() <= near) o];
    for (final o in launches.take(6)) {
      final ses = o['session'];
      lines.add(('${o['app']} · ${o['mode'] == 'default' ? 'default' : 'mode ${o['mode']}'}',
        '${fmtT(o['t'])} · ${o['label']}\n${signed(o['points'])} points (weight ${str(o['weight'])}) · level ${str(o['before'])} → ${str(o['after'])}'
            '${o['sw'] > 0 ? ' · switching +${str(o['sw'])}' : ''}${o['ck'] > 0 ? ' · checking loop +${str(o['ck'])}' : ''}'
            '${ses == null ? '' : "\nin app ${fmtMin(ses['minutes'])} (${ses['endedBy'] == 'default' ? "assumed: the end wasn't seen" : ses['endedBy']})${ses['refund'] > 0 ? ' · glance refund ${str(ses['refund'])}' : ''}"}'));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
      Text('${fmtT(t)}${lv == null ? '' : ' · level ${jsRound(lv)} (${bandOf(lv)})'}', style: const TextStyle(fontWeight: FontWeight.w700)),
      for (final (title, text) in lines) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title), Muted(text)]),
      if (launches.length > 6) Muted('+${launches.length - 6} more launches here'),
    ]);
  }
}

// ---------- points by hour ----------
class HourChart extends StatefulWidget {
  final List<Json> hours;
  const HourChart(this.hours, {super.key});
  @override
  State<HourChart> createState() => _HourChartState();
}

class _HourChartState extends State<HourChart> {
  int? _i;
  @override
  Widget build(BuildContext context) {
    final p = context.pal, h = _i == null ? null : widget.hours[_i!];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
      _Legend([(Swatch(p.added), 'points added'), (Swatch(p.removed), 'points removed (calming)')]),
      LayoutBuilder(builder: (context, box) {
        final width = math.max(box.maxWidth, 24 * 30.0);
        return SingleChildScrollView(scrollDirection: Axis.horizontal, child: GestureDetector(
          onTapDown: (d) => setState(() => _i = ((d.localPosition.dx - _HourPainter.l) / ((width - _HourPainter.l - 8) / 24)).floor().clamp(0, 23)),
          child: Semantics(label: 'Launch points by hour', child: CustomPaint(size: Size(width, _HourPainter.height), painter: _HourPainter(widget.hours, _i, p)))));
      }),
      if (h == null) const Muted('Tap an hour for details.', size: 12)
      else Text('${fmtT(h['t'])}–${fmtT(h['t'] + hourMs)}: ${signed(h['net'])} net points'
          '${h['added'] > 0 && h['removed'] < 0 ? ' (${signed(h['added'])} added, ${signed(h['removed'])} removed)' : ''} · ${h['launches']} launches · peak ${h['peak'] == null ? '–' : str(h['peak'])} · ${fmtMin(h['minutes'])} in apps'),
    ]);
  }
}

class _HourPainter extends CustomPainter {
  static const l = 34.0, top = 10.0, plot = 170.0, height = top + plot + 22;
  final List<Json> hours;
  final int? selected;
  final Palette p;
  const _HourPainter(this.hours, this.selected, this.p);
  @override
  void paint(Canvas canvas, Size size) {
    final up = hours.fold<num>(10, (m, h) => math.max(m, h['added'])), down = hours.fold<num>(5, (m, h) => math.max(m, -h['removed']));
    double y(num v) => top + (up - v) / (up + down) * plot;
    final bw = (size.width - l - 8) / 24;
    if (selected != null) canvas.drawRect(Rect.fromLTWH(l + selected! * bw, top, bw, plot), Paint()..color = p.night);
    for (final v in [up, jsRound(up / 2), 0, -down]) {
      canvas.drawLine(Offset(l, y(v)), Offset(size.width - 8, y(v)), Paint()..color = v == 0 ? p.axis : p.grid);
      _text(canvas, '${jsRound(v)}', l - 5, y(v), p.muted, _Anchor.end);
    }
    for (final (i, h) in hours.indexed) {
      final x = l + i * bw + 2, w = bw - 4;
      if (h['added'] > 0) canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(x, y(h['added']), x + w, y(0)), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)), Paint()..color = p.added);
      if (h['removed'] < 0) canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(x, y(0), x + w, y(h['removed'])), bottomLeft: const Radius.circular(4), bottomRight: const Radius.circular(4)), Paint()..color = p.removed);
      if (i.isEven) _text(canvas, fmtHour(h['t']), x + w / 2, height - 10, p.muted, _Anchor.middle);
    }
  }

  @override
  bool shouldRepaint(_HourPainter old) => old.hours != hours || old.selected != selected || old.p != p;
}

// ---------- check-ins ----------
class FeelChart extends StatelessWidget {
  final List<Json> feels;
  const FeelChart(this.feels, {super.key});
  @override
  Widget build(BuildContext context) => Semantics(label: 'Check-ins: tracker against felt', child: CustomPaint(size: const Size(258, 262), painter: _FeelPainter(feels, context.pal)));
}

class _FeelPainter extends CustomPainter {
  final List<Json> feels;
  final Palette p;
  const _FeelPainter(this.feels, this.p);
  @override
  void paint(Canvas canvas, Size size) {
    const s = 220.0, m = 28.0;
    double x(num v) => m + v / 100 * s;
    double y(num v) => s - v / 100 * s + 8;
    for (final v in [0, 25, 50, 75, 100]) {
      canvas.drawLine(Offset(x(0), y(v)), Offset(x(100), y(v)), Paint()..color = v == 0 ? p.axis : p.grid);
      _text(canvas, '$v', m - 5, y(v), p.muted, _Anchor.end);
      _text(canvas, '$v', x(v), s + 20, p.muted, _Anchor.middle);
    }
    canvas.drawLine(Offset(x(0), y(0)), Offset(x(100), y(100)), Paint()..color = p.axis);
    _text(canvas, 'tracker →', x(100), s + 34, p.muted, _Anchor.end);
    _text(canvas, 'felt ↑', x(0) + 4, y(100) + 10, p.muted);
    for (final f in feels) {
      final c = Offset(x(numOf(f['computed'])), y(f['felt']));
      canvas..drawCircle(c, 6, Paint()..color = p.card)..drawCircle(c, 5, Paint()..color = p.text);
    }
  }

  @override
  bool shouldRepaint(_FeelPainter old) => old.feels != feels || old.p != p;
}
