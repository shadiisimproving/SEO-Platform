import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../comp_common.dart';
import 'd_common.dart';

/// Their site: how strong they are (You vs Them), who links to them, how they build pages
/// (design/mockups/comp-profile-tabs.js siteTab, strengthBody, linkScore, openLinksUpload, fetchStrength).
class TheirSiteTab extends ConsumerStatefulWidget {
  const TheirSiteTab(this.comp, {super.key});
  final CompRef comp;
  @override
  ConsumerState<TheirSiteTab> createState() => _TheirSiteTabState();
}

class _TheirSiteTabState extends ConsumerState<TheirSiteTab> {
  bool _buildMore = false;
  bool _busy = false;
  String _error = '';

  CompRef get comp => widget.comp;

  void _openGaps() => context.go('/more/links?tab=gaps&competitor=${comp.id}');

  /// Puts both domains on the Important domains list, then asks Moz and Cloudflare for just these two.
  Future<void> _fetchStrength(String theirs, String mine, bool popularityKnown) async {
    if (_busy) return;
    final ok = await confirmSpend(
      context,
      title: tr('Get these numbers'),
      lines: [tr(popularityKnown ? 'Authority' : 'Authority and popularity'), '$theirs · $mine'],
      cost: tr(popularityKnown ? 'From Moz, free, once a month.' : 'From Moz and Cloudflare, free, once a month.'),
      confirm: 'Get these numbers',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final problems = <String>[];
    final domains = [theirs, mine].where((d) => d.isNotEmpty).toList();
    try {
      for (final d in domains) {
        await Api.instance.post('important-domains', {'domain': d});
      }
      try {
        final Object? moz = await Api.instance.post('important-domains/moz', {'domains': domains});
        if (moz.map['error'] != null) problems.add('Moz: ${moz.map['error']}');
      } on ApiError catch (e) {
        problems.add(e.message);
      }
      try {
        final Object? cf = await Api.instance.post('important-domains/popularity', {});
        if (cf.map['error'] != null) problems.add('Cloudflare: ${cf.map['error']}');
      } on ApiError catch (e) {
        problems.add(e.message);
      }
      await reload(ref, insightsReq(comp));
    } on ApiError catch (e) {
      problems.add(e.message);
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = problems.join(' ');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(accessProvider);
    final canEdit = access.canEdit('competitors');
    return RefreshIndicator(
      onRefresh: () => reload(ref, insightsReq(comp)),
      child: ProfileAndInsights(comp, builder: (p, ins) {
        final theirHost = p.o('host').str ?? '';
        final myHost = myHostOf(p);
        final tracking = p.o('tracking').str ?? 'on';
        return ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _strength(ins, theirHost, myHost, canFetch: access.canSpend() && tracking == 'on'),
            _links(ins, theirHost, canEdit: canEdit),
            _build(ins, theirHost, myHost),
          ],
        );
      }),
    );
  }

  // ---- How strong they are ------------------------------------------------------------------------------------

  static int _popRank(String v) {
    if (RegExp('not ranked', caseSensitive: false).hasMatch(v)) return 1 << 40;
    final m = RegExp(r'\d[\d,]*').firstMatch(v);
    if (m == null) return -1;
    final n = int.parse(m.group(0)!.replaceAll(',', ''));
    return v.trim().startsWith('>') ? n + 1 : n;
  }

  static String _popWords(String v) {
    final m = RegExp(r'\d[\d,]*').firstMatch(v);
    if (m == null) return tr(v);
    final n = Fmt.n(int.parse(m.group(0)!.replaceAll(',', '')));
    return trf(v.trim().startsWith('>') ? 'Outside the top {n}' : 'Top {n}', {'n': n});
  }

  static String _ageWords(String iso) {
    try {
      final years = (DateTime.now().difference(Day.parse(iso.substring(0, 10))).inDays / 365.25).floor();
      return years < 1 ? tr('Under a year old') : many(years, '{n} year old', '{n} years old');
    } catch (_) {
      return '';
    }
  }

