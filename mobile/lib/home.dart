import 'package:material_ui/material_ui.dart';

import 'app_model.dart';
import 'engine.dart';
import 'help_page.dart';
import 'inventory.dart';
import 'js.dart';
import 'report_page.dart';
import 'theme.dart';

/// The launcher: the website's main screen, in the same order.
class HomePage extends StatelessWidget {
  final AppModel model;
  const HomePage(this.model, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListenableBuilder(
                listenable: Listenable.merge([model, model.engine]),
                builder: (context, _) {
                  final engine = model.engine;
                  if (engine == null) return const SizedBox.shrink();
                  final v = engine.view();
                  return SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 72), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (model.diag != null) _Diag(model),
                    _TopBar(model),
                    if (v.sessionQuestion != null) _SessionQuestion(engine, v.sessionQuestion!),
                    if (v.morning) _Morning(engine, v.morningAns),
                    if (v.extra != null) _HeldCard(engine, v.extra!),
                    if (v.prompt) Panel(key: const Key('prompt'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('How do you feel right now?', style: TextStyle(fontWeight: FontWeight.w700)),
                      _Feel(engine, FeelCard.prompt, key: ValueKey(engine.promptSeq)),
                    ])),
                    const Heading('Your level'),
                    _Level(engine, v),
                    const Heading('How do you feel right now?'),
                    Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _Feel(engine, FeelCard.self),
                      if (v.accuracyQuestion != null) ...[
                        const SizedBox(height: 10),
                        Muted(v.accuracyQuestion!),
                        Chips([Pill('Close enough', onTap: () => engine.sendAccuracy(true)), Pill('Way off', onTap: () => engine.sendAccuracy(false))]),
                      ],
                    ])),
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: WideButton(v.breakLabel, key: const Key('breakBtn'), color: context.pal.calm, onTap: engine.takeBreak)),
                    Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Muted('Right now I…'),
                      Chips([for (final (tag, label) in _context) Pill(label, onTap: () => engine.tapContext(tag))]),
                    ])),
                    const Heading('Launch'),
                    if (engine.inventory != null) _Search(engine, engine.inventory!),
                    const Heading('Feedback'),
                    _Feedback(engine),
                  ]));
                },
              ),
            ),
          ),
        ),
      );
}

const _context = [('meal', 'Ate a meal'), ('caffeine', 'Had caffeine'), ('with_people', 'Am with people'), ('alone', 'Am alone'), ('stress', 'Am stressed'),
  ('exercise', 'Exercised'), ('outside', 'Am outside')];

class _Diag extends StatelessWidget {
  final AppModel model;
  const _Diag(this.model);
  @override
  Widget build(BuildContext context) => Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(color: const Color(0xfffef2f2), border: Border.all(color: const Color(0xfffecaca)), borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Expanded(child: Text(model.diag!, style: const TextStyle(color: Color(0xff991b1b), fontSize: 14))),
          IconButton(tooltip: 'Dismiss', onPressed: model.clearDiag, icon: const Icon(Icons.close, size: 18, color: Color(0xff991b1b))),
        ]));
}

class _TopBar extends StatelessWidget {
  final AppModel model;
  const _TopBar(this.model);

  Future<void> _switch(BuildContext context) async {
    final sure = model.waiting == 0 || await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Switch ID?'),
      content: Text("${model.waiting} thing${model.waiting > 1 ? 's' : ''} you logged ${model.waiting > 1 ? "haven't" : "hasn't"} been sent yet. "
          "They stay on this phone and are sent when ${model.user} signs in here again."),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Switch'))],
    )) == true;
    if (sure) await model.switchId();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [ // two lines with large text
          Text(model.user ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
          Wrap(children: [
            TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReportPage(model))), child: const Text('Day report')),
            TextButton(onPressed: () => openHelp(context, model), child: const Text('Help')),
            TextButton(onPressed: () => _switch(context), child: const Text('Switch ID')),
          ]),
        ])),
        if (model.waiting > 0 && model.offline) Muted('Offline · ${model.waiting} waiting to be sent', key: const Key('waiting')),
      ]);
}

class _SessionQuestion extends StatelessWidget {
  final Engine engine;
  final String question;
  const _SessionQuestion(this.engine, this.question);
  @override
  Widget build(BuildContext context) => Panel(key: const Key('sessQ'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(question, style: const TextStyle(fontWeight: FontWeight.w700))),
          IconButton(tooltip: 'Dismiss', visualDensity: VisualDensity.compact, onPressed: engine.dismissSession, icon: const Icon(Icons.close, size: 18)),
        ]),
        Chips([for (final m in [5, 15, 30]) Pill('~$m min', onTap: () => engine.answerSession(m)), Pill('The whole time', onTap: () => engine.answerSession(null))]),
      ]));
}

class _Morning extends StatelessWidget {
  final Engine engine;
  final Map<String, String> answers;
  const _Morning(this.engine, this.answers);
  Widget _question(String tag, String text, List<String> options) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
        Chips([for (final o in options) Pill(o == 'ok' ? 'OK' : o[0].toUpperCase() + o.substring(1), main: answers[tag] == o, onTap: () => engine.answerMorning(tag, o))]),
      ]);
  @override
  Widget build(BuildContext context) => Panel(key: const Key('morning'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _question('sleep_quality', 'Good morning. How did you sleep?', const ['poor', 'ok', 'good']),
        const SizedBox(height: 8),
        _question('day_load', 'How heavy does today look?', const ['light', 'normal', 'heavy']),
        Chips([Pill('Skip', onTap: engine.skipMorning)]),
      ]));
}

