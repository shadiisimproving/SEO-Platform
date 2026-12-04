import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// A backlink's page: the web's answer-first panel (mockup.js backlinkPanel + backlinks-seo.js panelBlocks). The verdict on
/// top, one question per row with its answer on the right and the proof folded under it, then details and related tasks.
class BacklinkPage extends ConsumerStatefulWidget {
  const BacklinkPage({super.key, required this.id});
  final int id;
  @override
  ConsumerState<BacklinkPage> createState() => _BacklinkPageState();
}

class _BacklinkPageState extends ConsumerState<BacklinkPage> {
  bool _checking = false;

  @override
  Widget build(BuildContext context) {
    final one = ref.watch(apiGet(Req('backlinks/${widget.id}')));
    return one.when(
      skipLoadingOnReload: true,
      loading: () => Scaffold(appBar: AppBar(), body: const Loading()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: Failed(e, onRetry: () => ref.invalidate(apiGet(Req('backlinks/${widget.id}'))))),
      data: (row) {
        final siteId = row.map['site_id'].integer;
        final site = (ref.watch(bootProvider)?.sites ?? const <Site>[]).where((s) => s.id == siteId).toList();
        if (site.isEmpty) return Scaffold(appBar: AppBar(), body: Failed(ApiError("You don't have access to this.", noAccess: true)));
        final all = ref.watch(linksDataProvider(linksKey(site)));
        return all.when(
          skipLoadingOnReload: true,
          loading: () => Scaffold(appBar: AppBar(), body: const Loading()),
          error: (e, _) => Scaffold(appBar: AppBar(), body: Failed(e, onRetry: () => reloadLinks(ref))),
          data: (d) {
            final b = d.byId(widget.id) ?? Backlink(row.map, site.first.host);
            return _page(context, d, b);
          },
        );
      },
    );
  }