  Widget _strength(Map<String, dynamic> ins, String theirHost, String myHost, {required bool canFetch}) {
    final c = C.of(context);
    final f = ins.o('facts').map, l = ins.o('links').map;
    final bothMoz = known(f['moz_links']) && known(f['my_moz_links']);
    final fromFiles = !bothMoz && known(l['linking_domains']);
    final theirLinks = bothMoz ? f['moz_links'] : (known(l['linking_domains']) ? l['linking_domains'] : f['moz_links']);
    final myLinks = bothMoz ? f['my_moz_links'] : (known(l['my_linking_domains']) ? l['my_linking_domains'] : f['my_moz_links']);
    final linkSource = bothMoz ? tr('from Moz') : (fromFiles ? tr('Different sources: no winner') : (known(f['moz_links']) ? tr('from Moz') : ''));
    final theirSrc = fromFiles
        ? [
            trf('from {source}', {'source': l.o('linking_sources').list.isEmpty ? tr('Link gaps') : l.o('linking_sources').list.join(', ')}),
            if ((l.o('linking_flagged').number ?? 0) > 0) trf('+{n} flagged as spam', {'n': Fmt.n(l.o('linking_flagged').number)}),
            if ((l.o('linking_old').number ?? 0) > 0) trf('+{n} old links', {'n': Fmt.n(l.o('linking_old').number)}),
          ].join(' · ')
        : '';
    final mySrc = fromFiles && known(myLinks) ? tr('from your Backlinks list') : '';
    String figure(Object? v) => known(v) ? Fmt.n(v.number) : '—';
    final items = <_Item>[
      _Item(tr('Moz Domain Authority'), f['my_da'], f['da'], figure, 'moz', bar: true, better: (a, b) => (a.number ?? 0) - (b.number ?? 0)),
      _Item(tr('Linking sites'), myLinks, theirLinks, figure, 'links',
          sub: linkSource, needTheirs: true, bar: !fromFiles, noWinner: fromFiles, srcMine: mySrc, srcTheirs: theirSrc, better: (a, b) => (a.number ?? 0) - (b.number ?? 0)),
      _Item(tr('Popularity'), f['my_popularity'], f['popularity'], (v) => v == null || '$v'.isEmpty ? '—' : _popWords('$v'), 'moz',
          sub: tr('from Cloudflare'), better: (a, b) => _popRank('$b') - _popRank('$a')),
      _Item(tr('Registered'), f['my_registered_on'], f['registered_on'], (v) => v == null ? '—' : monthYear('$v'), 'registry',
          note: (v) => _ageWords('$v'), better: (a, b) => '$a'.compareTo('$b') < 0 ? 1 : ('$a'.compareTo('$b') > 0 ? -1 : 0)),
    ];
    bool shows(_Item x) => x.needTheirs ? known(x.theirs) : known(x.mine) || known(x.theirs);
    final has = items.where(shows).toList();
    final missing = items.where((x) => !shows(x)).toList();
    final withMine = has.any((x) => known(x.mine));
    int? lead(_Item x) {
      if (x.noWinner || !known(x.mine) || !known(x.theirs)) return null;
      final n = x.better(x.mine, x.theirs);
      return n > 0 ? 1 : (n < 0 ? -1 : 0);
    }

    final compared = has.map(lead).whereType<int>().toList();
    final mineWon = compared.where((n) => n > 0).length, theirsWon = compared.where((n) => n < 0).length;
    final verdict = compared.isEmpty
        ? null
        : mineWon == theirsWon
            ? (mineWon > 0 ? trf("You're level: each ahead on {n} of {total}.", {'n': Fmt.n(mineWon), 'total': Fmt.n(compared.length)}) : tr('Level on everything known.'))
            : trf(theirsWon > mineWon ? "They're ahead on {n} of {total}." : "You're ahead on {n} of {total}.", {'n': Fmt.n(theirsWon > mineWon ? theirsWon : mineWon), 'total': Fmt.n(compared.length)});

    DuelSide side(_Item x, bool you, bool won) {
      final v = you ? x.mine : x.theirs;
      return DuelSide(
        you: you,
        host: you ? myHost : theirHost,
        value: x.show(v),
        raw: x.bar ? v.number : null,
        ahead: won,
        notes: [
          if (x.note != null && known(v)) x.note!(v!),
          if ((you ? x.srcMine : x.srcTheirs).isNotEmpty) you ? x.srcMine : x.srcTheirs,
        ].where((s) => s.isNotEmpty).toList(),
      );
    }

    final kinds = <String>{for (final x in missing) x.why};
    final popularityKnown = known(f['popularity']);
    final h = f.o('history').map.o('status').str;
    Widget why(String k) {
      switch (k) {
        case 'moz':
          return _MissingRow(
            title: tr(popularityKnown ? 'Authority' : 'Authority and popularity'),
            words: tr('Not looked up yet.'),
            tip: tr(popularityKnown ? 'From Moz, free, once a month.' : 'From Moz and Cloudflare, free, once a month.'),
            error: _error.isEmpty ? null : tr(_error),
            action: canFetch
                ? OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: _busy ? null : () => _fetchStrength(theirHost, myHost, popularityKnown),
                    icon: _busy ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.download, size: 15),
                    label: Text(tr(_busy ? 'Fetching…' : 'Get these numbers')),
                  )
                : null,
          );
        case 'links':
          return _MissingRow(
            title: tr('Linking sites'),
            words: known(myLinks)
                ? trf("Theirs aren't known: upload a CSV of their links from any backlink tool. You have {n} in Backlinks.", {'n': Fmt.n(myLinks.number)})
                : tr('Not known: upload a CSV of their links from any backlink tool.'),
            action: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: _openGaps,
              icon: const Icon(LucideIcons.link2, size: 15),
              label: Text(tr('Open Link gaps')),
            ),
          );
        default:
          return _MissingRow(
            title: tr('Registered'),
            words: tr(h == 'failed' ? "The domain registry didn't answer. Trying again tomorrow." : 'Looking it up in the domain registry…'),
            tip: h == 'failed' ? null : tr('Ready a few minutes after a competitor is added.'),
          );
      }
    }

    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DHead(tr('How strong they are')),
        if (verdict != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text(verdict, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        for (var i = 0; i < has.length; i++) ...[
          if (i > 0) Divider(height: 1, color: c.line),
          DuelBars(
            label: has[i].label,
            sub: has[i].sub,
            bar: has[i].bar,
            sides: [
              if (withMine) side(has[i], true, lead(has[i]) == 1),
              side(has[i], false, lead(has[i]) == -1),
            ],
          ),
        ],
        if (kinds.isNotEmpty) ...[
          if (has.isNotEmpty) Divider(height: 1, color: c.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
            child: Text(has.isNotEmpty ? tr('Not known yet') : tr('None known yet. What fills each one:'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.muted)),
          ),
          for (final k in kinds) why(k),
        ],
        const SizedBox(height: 6),
      ]),
    );
  }

  // ---- Who links to them --------------------------------------------------------------------------------------

  Widget _links(Map<String, dynamic> ins, String theirHost, {required bool canEdit}) {
    final c = C.of(context);
    final l = ins.o('links').map;
    final top = l.o('top').list.map((d) => d.map).toList();
    final notToMe = l.o('not_to_me').number ?? 0;
    final count = [
      if (known(l['linking_domains'])) many(l.o('linking_domains').number ?? 0, '{n} website links to them.', '{n} websites link to them.'),
      if (notToMe > 0) many(notToMe, "{n} of these doesn't link to you.", "{n} of these don't link to you."),
    ].join(' ');
    final buttons = canEdit
        ? Wrap(spacing: 8, runSpacing: 8, children: [
            if (top.isEmpty)
              FilledButton.icon(onPressed: () => _upload(theirHost), icon: const Icon(LucideIcons.upload, size: 15), label: Text(tr('Upload their links')))
            else
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => _upload(theirHost),
                icon: const Icon(LucideIcons.upload, size: 15),
                label: Text(tr('Upload their links')),
              ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => _addLinkingSite(theirHost),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: Text(tr('Add a linking site')),
            ),
          ])
        : null;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DHead(tr('Who links to them')),
        if (top.isEmpty) ...[
          DLine(tr('No linking sites known yet.'),
              tip: trf('Upload a CSV of links to {host} from any backlink tool (SEMrush, Ubersuggest, Ahrefs…), or add the ones you know one by one.', {'host': theirHost})),
          if (buttons != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: buttons),
        ] else ...[
          if (count.isNotEmpty) DLine(count, padding: const EdgeInsets.fromLTRB(14, 0, 14, 6)),
          if (notToMe > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: _openGaps,
                  icon: const Icon(LucideIcons.link2, size: 15),
                  label: Text(tr('Open Link gaps')),
                ),
              ),
            ),
          Divider(height: 1, color: c.line),
          for (final d in top.take(10)) ...[
            _LinkRow(d),
            Divider(height: 1, color: c.line),
          ],
          if (buttons != null) Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 14), child: buttons),
        ],
      ]),
    );
  }

  /// The same upload as Link gaps, for this competitor only (POST link-gaps/import, multipart).
  Future<void> _upload(String host) async {
    final done = await openSheet<bool>(context, title: trf('Upload links to {host}', {'host': host}), builder: (ctx) => _UploadForm(comp: comp));
    if (done == true) await reload(ref, insightsReq(comp));
  }

  /// "Add a linking site" for this competitor (comp-gaps.js COMP.editGap with no gap: POST link-gaps/add-domain).
  Future<void> _addLinkingSite(String host) async {
    final done = await openSheet<bool>(context, title: tr('Add a domain'), tall: true, builder: (ctx) => _AddDomainForm(comp: comp, host: host));
    if (done == true) await reload(ref, insightsReq(comp));
  }

  // ---- How they build pages -----------------------------------------------------------------------------------

  String _value(Map<String, dynamic> b, Object? v) {
    if (v == null || (v is List && v.isEmpty)) return '—';
    switch (b.o('kind').str) {
      case 'share':
        return '${((v.number ?? 0) * 100).round()}%';
      case 'list':
        return (v as List).take(4).map((x) => x is List ? '${x[0]} ${((x[1] as num) * 100).round()}%' : '$x').join('\n');
      case 'text':
        return '$v';
      default:
        return Fmt.n(v.number);
    }
  }

  Widget _build(Map<String, dynamic> ins, String theirHost, String myHost) {
    final c = C.of(context);
    final build = ins.o('build').list.map((b) => b.map).toList();
    final main = build.where((b) => !b.o('more').yes).toList(), more = build.where((b) => b.o('more').yes).toList();
    final showMine = mineRead(ins);
    final rows = [...main, if (_buildMore) ...more];
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DHead(tr('How they build pages'), tip: tr('Facts read from the pages, not advice')),
        if (build.isEmpty)
          DLine(tr('Facts appear once their pages are read.'))
        else ...[
          SideTable(
            label: tr('How they build pages'),
            myHost: myHost,
            theirHost: theirHost,
            showMine: showMine,
            rows: [for (final b in rows) (tr(b.o('label').str ?? ''), _value(b, b['mine']), _value(b, b['theirs']))],
          ),
          if (!showMine) QuietNote(notReadWords(ins), margin: const EdgeInsets.fromLTRB(14, 4, 14, 8)),
          if (more.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _buildMore = !_buildMore),
                  icon: Icon(_buildMore ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: c.blueText),
                  label: Text(tr(_buildMore ? 'Fewer details' : 'More details')),
                ),
              ),
            ),
        ],
      ]),
    );
  }
}

