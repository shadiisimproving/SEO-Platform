import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../comp_common.dart';
import 'e_pairs_common.dart';

/// The comparison's blocks (comp-pairs.js factGroups / factsTable / structureBlock / keywordRows), as phone rows:
/// each fact shows You (blue) then Them (purple), and who has more with a dot in that side's colour.

class _Diff {
  const _Diff(this.text, [this.who]);
  final String text;
  final String? who; // mine | theirs | null
}

class _Fact {
  const _Fact(this.label, this.show, [this.diff]);
  final String label;
  final String Function(J side) show;
  final _Diff? Function()? diff;
}

_Diff? _more(num? mine, num? theirs, String one, String many) {
  final a = mine ?? 0, b = theirs ?? 0;
  if (a == b) return a != 0 ? _Diff(tr('Same')) : null;
  final n = (a - b).abs();
  return _Diff(trf(b > a ? 'They have {n} more {what}' : 'You have {n} more {what}', {'n': Fmt.n(n), 'what': tr(n == 1 ? one : many)}), b > a ? 'theirs' : 'mine');
}

_Diff? _longer(num? mine, num? theirs, String theirWords, String myWords) {
  final a = mine ?? 0, b = theirs ?? 0;
  if (a == b) return a != 0 ? _Diff(tr('Same length')) : null;
  final n = (a - b).abs();
  return _Diff(trf(b > a ? theirWords : myWords, {'n': Fmt.n(n), 'what': tr(n == 1 ? 'character' : 'characters')}), b > a ? 'theirs' : 'mine');
}

String _chars(num? n) => '${Fmt.n(n ?? 0)} ${tr(n == 1 ? 'character' : 'characters')}';
String _list(List<Object?> l, String none) => l.isEmpty ? tr(none) : l.map((e) => '$e').join('\n');
String _stated(String? v) {
  if (v == null || v.isEmpty) return tr('Not stated');
  final d = DateTime.tryParse(v);
  return d == null ? v : Fmt.day(Day.iso(d));
}

String _stamp(String? iso, String none) {
  if (iso == null || iso.isEmpty) return tr(none);
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${Fmt.day(Day.iso(d.toLocal()))} · ${Fmt.ago(iso)}';
}

int _headingCount(J s) => s['h1'].l.length + s['headings'].l.length;