  Widget _page(BuildContext context, LinksData d, Backlink b) {
    final c = C.of(context);
    final edit = ref.watch(accessProvider).canEdit('backlinks');
    final answer = _answer(b);
    final spammy = looksSpammy(b) || b.disavow;
    final facts = d.facts[b.site] ?? const {};
    final google = _googleBody(b, facts);
    final index = _indexBody(context, b, facts);
    final label = trafficLabels[b.label];
    return DetailPage(
      title: b.domain,
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          DomainLogo(b.domain, size: 22),
          const SizedBox(width: 8),
          Expanded(child: SourceLink(b.src, text: pathOf(b.src))),
        ]),
        Row(children: [
          const SizedBox(width: 30),
          Text('→ ', style: TextStyle(color: c.muted)),
          Expanded(child: b.target == null ? const Text('—') : SourceLink(fullOn(b.site, b.target!), text: pathOf(fullOn(b.site, b.target!)))),
        ]),
      ]),
      bottom: Row(children: [
        if (edit) Expanded(child: FilledButton.icon(onPressed: () => openBacklinkForm(context, ref, data: d, edit: b), icon: const Icon(LucideIcons.pencil, size: 16), label: Text(tr('Edit')))),
        if (edit) const SizedBox(width: 8),
        if (ref.watch(accessProvider).canEdit('tasks')) Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => taskForBacklink(context, ref, b), icon: const Icon(LucideIcons.squareCheck, size: 16), label: Text(tr('Task')))),
        if (edit) const SizedBox(width: 8),
        if (edit)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.down),
            onPressed: () async {
              if (await deleteBacklink(context, ref, b) && context.mounted) context.canPop() ? context.pop() : context.go('/more/links');
            },
            child: Text(tr('Delete')),
          ),
      ]),
      children: [
        AnswerBox(tone: answer.$1, title: answer.$2, text: answer.$3, tip: answer.$4),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            QRow(label: tr('Link on the page?'), value: linkStatusPill(b.status), open: b.status == 'live' && b.check['checked_at'] == null, body: _checkBlock(context, b, edit)),
            if (google != null) ...[Divider(height: 1, color: c.line), QRow(label: tr('Does it pass value?'), tip: tr(appCheck), value: _googleValue(b), body: google)],
            if (index != null) ...[Divider(height: 1, color: c.line), QRow(label: tr('Your page in Google?'), value: _indexValue(b), open: indexBad(b.targetIndex), body: index)],
            _Effect(id: b.id),
            Divider(height: 1, color: c.line),
            QRow(
              label: tr('Traffic from this link'),
              value: b.label == 'no-ga4'
                  ? Text('—', style: TextStyle(color: c.muted))
                  : Text('${Fmt.n(b.visits ?? 0)} ${tr(b.visits == 1 ? 'visit' : 'visits')} · ${Fmt.n(b.leads ?? 0)} ${tr(b.leads == 1 ? 'lead' : 'leads')}', style: const TextStyle(fontWeight: FontWeight.w600)),
              body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (b.label == 'no-ga4')
                  Note(tr('GA4 not connected'))
                else if (label != null)
                  Row(children: [Pill(label.$1), const SizedBox(width: 6), Expanded(child: Text(tr(label.$2), style: Theme.of(context).textTheme.bodySmall))])
                else
                  Text(tr('No visits yet. Links hiding their source count as Direct.'), style: Theme.of(context).textTheme.bodySmall),
                if (b.hasUtm) ...[
                  if (b.utmSource != null) FactRow(tr('Source'), Text(b.utmSource!)),
                  if (b.utmMedium != null) FactRow(tr('Medium'), Text(b.utmMedium!)),
                  if (b.utmCampaign != null) FactRow(tr('Campaign'), Text(b.utmCampaign!)),
                ],
              ]),
            ),
            if (spammy) ...[
              Divider(height: 1, color: c.line),
              QRow(label: tr('Spam'), value: Pill(tr(b.disavow ? 'Marked as spam' : 'Likely spam'), tone: Tone.bad), body: _spamBody(context, b, edit)),
            ],
            Divider(height: 1, color: c.line),
            QRow(
              label: tr('Details'),
              value: Text(b.anchor ?? b.check['anchor'].str ?? '', overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted)),
              body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ..._details(context, b),
                if (!spammy) _spamBody(context, b, edit),
              ]),
            ),
          ]),
        ),
        _Related(b: b),
      ],
    );
  }

  /// [tone, headline, one sentence, its (i)]: is this link doing its job, and if not, the reason that matters most.
  (Tone, String, String?, String?) _answer(Backlink b) {
    final c = b.check;
    final r0 = b.reasons.isEmpty ? null : b.reasons.first;
    final firstReason = r0 == null ? '' : tr(reasonShort[r0] ?? r0);
    final firstTip = r0 == null ? null : (reasonTips[r0] == null ? null : tr(reasonTips[r0]!));
    final http = c['target_http'].integer;
    if (b.disavow) return (Tone.bad, tr('Marked as spam'), tr('In the disavow file.'), null);
    if (b.status == 'planned') return (Tone.idle, tr('Not placed yet'), null, null);
    if (b.status == 'lost') return (Tone.bad, tr('Link lost'), tr(c['outcome'] == 'page_gone' ? 'Page gone.' : 'Link gone from the page.'), null);
    if (http == 404 || http == 410) {
      return (Tone.bad, tr('Your page is gone'), trf('Answers {n}: redirect it to a live page.', {'n': http}), trf('Your target page answers {n}, so this link is wasted until the page redirects to a live one.', {'n': http}));
    }
    if ((c['misses'].number ?? 0) > 0) return (Tone.warn, tr('Missing on last check'), tr('Rechecked tomorrow before it counts as lost.'), null);
    if (movedTarget(b)) return (Tone.warn, tr('Points elsewhere'), tr(movedWhy), null);
    if (b.verdict == 'none') return (Tone.bad, tr(verdictWords['none']!), firstReason, firstTip);
    if (b.sourceIndex?['state'] == 'not_indexed') return (Tone.bad, tr('Linking page not indexed'), tr('Ask the site to get it indexed.'), tr('Ask the website to get it indexed, or the link passes nothing.'));
    if (indexBad(b.targetIndex)) return (Tone.warn, tr("Your page isn't indexed"), null, null);
    if (b.verdict == 'weak') return (Tone.warn, tr(verdictWords['weak']!), firstReason, firstTip);
    if (b.verdict == 'counts') return (Tone.good, tr(verdictWords['counts']!), tr('Live, and it passes value.'), tr(appCheck));
    if (c['outcome'] == 'unknown' && c['reason'] == 'home_page') return (Tone.warn, tr('Article address needed'), tr("Only the website's address is saved. Paste the article's address."), null);
    if (c['outcome'] == 'unknown') return (Tone.idle, tr("Couldn't check it"), tr('An unreadable page never counts as a lost link.'), null);
    return (Tone.idle, tr('Not checked'), null, null);
  }

  static const _unreadable = {
    'robots': 'Its robots.txt blocks the app.', 'turned_away': 'The site blocked the app.', 'rate_limited': 'The site asked the app to slow down.', 'network': "The site didn't answer.",
    'server': 'The server answered with an error.',
    'home_page': "Only the website's address is saved, and the app didn't find the article with your link. Edit the link and paste the article's address.",
    'refused': 'Not a public website.', 'not_html': "That address isn't a web page.", 'too_large': 'Page too large to read.', 'redirects': 'Too many redirects.', 'http_error': 'The page answered with an error.',
  };

  /// What the last check found, in one sentence (link-extras.js sentence).
  String _sentence(Backlink b) {
    final c = b.check;
    if (c['checked_at'] == null) {
      if (b.status == 'planned') return tr('Not checked. Planned links are read only on request.');
      return tr(c['every_days'].integer == 7 ? 'Not checked. Paid links are read weekly, or when you press Check.' : 'Not checked. Read monthly, or when you press Check.');
    }
    final when = stampWords(c['checked_at'].str);
    final outcome = c['outcome'].str;
    if (outcome == 'found') return '${tr('Checked on')} $when: ${tr(c['is_nofollow'] == true ? 'link there, nofollow.' : 'link there, passes value.')}';
    if (outcome == 'unknown' && c['reason'] == 'home_page') return '${tr('Checked on')} $when. ${tr(_unreadable['home_page']!)} ${tr('A home page without your link never counts as a lost link.')}';
    if (outcome == 'unknown') return "${tr("Couldn't check on")} $when. ${tr(_unreadable[c['reason'].str] ?? "That page couldn't be read.")} ${tr('An unreadable page never counts as a lost link.')}";
    final what = tr(outcome == 'page_gone' ? 'page gone.' : 'link gone from the page.');
    if (b.status == 'live' && (c['misses'].number ?? 0) > 0) return '${tr('Checked on')} $when: $what ${tr('Rechecked tomorrow before it counts as lost.')}';
    return '${tr('Checked on')} $when: $what';
  }

  Widget _checkBlock(BuildContext context, Backlink b, bool edit) {
    final c = b.check;
    String path(String? v) => (Uri.tryParse(v ?? '')?.path ?? v ?? '').replaceFirst(RegExp(r'/+$'), '');
    final differs = c['href'] != null && b.target != null && path(c['href'].str) != path(fullOn(b.site, b.target!)).replaceFirst(RegExp(r'^$'), '');
    bool moved(String? from, String? to) => to != null && from != null && to.replaceFirst(RegExp(r'/$'), '') != from.replaceFirst(RegExp(r'/$'), '');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(liveRegion: true, child: Text(_checking ? tr('Reading the page…') : _sentence(b), style: Theme.of(context).textTheme.bodyMedium)),
      if (c['outcome'] == 'found') ...[
        if (c['anchor'].str != null) FactRow(tr('Anchor on the page'), Text(c['anchor'].str!)),
        if (c['rel'].str != null) FactRow(tr('Link attributes'), Text(c['rel'].str!)),
        if (c['href'].str != null) FactRow(tr('Points to'), SourceLink(c['href'].str!, size: 12.5)),
        if (moved(b.src, c['final_url'].str)) FactRow(tr('Page moved to'), SourceLink(c['final_url'].str!, size: 12.5)),
        if (moved(c['href'].str, c['target_final_url'].str)) FactRow(tr('Your page redirects to'), SourceLink(c['target_final_url'].str!, size: 12.5)),
        if (differs) Note(tr('Links to your site, not to the logged target page.'), warn: true, icon: LucideIcons.triangleAlert),
      ],
      _History(id: b.id),
      if (edit && b.status != 'found')
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _checking ? null : () => _checkNow(b),
            icon: _checking ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.refreshCw, size: 16),
            label: Text(tr(_checking ? 'Checking…' : c['checked_at'] != null ? 'Refresh' : 'Check now')),
          ),
        ),
    ]);
  }

  /// Check now: POST backlinks/{id}/check, then GET backlinks/{id} until the check's time changes (link-extras.js checkNow).
  Future<void> _checkNow(Backlink b) async {
    final before = b.check['checked_at'].str;
    setState(() => _checking = true);
    try {
      await Api.instance.post('backlinks/${b.id}/check', {});
      Map<String, Object?>? last;
      await for (final row in poll('backlinks/${b.id}', done: (r) => Json(r['check']).map['checked_at'].str != before, first: const Duration(milliseconds: 1500), slowest: const Duration(milliseconds: 1500), most: const Duration(seconds: 90))) {
        last = row;
      }
      ref.invalidate(apiGet(Req('backlinks/${b.id}/checks')));
      ref.invalidate(apiGet(Req('backlinks/${b.id}')));
      await reloadLinks(ref);
      if (mounted) toast(context, tr(Json(last?['status']).str == 'lost' ? 'Link lost' : 'Link checked'));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message.startsWith('Still running') ? tr('Still waiting. Come back soon.') : tr(e.message));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Widget _googleValue(Backlink b) {
    final v = b.verdict;
    if (v == null) return Text(tr('Not checked'), style: TextStyle(color: C.of(context).muted));
    return Pill(tr(verdictWords[v]!), tone: v == 'counts' ? Tone.good : v == 'weak' ? Tone.warn : Tone.bad);
  }

  Widget? _googleBody(Backlink b, Map<String, Object?> facts) {
    final c = b.check;
    final out = <Widget>[];
    if (b.verdict != null) {
      if (b.verdict == 'counts') {
        out.add(Text(tr(countsWhy)));
      } else {
        for (final r in b.reasons) {
          out.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('• '),
            Expanded(child: Text(tr(reasonShort[r] ?? r))),
            if (reasonTips[r] != null) TapTipIcon(tr(reasonTips[r]!)),
          ]));
        }
      }
      String lang(Object? v) => (v.str ?? '').length >= 2 ? v.str!.substring(0, 2) : '';
      final a = lang(c['page_lang']), t = lang(c['target_lang']);
      if (a.isNotEmpty && t.isNotEmpty && a != t) out.add(Note(trf('Linking page in {a}, yours in {b}.', {'a': a.toUpperCase(), 'b': t.toUpperCase()})));
    }
    final src = _sourceLine(b, facts);
    if (src != null) out.add(src);
    final http = c['target_http'].integer;
    if ((http == 404 || http == 410) && _answer(b).$2 != tr('Your page is gone')) out.add(Note(trf('Answers {n}: redirect it to a live page.', {'n': http}), warn: true, icon: LucideIcons.triangleAlert));
    final g = b.gsc;
    if (g['seen'] != null || g['not_listed'] == true) {
      out.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          const BrandLogo('search console', size: 14),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${g['seen'] == 'page' ? tr('Search Console lists this page') : g['seen'] == 'site' ? tr('Search Console lists the site, not this page.') : tr('Not in your last Search Console upload.')}${g['crawled'] != null ? ' · ${tr('crawled')} ${dayWords(g['crawled'].str)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ]),
      ));
    }
    return out.isEmpty ? null : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }

  /// Is the linking page on Google: free signals, then a site: search.
  Widget? _sourceLine(Backlink b, Map<String, Object?> facts) {
    if (b.status != 'live') return null;
    final si = b.sourceIndex;
    if (si == null) {
      return Note(facts['site_search'] == true ? tr('The next check looks for the linking page on Google.') : tr('Connect a search tool, such as SerpApi, to see if Google has the linking page. Free searches only.'), icon: LucideIcons.search);
    }
    final via = si['via'] == 'Search Console' ? tr('Search Console lists the link') : si['via'] != null ? trf('a site: search on {tool}', {'tool': si['via']}) : '';
    final when = si['at'] != null ? ' · ${dayWords(si['at'].str)}' : '';
    return switch (si['state']) {
      'indexed' => Note('${tr('Linking page on Google')}: $via$when', icon: LucideIcons.circleCheck, good: true),
      'not_found' => Note('${tr('Not found on Google yet; searched again in a few days.')}$when', icon: LucideIcons.search),
      'not_indexed' => Note('${tr('Ask the site to get it indexed.')}$when', warn: true, icon: LucideIcons.triangleAlert),
      _ => null,
    };
  }

  Widget _indexValue(Backlink b) {
    final ix = b.targetIndex;
    if (ix == null) return Text(tr('Not checked'), style: TextStyle(color: C.of(context).muted));
    if (ix['state'] == 'indexed') return Pill(tr('Indexed'), tone: Tone.good);
    if (ix['state'] == 'error') return Text(tr("Couldn't check"), style: TextStyle(color: C.of(context).muted));
    return Pill(tr(ix['state'] == 'unknown' ? 'Unknown to Google' : 'Not indexed'), tone: Tone.bad);
  }

  Widget? _indexBody(BuildContext context, Backlink b, Map<String, Object?> facts) {
    if (b.status != 'live') return null;
    final ix = b.targetIndex;
    if (ix == null) {
      if (facts['index_check'] != true) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Connect Search Console to check if your page is indexed.'), style: Theme.of(context).textTheme.bodySmall),
          TextButton(onPressed: () => context.go('/more/settings'), child: Text(tr('Data sources'))),
        ]);
      }
      return Text(tr('Asked at the next check, or press Check.'), style: Theme.of(context).textTheme.bodySmall);
    }
    final url = ix['url'].str ?? '';
    final from = Text('${tr("From Search Console's URL Inspection")}${ix['checked'] != null ? ', ${dayWords(ix['checked'].str)}' : ''}.', style: TextStyle(fontSize: 12, color: C.of(context).muted));
    if (ix['state'] == 'error') return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Note(tr(ix['error'].str ?? ''), warn: true), from]);
    if (ix['state'] == 'indexed') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Flexible(child: SourceLink(url, text: pathOf(url))), if (ix['crawled'] != null) Text(' · ${tr('crawled')} ${dayWords(ix['crawled'].str)}')]),
        from,
      ]);
    }
    final why = ix['state'] == 'unknown'
        ? tr('Add it to your sitemap or request indexing in Search Console.')
        : '${tr("The link can't help it rank yet.")}${ix['coverage'] != null ? ' ${tr('Google says:')} “${ix['coverage']}”' : ''}';
    final page = pathOf(url);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SourceLink(url, text: page),
      Note(why, warn: true, icon: LucideIcons.triangleAlert),
      if (ix['google_canonical'] != null) Row(children: [Text('${tr("Google's main version:")} '), Flexible(child: SourceLink(ix['google_canonical'].str!, text: pathOf(ix['google_canonical'].str)))]),
      if (ref.watch(accessProvider).canEdit('tasks')) Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          icon: const Icon(LucideIcons.squareCheck, size: 16),
          label: Text(tr('Task')),
          onPressed: () => showNewTask(context, ref, title: '${tr('Get indexed:')} $page', siteId: b.siteId, about: TaskAbout(main: 'backlink', items: [
            {'kind': 'backlink', 'ref': '${b.id}', 'label': '${b.domain} → ${b.target == null ? '/' : pathOf(fullOn(b.site, b.target!))}'},
          ], source: {'type': 'backlink', 'label': page, 'host': b.site, 'facts': [ix['coverage'].str ?? tr('Not indexed')], 'link': '#backlinks', 'key': 'index|${b.site}|$page'})),
        ),
      ),
      from,
    ]);
  }

  Widget _spamBody(BuildContext context, Backlink b, bool edit) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('${looksSpammy(b) ? '${tr('Many outbound links or a spam score above 30.')} ' : ''}${tr('It goes in the disavow file.')}', style: Theme.of(context).textTheme.bodySmall),
      ),
      if (edit)
        Align(
          alignment: Alignment.centerLeft,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: b.disavow,
            title: Text(tr('Mark as spam')),
            subtitle: Text(tr('Mark a link you can\'t get removed and that could look paid or spammy.'), style: Theme.of(context).textTheme.bodySmall),
            onChanged: (_) => toggleDisavow(context, ref, b),
          ),
        ),
    ]);
  }

  /// Only what has a value, so a link with one field isn't a page of dashes.
  List<Widget> _details(BuildContext context, Backlink b) {
    Widget? fact(String label, String? v) => v == null || v.isEmpty ? null : FactRow(tr(label), Text(v));
    final a = anchors[b.anchorType];
    final anchorWord = a == null ? null : '${tr(a.$1)}${b.anchorByHand ? ' · ${tr('set by hand')}' : b.anchorRead != null ? ' · ${tr('from the page')}' : ''}';
    return [
      ?fact('Site', b.site),
      ?fact('Anchor text', b.anchor),
      ?fact('Anchor type', anchorWord),
      if (b.keyword != null) FactRow(tr('Keyword'), Text(b.keyword!)),
      ?fact('Link type', b.linkType == null ? null : tr(b.linkType!)),
      ?fact('Mediator', b.mediator),
      ?fact('Contact', b.contact),
      ?fact('Platform', b.platform),
      ?fact('Price', b.priceText ?? (b.cost != 0 ? '${b.cost}' : null)),
      ?fact('Billed', b.billedText),
      ?fact('Owner', b.owner),
      ?fact('Date placed', b.placed),
      ?fact('Due date', b.due),
      ?fact('Renewal date', b.renewal),
      ?fact('Notes', b.notes),
    ];
  }
}