class _Item {
  _Item(this.label, this.mine, this.theirs, this.show, this.why,
      {this.sub, this.bar = false, this.needTheirs = false, this.noWinner = false, this.srcMine = '', this.srcTheirs = '', this.note, required this.better});
  final String label;
  final Object? mine, theirs;
  final String Function(Object? v) show;
  final String why;
  final String? sub;
  final bool bar, needTheirs, noWinner;
  final String srcMine, srcTheirs;
  final String Function(Object v)? note;
  final num Function(Object? a, Object? b) better;
}

/// One figure that isn't known yet: why, and the one thing that fills it.
class _MissingRow extends StatelessWidget {
  const _MissingRow({required this.title, required this.words, this.tip, this.error, this.action});
  final String title, words;
  final String? tip, error;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        Row(children: [
          Expanded(child: Text(words, style: TextStyle(fontSize: 13, color: c.text2))),
          if (tip != null) InfoTip(tip!),
        ]),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 4, right: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(LucideIcons.triangleAlert, size: 14, color: c.down),
                const SizedBox(width: 6),
                Expanded(child: Text(error!, style: TextStyle(fontSize: 12.5, color: c.down))),
              ]),
            ),
          ),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 6), child: action!),
      ]),
    );
  }
}

/// A linking site: logo, domain, spam or old flag, its score and whose scale.
class _LinkRow extends StatelessWidget {
  const _LinkRow(this.d);
  final Map<String, dynamic> d;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final domain = d.o('domain').str ?? '';
    final label = d.o('authority_label').str ?? tr('Authority');
    final brand = RegExp(r'\(([^)]+)\)').firstMatch(label)?.group(1) ?? label;
    final score = d.o('authority').number;
    return Semantics(
      button: true,
      label: '$domain${score != null ? ', $label ${Fmt.n(score)}' : ''}${d.o('spam').yes ? ', ${tr('Likely spam')}' : ''}${d.o('old').yes ? ', ${tr('Old link')}' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => openLink(domain),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(children: [
              DomainLogo(domain, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(domain, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  if (d.o('spam').yes)
                    _Tag(icon: LucideIcons.triangleAlert, text: tr('Likely spam'), fg: c.warn, bg: c.warnPale)
                  else if (d.o('old').yes)
                    TapTip(
                      message: tr('Domains whose links were last seen more than 6 months before their file. Probably gone.'),
                      child: _Tag(icon: LucideIcons.calendarDays, text: tr('Old link'), fg: c.text2, bg: c.track),
                    ),
                ]),
              ),
              if (score != null)
                TapTip(
                  message: label,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(Fmt.n(score), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                    const SizedBox(width: 6),
                    if (hasBrandLogo(brand))
                      BrandLogo(brand, size: 15)
                    else
                      Text(label.replaceFirstMapped(RegExp(r'^(?:Authority score|Domain Authority)\s*\(([^)]+)\)$', caseSensitive: false), (m) => m.group(1)!),
                          style: TextStyle(fontSize: 12, color: c.muted)),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text, required this.fg, required this.bg});
  final IconData icon;
  final String text;
  final Color fg, bg;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(5, 1, 7, 1),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 3),
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ]),
      );
}

