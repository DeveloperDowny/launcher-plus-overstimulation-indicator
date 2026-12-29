import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_model.dart';
import 'js.dart';
import 'theme.dart';

void openHelp(BuildContext context, AppModel model) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HelpPage(model)));

/// The website's help text (web/content/help.json); entries marked "only" are for one of the two.
class HelpPage extends StatelessWidget {
  final AppModel model;
  const HelpPage(this.model, {super.key});

  static List<String> _forAndroid(Object? list) => [
        for (final x in list as List? ?? const [])
          if (x is String) x else if (x['only'] != 'web') x['text'] as String
      ];

  static final _tag = RegExp(r'<(strong|em|code)>(.*?)</\1>', dotAll: true);
  static TextSpan _rich(String text, [TextStyle? style]) {
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in _tag.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      spans.add(_rich(m[2]!, switch (m[1]) { 'strong' => const TextStyle(fontWeight: FontWeight.w700), 'em' => const TextStyle(fontStyle: FontStyle.italic), _ => const TextStyle(fontFamily: 'monospace') }));
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final weights = model.inventory.activities.values.sortedStable((a, b) => b.weight.compareTo(a.weight));
    return Scaffold(
      appBar: AppBar(title: const Text('Help'), backgroundColor: context.pal.bg),
      body: FutureBuilder(
        future: rootBundle.loadString('assets/help.json'),
        builder: (context, snap) {
          if (!snap.hasData) return const SizedBox.shrink();
          final sections = ((jsonDecode(snap.data!) as Json)['sections'] as List).cast<Json>();
          final entries = [
            for (final s in sections) ...[
              Heading(s['title']),
              Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                for (final t in _forAndroid(s['paragraphs'])) Text.rich(_rich(t)),
                for (final t in _forAndroid(s['items'])) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: Text.rich(_rich(t)))]),
              ])),
            ],
            const Heading('Current weights'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
              const Muted('Higher means more overstimulating.'),
              for (final a in weights) Row(children: [Expanded(child: Text(a.label)), Text(str(a.weight))]),
            ])),
            const Muted('Based loosely on The Highly Sensitive Person by Elaine N. Aron. Not affiliated with the author or publisher.'),
          ];
          return SafeArea(child: ListView.builder(padding: const EdgeInsets.all(16), itemCount: entries.length, itemBuilder: (_, i) => entries[i]));
        },
      ),
    );
  }
}