/// Before and after: the target page's Search Console clicks around the day the link was placed.
class _Effect extends ConsumerWidget {
  const _Effect({required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(apiGet(Req('backlinks/$id/before-after'))).value.map;
    final c = C.of(context);
    final st = e['state'].str;
    if (st == null) return const SizedBox.shrink();
    Widget row(Widget value, Widget body) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Divider(height: 1, color: c.line), QRow(label: tr('Before and after'), value: value, body: body)]);
    if (st == 'waiting') {
      return row(Text(tr('Not ready yet'), style: TextStyle(color: c.muted)),
          Text('${tr('Waiting for Search Console data.')} ${tr('Ready on')} ${dayWords(e['ready_on'].str)}.', style: Theme.of(context).textTheme.bodySmall));
    }
    if (st == 'no_date') return row(Text('—', style: TextStyle(color: c.muted)), Text(tr(e['note'].str ?? 'It needs a target page and a date placed.'), style: Theme.of(context).textTheme.bodySmall));
    if (st != 'ok') return const SizedBox.shrink();
    String pct(num? v) => v == null ? '—' : '${v > 0 ? '+' : ''}${Fmt.n(v)}%';
    final before = e['before'].map, after = e['after'].map;
    return row(
      Text('${Fmt.n(before['clicks'].number)} → ${Fmt.n(after['clicks'].number)} ${tr('clicks')}', style: const TextStyle(fontWeight: FontWeight.w600)),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${tr('Target page clicks')} · ${e['days']} ${Words.lang == 'fr' ? 'j' : 'd'} ${tr('before')} / ${tr('after')}', style: Theme.of(context).textTheme.bodySmall),
        FactRow(tr('This page'), Text(pct(e['page_change'].number))),
        FactRow(tr('Whole site'), Text(pct(e['site_change'].number))),
        if (after['position'] != null) FactRow(tr('Position'), Text('${before['position'] == null ? '—' : Fmt.pos(before['position'].number)} → ${Fmt.pos(after['position'].number)}')),
        Text(tr('From Search Console. Timing, not proof of cause.'), style: TextStyle(fontSize: 12, color: c.muted)),
      ]),
    );
  }
}