List<(String, List<_Fact>)> _groups(J d) {
  final m = d['mine'].o, o = d['theirs'].o;
  _Fact number(String label, String key, String one, String many) => _Fact(label, (s) => Fmt.n(s[key].number ?? 0), () => _more(m[key].number, o[key].number, one, many));
  String onlyOneHas(List<Object?> mine, List<Object?> theirs) {
    final a = mine.map((e) => '$e').toList(), b = theirs.map((e) => '$e').toList();
    final theirsOnly = b.where((x) => !a.contains(x)).toList(), mineOnly = a.where((x) => !b.contains(x)).toList();
    return [
      if (theirsOnly.isNotEmpty) trf('Only they have: {list}', {'list': theirsOnly.join(', ')}),
      if (mineOnly.isNotEmpty) trf('Only you have: {list}', {'list': mineOnly.join(', ')}),
    ].join('. ');
  }

  return [
    ('Numbers', [
      _Fact('Words', (s) => '${Fmt.n(s['word_count'].number ?? 0)}${s['js_only'].yes ? ' · ${tr('Not reliable')}' : ''}', () => _more(m['word_count'].number, o['word_count'].number, 'word', 'words')),
      _Fact('Headings', (s) => Fmt.n(_headingCount(s)), () => _more(_headingCount(m), _headingCount(o), 'heading', 'headings')),
      _Fact('Images', (s) {
        final n = s['images'].integer ?? 0;
        final alt = s['images_no_alt'].integer ?? 0;
        return n == 0 ? Fmt.n(0) : '${Fmt.n(n)} · ${alt > 0 ? '${Fmt.n(alt)} ${tr('with no alt text')}' : tr('All have alt text')}';
      }, () => _more(m['images'].number, o['images'].number, 'image', 'images')),
      number('Internal links', 'internal_links', 'internal link', 'internal links'),
      number('Outside links', 'external_links', 'outside link', 'outside links'),
      number('Characters', 'characters', 'character', 'characters'),
      number('Tables', 'tables', 'table', 'tables'),
      number('Lists', 'lists', 'list', 'lists'),
      number('Videos', 'videos', 'video', 'videos'),
      number('Forms', 'forms', 'form', 'forms'),
    ]),
    ('Text', [
      _Fact('Title', (s) => (s['title'].str ?? '').isEmpty ? tr('No title') : '${s['title'].str}\n${_chars(s['title_length'].number)}',
          () => _longer(m['title_length'].number, o['title_length'].number, 'Their title is {n} {what} longer', 'Your title is {n} {what} longer')),
      _Fact('Meta description', (s) => (s['meta_description'].str ?? '').isEmpty ? tr('No description') : '${s['meta_description'].str}\n${_chars(s['meta_length'].number)}',
          () => _longer(m['meta_length'].number, o['meta_length'].number, 'Their description is {n} {what} longer', 'Your description is {n} {what} longer')),
      _Fact('H1', (s) {
        final h = s['h1'].l;
        if (h.isEmpty) return tr('No H1');
        return '${_list(h, 'No H1')}${h.length > 1 ? '\n${Fmt.n(h.length)} ${tr('H1 headings')}' : ''}';
      }),
      _Fact('Questions in headings', (s) => _list(s['questions'].l, 'None'), () => _more(m['questions'].l.length, o['questions'].l.length, 'question', 'questions')),
    ]),
    ('Setup', [
      _Fact('Structured data', (s) => s['schema_types'].l.isEmpty ? tr('None found') : s['schema_types'].l.join(', '), () {
        final t = onlyOneHas(m['schema_types'].l, o['schema_types'].l);
        return t.isEmpty ? null : _Diff(t);
      }),
      _Fact('Language', (s) => (s['lang'].str ?? '').isEmpty ? tr('Not stated') : s['lang'].str!, () => d['same_language'] == false ? _Diff(tr('Different languages')) : null),
      _Fact('Hreflang', (s) => s['hreflang'].l.isEmpty ? tr('None') : s['hreflang'].l.join(', ')),
      _Fact('Canonical', (s) {
        if ((s['canonical'].str ?? '').isEmpty) return tr('Not set');
        if (!s['canonical_elsewhere'].yes) return tr('This page');
        return '${tr('Points elsewhere')}\n${shortUrl(s['canonical'].str)}';
      }),
      _Fact('Indexing', (s) {
        final raw = (s['robots_meta'].str ?? '').isEmpty ? '' : '\n${s['robots_meta'].str}';
        return s['noindex'].yes ? '${tr('noindex')} · ${tr('Kept out of search')}$raw' : '${tr('Indexable')}$raw';
      }),
    ]),
    ('Dates', [
      _Fact('Published', (s) => _stated(s['published'].str)),
      _Fact('Modified', (s) => _stated(s['modified'].str)),
      _Fact('Last changed', (s) => _stamp(s['last_changed_at'].str, 'No change seen')),
    ]),
  ];
}

/// Content (Numbers, Text) or Technical (Setup, Dates): only what differs, with what's the same one tap away.
/// With a side unread: why, and what the app did read on the other side.
List<Widget> factsBlock(BuildContext context, J d, List<String> names, {required bool showSame, required VoidCallback onToggleSame}) {
  final c = C.of(context);
  final m = d['mine'].o, o = d['theirs'].o;
  final wanted = _groups(d).where((g) => names.contains(g.$1)).toList();
  if (!isRead(m) || !isRead(o)) {
    String? line(J side, String who) {
      if (isRead(side)) return null;
      if (isWaiting(side['state'].str)) return tr('Facts appear once both pages are read.');
      final code = side['state'] == 'http_error' && side['http_status'] != null ? ' (${side['http_status']})' : '';
      return '${tr(who)}: ${tr(readWords(side['state'].str).$2)}$code';
    }

    final lines = {line(m, 'My page'), line(o, 'Their page')}.whereType<String>();
    final known = isRead(m) ? m : (isRead(o) ? o : null);
    return [
      for (final l in lines) QuietNote(l),
      if (known != null)
        for (final g in wanted)
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PanelHead(tr(g.$1)),
              for (final f in g.$2)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr(f.label), style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    SideValue(you: identical(known, m), child: Text(f.show(known), style: const TextStyle(fontSize: 13.5))),
                  ]),
                ),
              const SizedBox(height: 6),
            ]),
          ),
    ];
  }
  var same = 0;
  final cards = <Widget>[];
  for (final g in wanted) {
    final rows = <Widget>[];
    for (final f in g.$2) {
      final a = f.show(m), b = f.show(o);
      final isSame = a == b;
      if (isSame) same++;
      if (isSame && !showSame) continue;
      final diff = f.diff?.call();
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: c.line));
      rows.add(Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(f.label), style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          SideValue(you: true, child: Text(a, style: const TextStyle(fontSize: 13.5, fontFeatures: [FontFeature.tabularFigures()]))),
          const SizedBox(height: 3),
          SideValue(you: false, child: Text(b, style: const TextStyle(fontSize: 13.5, fontFeatures: [FontFeature.tabularFigures()]))),
          if (diff != null && diff.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (diff.who != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, right: 6),
                    child: Container(width: 8, height: 8, decoration: BoxDecoration(color: diff.who == 'mine' ? c.blue : c.them, shape: BoxShape.circle)),
                  ),
                Expanded(child: Text(diff.text, style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600))),
              ]),
            ),
        ]),
      ));
    }
    if (rows.isNotEmpty) cards.add(Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [PanelHead(tr(g.$1)), ...rows])));
  }
  if (cards.isEmpty) cards.add(Empty(tr('Nothing differs here.')));
  return [
    ...cards,
    if (same > 0)
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: TextButton(
          onPressed: onToggleSame,
          child: Text(showSame ? tr("Hide what's the same") : trf(same == 1 ? 'Show {n} identical fact' : 'Show {n} identical facts', {'n': Fmt.n(same)})),
        ),
      ),
  ];
}