class _UploadForm extends StatefulWidget {
  const _UploadForm({required this.comp});
  final CompRef comp;
  @override
  State<_UploadForm> createState() => _UploadFormState();
}

class _UploadFormState extends State<_UploadForm> {
  PickedFile? _file;
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    try {
      final files = await pickFiles(extensions: ['csv', 'tsv', 'txt']);
      if (files.isNotEmpty) setState(() => _file = files.first);
    } catch (_) {/* closed the picker */}
  }

  Future<void> _send() async {
    final f = _file;
    if (f == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Object? answer = await Api.instance.upload('link-gaps/import', FormData.fromMap({'file': f.part, 'site_id': '${widget.comp.siteId}', 'competitor_id': '${widget.comp.id}'}));
      if (!mounted) return;
      toast(context, trf('{n} linking sites added. Spam is checked next.', {'n': Fmt.n(answer.map.o('domains').number ?? 0)}));
      Navigator.pop(context, true);
    } on ApiError catch (e) {
      setState(() {
        _busy = false;
        _error = tr(e.message);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('A CSV from any backlink tool, with a link or domain column. Spam is flagged, never removed.'), style: TextStyle(color: c.text2)),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: _busy ? null : _pick,
        icon: const Icon(LucideIcons.fileUp, size: 16),
        label: Text(_file?.name ?? tr('File'), overflow: TextOverflow.ellipsis),
      ),
      if (_error != null)
        Padding(padding: const EdgeInsets.only(top: 10), child: Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: c.down)))),
      const SizedBox(height: 14),
      FilledButton.icon(
        onPressed: _file == null || _busy ? null : _send,
        icon: _busy ? SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: c.onInk)) : const Icon(LucideIcons.upload, size: 16),
        label: Text(tr(_busy ? 'Uploading…' : 'Upload')),
      ),
    ]);
  }
}