class _HeldCard extends StatelessWidget {
  final Engine engine;
  final ExtraView x;
  const _HeldCard(this.engine, this.x);
  @override
  Widget build(BuildContext context) => Panel(key: const Key('extraCard'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(x.text, style: const TextStyle(fontWeight: FontWeight.w700)),
        if (x.hold != null) Muted(x.hold!),
        Chips([
          if (x.open != null) Pill(x.open!.label, main: x.open!.primary, onTap: () => engine.extraStep('opens')),
          Pill(x.roulette.label, main: x.roulette.primary, onTap: () => engine.extraStep('roulette')),
          if (x.go != null) Pill(x.go!.label, main: x.go!.primary, onTap: engine.continueHeld),
          Pill(x.done, onTap: engine.closeExtraCard),
        ]),
      ]));
}

class _Level extends StatelessWidget {
  final Engine engine;
  final LauncherView v;
  const _Level(this.engine, this.v);
  @override
  Widget build(BuildContext context) {
    final color = context.pal.band(v.band);
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(children: [
        TextSpan(text: '${v.pct}% ', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
        TextSpan(text: v.band.toUpperCase(), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)),
      ]), key: const Key('level')),
      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: ClipRRect(borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: v.level / 100, minHeight: 12, color: color, backgroundColor: context.pal.line))),
      Text(v.comment),
      Muted(v.since),
      if (v.roulette) Padding(padding: const EdgeInsets.only(top: 8), child: WideButton('Spin the calming roulette (copies the list)', color: context.pal.frayed, onTap: engine.tapRoulette)),
    ]));
  }
}

/// The check-in slider: the button works only after the slider moved, and a big jump needs a yes.
class _Feel extends StatefulWidget {
  final Engine engine;
  final FeelCard card;
  const _Feel(this.engine, this.card, {super.key});
  @override
  State<_Feel> createState() => _FeelState();
}

class _FeelState extends State<_Feel> {
  var _v = 50, _touched = false;
  late var _seq = widget.engine.feelSeq;

  @override
  Widget build(BuildContext context) {
    final e = widget.engine, self = widget.card == FeelCard.self, p = e.pendingFeel?.card == widget.card ? e.pendingFeel : null;
    if (_seq != e.feelSeq) { // set: move the slider again for the next one
      _seq = e.feelSeq;
      _touched = false;
    }
    void submit() => e.submitFeel(widget.card, _v);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Muted('0%'), Flexible(child: Text('$_v% overstimulated', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))), const Muted('100%')]),
      Slider(key: Key(self ? 'feel' : 'promptFeel'), value: _v.toDouble(), max: 100, divisions: 100, semanticFormatterCallback: (v) => '${v.round()}% overstimulated',
        onChanged: (v) {
          setState(() {
            _v = v.round();
            _touched = true;
          });
          if (e.pendingFeel != null) e.cancelFeel();
        }),
      if (self) WideButton('Set my level', key: const Key('feelBtn'), onTap: _touched ? submit : null)
      else Chips([Pill('Save', main: true, onTap: _touched ? submit : null), Pill('Skip', onTap: e.skipPrompt)]),
      if (!_touched) const Padding(padding: EdgeInsets.only(top: 4), child: Muted('Move the slider first', size: 12)),
      if (p != null) ...[
        const SizedBox(height: 10),
        Text("The app thinks you're at ${jsRound(p.cur)}%. Set it to ${str(p.v)}%?"),
        Chips([Pill('Yes, set ${str(p.v)}%', main: true, onTap: e.confirmFeel), Pill('Cancel', onTap: e.cancelFeel)]),
      ],
    ]);
  }
}

class _Search extends StatefulWidget {
  final Engine engine;
  final Inventory inv;
  const _Search(this.engine, this.inv);
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _open(String app, String mode) {
    FocusScope.of(context).unfocus();
    widget.engine.openApp(app, mode);
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.inv, hits = searchApps(inv, _text.text);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(key: const Key('search'), controller: _text, autocorrect: false, textInputAction: TextInputAction.go,
        decoration: InputDecoration(hintText: 'Search apps…', suffixIcon: _text.text.isEmpty ? null : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () => setState(_text.clear))),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) {
          if (hits.isNotEmpty) _open(hits.first.key, hits.first.value.defaultMode);
        }),
      const SizedBox(height: 8),
      if (_text.text.trim().isEmpty) const Muted('Type in the box above to see options.'),
      for (final MapEntry(key: app, value: a) in hits)
        Panel(key: ValueKey(app), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(app, style: const TextStyle(fontWeight: FontWeight.w700)),
          Muted('${inv.activities[a.defaultMode]!.label} · weight ${str(inv.activities[a.defaultMode]!.weight)}'),
          Chips([for (final m in modesOf(inv, app)) Pill(m.label, main: m.main, onTap: () => _open(app, m.id))]),
        ])),
    ]);
  }
}

class _Feedback extends StatefulWidget {
  final Engine engine;
  const _Feedback(this.engine);
  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Panel(child: Column(spacing: 8, children: [
        TextField(key: const Key('fbText'), controller: _text, minLines: 3, maxLines: 8, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: "What's useful, confusing, or missing?")),
        WideButton('Send feedback', onTap: () {
          if (widget.engine.sendText(_text.text)) _text.clear();
        }),
      ]));
}