String _fold(String s) => s.toLowerCase().trim();

List<(int, String)> _outline(J side) => [
      for (final h in side['h1'].l) (1, '$h'),
      for (final h in side['headings'].l) (int.tryParse('${h.l.isEmpty ? '' : h.l.first}'.replaceAll(RegExp(r'[^0-9]'), '')) ?? 2, h.l.length > 1 ? '${h.l[1]}' : ''),
    ];

/// Page structure: each page's outline (mine, then theirs, folded), a heading on both pages marked, then the words only
/// one side uses in its headings (plain word matching, no AI).
List<Widget> structureBlock(BuildContext context, J d) {
  final c = C.of(context);
  final m = d['mine'].o, o = d['theirs'].o;
  Widget column(bool you, J side, J other) {
    final label = tr(you ? 'My page' : 'Their page');
    if (!isRead(side)) {
      return Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Who(label, you: you),
          const SizedBox(height: 6),
          Text(isWaiting(side['state'].str) ? tr('Reading this page…') : tr(readWords(side['state'].str).$2), style: TextStyle(fontSize: 13, color: c.text2)),
        ]),
      );
    }
    final list = _outline(side);
    final elsewhere = _outline(other).map((e) => _fold(e.$2)).toSet();
    return Panel(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          title: Row(children: [
            Flexible(child: Who(label, you: you)),
            const SizedBox(width: 8),
            Text('${Fmt.n(list.length)} ${tr(list.length == 1 ? 'heading' : 'headings')}', style: TextStyle(fontSize: 12.5, color: c.muted)),
          ]),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: list.isEmpty
              ? [Text(tr('No headings found.'), style: TextStyle(color: c.muted, fontSize: 13))]
              : [
                  for (final (level, text) in list)
                    Padding(
                      padding: EdgeInsets.only(left: (level.clamp(1, 6) - 1) * 12.0, top: 4, bottom: 4),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 28, child: Text('H$level', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.muted))),
                        Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
                        if (elsewhere.contains(_fold(text))) Padding(padding: const EdgeInsets.only(left: 6), child: SmallTag(tr('Both pages'))),
                      ]),
                    ),
                ],
        ),
      ),
    );
  }

  Widget terms(bool you, String words, String help, List<Object?> list) => Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: you ? c.blue : c.them, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Expanded(child: Text(tr(words), style: const TextStyle(fontWeight: FontWeight.w600))),
            Text(Fmt.n(list.length), style: TextStyle(color: c.muted, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: Text(tr(help), style: TextStyle(fontSize: 12.5, color: c.text2))),
            TapTip(message: tr('Plain word matching, no AI.'), child: Padding(padding: const EdgeInsets.all(8), child: Icon(LucideIcons.info, size: 15, color: c.muted))),
          ]),
          const SizedBox(height: 6),
          if (list.isEmpty)
            Text(tr('None'), style: TextStyle(color: c.muted, fontSize: 13))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [for (final x in list) SmallTag(x.o['term'].str ?? '$x')]),
        ]),
      );

  final bothRead = isRead(m) && isRead(o);
  return [
    column(true, m, o),
    column(false, o, m),
    if (bothRead && d['same_language'] != false) ...[
      terms(true, 'Words only you use', 'In your headings, nowhere on their page.', d['terms_i_use'].l),
      terms(false, 'Words only they use', 'In their headings, nowhere on your page.', d['terms_they_use'].l),
    ],
  ];
}