class _AddDomainForm extends StatefulWidget {
  const _AddDomainForm({required this.comp, required this.host});
  final CompRef comp;
  final String host;
  @override
  State<_AddDomainForm> createState() => _AddDomainFormState();
}

class _AddDomainFormState extends State<_AddDomainForm> {
  final _domain = TextEditingController(), _score = TextEditingController(), _tool = TextEditingController(), _url = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_domain.text.trim().isEmpty) {
      setState(() => _error = tr('Say which domain.'));
      return;
    }
    final raw = _score.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final a = ((await Api.instance.post('link-gaps/add-domain', {
        'domain': _domain.text.trim(),
        'competitors': [widget.comp.id],
        'authority': raw.isEmpty ? null : num.tryParse(raw),
        'authority_label': _tool.text.trim(),
        'sample_url': _url.text.trim(),
      }) as Object?)).map;
      if (!mounted) return;
      final words = ['${a.o('domain').str ?? _domain.text.trim()}: ${tr(a.o('existing').yes ? 'already listed, so it was updated' : 'added')}.'];
      if (a.o('flagged').yes) words.add(tr("Its name looks like spam, so it's flagged."));
      final to = a.o('links_to').list;
      if (to.isNotEmpty) words.add('${tr('It already links to')} ${to.join(', ')}, ${tr("so it's left out there.")}');
      toast(context, words.join(' '));
      Navigator.pop(context, true);
    } on ApiError catch (e) {
      setState(() {
        _busy = false;
        _error = tr(e.message);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('Found in a tool not connected here'), style: TextStyle(color: c.text2)),
      const SizedBox(height: 12),
      TextField(controller: _domain, autofocus: true, keyboardType: TextInputType.url, autocorrect: false, decoration: InputDecoration(labelText: '${tr('Domain or link')} *', hintText: 'example.com')),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _score, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Authority score, 0 to 100')))),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: _tool, decoration: InputDecoration(labelText: tr('Tool')))),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Text('${tr('Links to')}: ', style: TextStyle(color: c.text2)),
        Flexible(child: SideMark(you: false, host: widget.host)),
      ]),
      const SizedBox(height: 12),
      TextField(controller: _url, keyboardType: TextInputType.url, autocorrect: false, decoration: InputDecoration(labelText: tr('Example link'), hintText: 'https://example.com/page')),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: c.down)))),
      const SizedBox(height: 14),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Add'))),
    ]);
  }
}