/// Past checks, folded: an icon per outcome, the day, and what changed.
class _History extends ConsumerWidget {
  const _History({required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(apiGet(Req('backlinks/$id/checks'))).value.map['checks'].list;
    if (list.isEmpty) return const SizedBox.shrink();
    final c = C.of(context);
    const word = {'found': 'Link found', 'missing': 'Link not found', 'page_gone': 'Page gone', 'unknown': "Couldn't check"};
    String change(Map<String, Object?> x) {
      if (x['what'] == 'nofollow') return tr(x['after'] == true ? 'Now nofollow.' : 'No longer nofollow.');
      if (x['what'] == 'target') return '${tr('Now points to another page:')} ${x['before']} → ${x['after']}';
      return '${tr('Anchor changed:')} ${x['before']} → ${x['after']}';
    }

    return Fold(title: tr('Past checks'), hint: '${list.length}', children: [
      for (final raw in list.take(10))
        () {
          final x = raw.map;
          final o = x['outcome'].str ?? '';
          final (icon, col) = switch (o) {
            'found' => (LucideIcons.circleCheck, c.up),
            'missing' => (LucideIcons.x, c.down),
            'page_gone' => (LucideIcons.link2Off, c.down),
            _ => (LucideIcons.triangleAlert, c.warn),
          };
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(label: tr(word[o] ?? o), child: Icon(icon, size: 16, color: col)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${stampWords(x['checked_at'].str)}${x['trigger'] == 'button' ? ' · ${tr('by hand')}' : ''}', style: const TextStyle(fontSize: 13)),
                for (final ch in x['changes'].list) Text(change(ch.map), style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ]);
        }(),
    ]);
  }
}

/// Tasks linked to this link (tasks.js relatedTasks), open ones first.
class _Related extends ConsumerWidget {
  const _Related({required this.b});
  final Backlink b;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(accessProvider).can('tasks')) return const SizedBox.shrink();
    final tasks = ref.watch(apiGet(Req('tasks'))).value.map['tasks'].list.map((t) => t.map).where((t) {
      final host = t['site_host'].str;
      if (host != null && host != b.site) return false;
      return t['about'].map['items'].list.any((x) => x.map['kind'] == 'backlink' && x.map['ref'].str == '${b.id}');
    }).toList()
      ..sort((x, y) => (x['status'] == 'done' ? 1 : 0) - (y['status'] == 'done' ? 1 : 0));
    if (tasks.isEmpty) return const SizedBox.shrink();
    final c = C.of(context);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead('${tr('Related tasks')} ${tasks.length}'),
        for (final t in tasks)
          ListTile(
            title: Text(t['title'].str ?? '', style: TextStyle(decoration: t['status'] == 'done' ? TextDecoration.lineThrough : null)),
            subtitle: Text([
              t['status'].str == 'done' ? doneWord() : tr(switch (t['status'].str) { 'doing' => 'In progress', 'blocked' => 'Blocked', _ => 'To start' }),
              ?t['owner_label'].str,
              if (t['due'].str != null) Fmt.dayShort(t['due'].str!.substring(0, 10)),
            ].join(' · '), style: TextStyle(color: c.text2)),
            onTap: () => context.go('/work?tab=tasks'),
          ),
      ]),
    );
  }
}