/// One keyword of the pair: who's ahead, both positions, where the keyword appears on each page (Title, H1, Headings,
/// Meta, Body), the AI Overview, and another page of a side ranking instead.
class KeywordPairRow extends StatelessWidget {
  const KeywordPairRow(this.r, {super.key, this.once = false});
  final J r;
  final bool once;

  static const _marks = [('title', 'Title'), ('h1', 'H1'), ('headings', 'Headings '), ('meta', 'Meta'), ('body', 'Body')];

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final depth = r['depth'].number ?? 10;
    final hasAi = r['ai_state'] == 'present';
    Widget side(bool you) {
      final pos = r[you ? 'my_position' : 'their_position'].number;
      final other = r[you ? 'their_position' : 'my_position'].number;
      final unknown = pos == null && r[you ? 'my_unknown' : 'their_unknown'].yes;
      final leads = pos != null && (other == null || pos < other);
      final use = r[you ? 'mine' : 'theirs'];
      final marks = use == null
          ? Text(tr('Not read'), style: TextStyle(fontSize: 12, color: c.muted))
          : Wrap(spacing: 8, runSpacing: 2, children: [
              for (final (key, label) in _marks)
                Builder(builder: (_) {
                  final v = use.o[key];
                  final on = v == true || (v is num && v > 0);
                  final shown = key == 'headings' && on ? '${tr(label).trim()} ${Fmt.n(v as num)}' : tr(label).trim();
                  return Semantics(
                    label: '${tr(label).trim()}: ${on ? (key == 'headings' ? Fmt.n(v as num) : tr('Yes')) : tr('No')}',
                    excludeSemantics: true,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(on ? LucideIcons.check : LucideIcons.minus, size: 12, color: on ? c.text : c.muted),
                      const SizedBox(width: 2),
                      Text(shown, style: TextStyle(fontSize: 12, color: on ? c.text : c.muted, fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
                    ]),
                  );
                }),
            ]);
      final ai = hasAi
          ? Text(r[you ? 'ai_cites_me' : 'ai_cites_them'].yes ? '✦ ${tr('Cited')}' : tr('Not cited'), style: TextStyle(fontSize: 12, color: r[you ? 'ai_cites_me' : 'ai_cites_them'].yes ? c.text : c.muted))
          : null;
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: SideValue(
          you: you,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [marks, if (ai != null) Padding(padding: const EdgeInsets.only(top: 2), child: ai)])),
            const SizedBox(width: 8),
            unknown
                ? TapTip(message: tr("Google didn't give this page's address, so whether it's there isn't known."), child: Text('?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: c.muted)))
                : Text(posWords(pos, depth),
                    style: TextStyle(
                        fontSize: pos == null ? 15 : 19,
                        fontWeight: leads ? FontWeight.w800 : FontWeight.w600,
                        color: pos == null ? c.muted : c.text,
                        fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
      );
    }

    String? other(String key, String word, String unnamed) {
      final o = r[key];
      if (o == null) return null;
      final om = o.o;
      return om['url'].str != null && om['url'].str!.isNotEmpty
          ? trf(word, {'path': pathOf(om['url'].str), 'n': Fmt.n(om['position'].number)})
          : trf(unnamed, {'n': Fmt.n(om['position'].number)});
    }

    final others = [
      other('my_other', 'Your {path} is #{n}', 'A page of yours is #{n}, address not given by Google'),
      other('their_other', 'Their {path} is #{n}', 'A page of theirs is #{n}, address not given by Google'),
    ].whereType<String>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(r['keyword'].str ?? '', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          VerdictBadge(keywordResult(r)),
        ]),
        if (!once && r['tool'] != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: Text('${r['tool'].str} · ${Fmt.ago(r['checked_at'].str)}', style: TextStyle(fontSize: 12, color: c.muted))),
        side(true),
        side(false),
        if (!hasAi)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr(r['ai_state'] == 'not_captured' ? 'Not captured' : 'No AI Overview'), style: TextStyle(fontSize: 12, color: c.muted)),
          ),
        for (final o in others) Padding(padding: const EdgeInsets.only(top: 4), child: Text(o, style: TextStyle(fontSize: 12.5, color: c.text2))),
      ]),
    );
  }
}
