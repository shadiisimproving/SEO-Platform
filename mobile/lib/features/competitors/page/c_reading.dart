import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/poll.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../comp_common.dart';
import 'c_shared.dart';

/// How well the app reads a competitor's site, under its name: the watching state (comp-list.js watching()), how it is
/// followed (comp-reading.js followLine) and the notes with their Firecrawl buttons (comp-reading.js lines()).

const blockedText = "Blocks bots, so edits can't be tracked.";
const blockedTip = "This site doesn't allow automated visitors, so its edits can't be tracked. The app doesn't try to get past that.";

bool crawling(Map<String, dynamic> crawl) => crawl['status'] == 'queued' || crawl['status'] == 'running';
bool fcBusy(Map<String, dynamic> f) => f['status'] == 'queued' || f['status'] == 'running';

/// The state in a few words: "Read 3 h ago", "Reading…", "Blocked"… (tracking Off: "Paused").
String watchingWords(Map<String, dynamic> crawl, String tracking) {
  if (tracking == 'off') return tr('Paused');
  switch (crawl['status']) {
    case 'ok':
      return trf('Read {when}', {'when': Fmt.ago(crawl.s('finished_at'))});
    case 'running':
      return tr('Reading…');
    case 'queued':
      return tr('Waiting');
    case 'blocked':
      return tr('Blocked');
    case 'failed':
      return tr('Read failed');
    default:
      return tr('Not read yet');
  }
}

/// How the app follows the site: (short, full sentence), or null.
(String, String)? followLine(Map<String, dynamic> c) {
  if (c['status'] == 'blocked') return null;
  final w = c.m('follow');
  final known = c.i('pages_known') ?? 0;
  switch (w['mode']) {
    case 'all':
      return (tr('all pages daily'), many(known, 'Its {n} page is read daily; edits show next morning.', 'All {n} pages read daily; edits show next morning.'));
    case 'wordpress':
      return (tr('WordPress lists its edits'), tr('WordPress lists each edit, so edited pages are read the same night.'));
    case 'sitemap':
      return (tr('sitemap dates edits'), tr('Its sitemap dates edits, so edited pages are read the same night.'));
    case 'tiers':
      final rest = many(w.i('rest_every_days') ?? 1, '{n} day', '{n} days');
      return (
        trf('ranking pages daily, the rest every {rest}', {'rest': rest}),
        trf("Its sitemap doesn't date edits, so: your top {top} and main pages daily, other ranking or recently edited pages every {few} days, the rest every {rest}.",
            {'top': Fmt.n(w.i('top_rank') ?? 20), 'few': Fmt.n(w.i('every_few_days') ?? 3), 'rest': rest}),
      );
  }
  return null;
}

class _Note {
  _Note(this.kind, this.text, {this.tip, this.acts = const [], this.spin = false, this.progress});
  final String kind, text;
  final String? tip;
  final List<_Act> acts;
  final bool spin;
  final (int, int, String)? progress; // tried, known, left words
}

class _Act {
  _Act(this.action, this.label, {this.credits, this.weeklyOff = false, this.settings = false});
  final String action, label;
  final int? credits;
  final bool weeklyOff, settings;
}

/// The reading notes (only problems and Firecrawl), as comp-reading.js lines().
List<_Note> _lines(Map<String, dynamic> c, String tracking) {
  final f = c.m('firecrawl');
  final out = <_Note>[];
  final status = c.s('status');
  if (status == null || status == 'none' || tracking == 'off') return out;
  final connected = f.b('connected');
  _Act fc(String action, String label, int credits) => _Act(action, label, credits: credits);
  final connect = _Act('settings', tr('Open Settings'), settings: true);
  final known = c.i('pages_known') ?? 0;
  if (status == 'blocked') {
    out.add(_Note(
      'warn',
      [tr("Blocks bots: edits can't be tracked. Rankings and AI Overviews still work."), tr('Title changes in results still show, as “Search title changed”.'), if (connected) tr('Firecrawl can read it when you click.')].join(' '),
      tip: tr("This site doesn't allow automated visitors, so its edits can't be tracked. Rankings, AI Overviews and shared keywords still work."),
      acts: connected ? [fc('read', tr('Read with Firecrawl'), known.clamp(1, 50))] : [connect],
    ));
  } else {
    final listSource = c.s('list_source');
    final listedByFirecrawl = f['action'] == 'map' && f['status'] == 'ok' && known_(f['finished_at']);
    if ((listSource == 'links' || listSource == 'feed') && listedByFirecrawl) {
      final v = {'when': Fmt.ago(f.s('finished_at')), 'n': Fmt.n(known)};
      out.add(_Note('info', trf('No sitemap: Firecrawl listed all {n} pages {when}. List again now and then.', v),
          tip: trf('This site has no sitemap. Firecrawl listed its pages {when}, so the daily read watches all {n}. List them again now and then to find new pages.', v),
          acts: connected ? [fc('map', tr('List all pages'), 1)] : []));
    } else if (listSource == 'links') {
      out.add(_Note('warn', many(known, 'No sitemap: only the {n} page linked from its home page is watched.', 'No sitemap: only the {n} pages linked from its home page are watched.'),
          tip: many(known, "This site has no sitemap, so the app only finds the {n} page its home page links to. Pages deeper in the site aren't watched.",
              "This site has no sitemap, so the app only finds the {n} pages its home page links to. Pages deeper in the site aren't watched."),
          acts: connected ? [fc('map', tr('List all pages'), 1)] : [connect]));
    } else if (listSource == 'feed') {
      out.add(_Note('info', tr('No sitemap: only its home page and recent posts are watched.'),
          tip: tr("This site has no sitemap, only a news feed, so the app watches its home page and recent posts. Older pages aren't watched."),
          acts: connected ? [fc('map', tr('List all pages'), 1)] : [connect]));
    }
    if (c.b('list_capped')) {
      final most = {'most': Fmt.n(c.i('list_most') ?? 5000)};
      out.add(_Note('info', trf('Big sitemap: {most} pages watched, ranking pages first.', most),
          tip: trf('Their sitemap lists more than {most} pages. The app watches {most}: the pages that rank for your keywords first, then the rest in the sitemap\'s order.', most)));
    }
    if (known_(c['sitemap_cut'])) {
      out.add(_Note('warn', tr(c['sitemap_cut'] == 'waiting' ? "Part of the sitemap didn't load. The first read waits a few days for the whole list." : 'Sitemap incomplete: new pages may be missed.'),
          tip: tr("Part of the site's sitemap didn't load, or it has more sitemap files than the app reads. Pages listed only there aren't watched, so some new pages may not be reported.")));
    }
    final daysLeft = c.i('days_left');
    if (daysLeft != null && daysLeft > 0) {
      final tried = (c.i('pages_tried') ?? 0).clamp(0, known);
      final showBar = !c.b('baseline_done') && known > 0;
      out.add(_Note('info', trf('First read: {per} pages a day. Edits show after.', {'per': Fmt.n(c.i('per_day') ?? 300)}),
          progress: showBar ? (tried, known, many(daysLeft, '~{n} day left', '~{n} days left')) : null));
    }
    final js = c.i('js_only') ?? 0;
    if (js > 0) {
      out.add(_Note('warn', many(js, "{n} page needs JavaScript, so its words and edits aren't seen.", "{n} pages need JavaScript, so their words and edits aren't seen."),
          tip: many(js, "{n} page only shows its text with JavaScript, which the app can't run, so its words and edits aren't seen.",
              "{n} pages only show their text with JavaScript, which the app can't run, so their words and edits aren't seen."),
          acts: connected ? [fc('read', tr('Read with Firecrawl'), js.clamp(1, 50))] : [connect]));
    }
  }
  final fp = f.i('pages') ?? 0;
  if (fp > 0 && f.b('weekly')) {
    out.add(_Note('info', many(fp, '{n} page read with Firecrawl; checked weekly if it ranks.', '{n} pages read with Firecrawl; ranking ones checked weekly.'),
        acts: connected ? [fc('reread', tr('Check for edits'), fp.clamp(1, 50)), _Act('weekly-off', tr('Stop weekly check'), weeklyOff: true)] : []));
  } else if (fp > 0) {
    out.add(_Note('info', many(fp, '{n} page read with Firecrawl; check it for edits now and then.', '{n} pages read with Firecrawl; check them for edits now and then.'),
        tip: many(fp, '{n} page was read with Firecrawl. The daily read leaves it alone, so check it for edits now and then.',
            '{n} pages were read with Firecrawl. The daily read leaves them alone, so check them for edits now and then.'),
        acts: connected ? [fc('reread', tr('Check for edits'), fp.clamp(1, 50)), _Act('weekly', tr('Check weekly'))] : []));
  }
  if (fcBusy(f)) {
    out.add(_Note('info', f['status'] == 'queued' ? tr('Firecrawl starting…') : (f['action'] == 'map' ? tr('Firecrawl listing pages…') : trf('Firecrawl is reading: {done} of {asked} pages.', {'done': Fmt.n(f.i('done') ?? 0), 'asked': Fmt.n(f.i('asked') ?? 0)})), spin: true));
  } else if (known_(f['message']) && known_(f['finished_at']) && !(f['action'] == 'map' && f['status'] == 'ok')) {
    out.add(_Note(f['status'] == 'failed' ? 'crit' : 'good', '${tr(f.s('message')!)} ${'(${Fmt.ago(f.s('finished_at'))})'}'));
  }
  return out;
}

bool known_(Object? v) => v != null && v != '';

/// The header's reading part: state words + how it's followed, then the notes. Follows a read or a Firecrawl run while
/// it goes, and asks for the whole competitor again when it ends.
class ReadingBox extends ConsumerStatefulWidget {
  const ReadingBox({super.key, required this.comp, required this.profile, required this.head, required this.actions});
  final CompRef comp;
  final Map<String, dynamic> profile;

  /// The name block, given the state in words ("Read 3 h ago", "Reading…"), so it follows a read live.
  final Widget Function(String state) head;

  /// The buttons under the notes, given whether a read runs now and how to start one.
  final Widget Function(bool reading, VoidCallback readNow) actions;
  @override
  ConsumerState<ReadingBox> createState() => ReadingBoxState();
}

class ReadingBoxState extends ConsumerState<ReadingBox> {
  Map<String, dynamic>? _crawl; // newer than the profile's, while following
  StreamSubscription<Map<String, dynamic>>? _follow;
  bool _expanded = false;

  Map<String, dynamic> get crawl => _crawl ?? widget.profile.m('crawl');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (crawling(crawl) || fcBusy(crawl.m('firecrawl')))) follow();
    });
  }

  @override
  void didUpdateWidget(covariant ReadingBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.profile, widget.profile) && _follow == null) _crawl = null;
  }

  @override
  void dispose() {
    _follow?.cancel();
    super.dispose();
  }

  /// Follows the reading answer until neither the read nor Firecrawl is running, then asks for everything again.
  void follow({Map<String, dynamic>? start}) {
    if (start != null) setState(() => _crawl = start);
    _follow?.cancel();
    _follow = poll(readingReq(widget.comp).path, query: readingReq(widget.comp).query, done: (a) {
      final c = a.m('crawl');
      return !crawling(c) && !fcBusy(c.m('firecrawl'));
    }).listen((a) {
      if (mounted) setState(() => _crawl = a.m('crawl'));
    }, onError: (_) => _follow = null, onDone: () async {
      _follow = null;
      if (!mounted) return;
      await reloadCompetitor(ref, widget.comp);
      if (mounted) setState(() => _crawl = null);
    });
  }

  /// Refresh data: asks for a read (POST crawl), then follow the read.
  Future<void> readNow() async {
    try {
      await Api.instance.send('POST', 'competitors/${widget.comp.id}/crawl', query: {'site_id': widget.comp.siteId});
      if (!mounted) return;
      toast(context, tr('Reading its pages, 3 seconds apart. It can take a while.'));
      follow(start: {...crawl, 'status': 'queued'});
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
  }

  static const _words = {
    'map': ('List all its pages with Firecrawl?', '1 credit. Found pages join the free daily read, up to 300 a day.', 'List pages'),
    'read': ('Read these pages with Firecrawl?', '1 credit a page; ranking pages first.', 'Read them'),
    'reread': ('Check them for edits with Firecrawl?', '1 credit a page; oldest copies first. Any change shows as an edit.', 'Check them'),
    'weekly': ('Check them weekly with Firecrawl?', 'Ranking pages only, 1 credit each, weekly. Stop it here any time.', 'Yes, every week'),
  };

  /// Firecrawl: first what it costs and the credits left (GET firecrawl), nothing spent before the yes.
  Future<void> _firecrawl(String action) async {
    Map<String, dynamic> offer;
    try {
      offer = asMap(await Api.instance.get('competitors/${widget.comp.id}/firecrawl', query: {'site_id': widget.comp.siteId}));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
      return;
    }
    if (!mounted) return;
    final what = offer.m(action);
    if (what.isEmpty) {
      toast(context, tr('Nothing for Firecrawl to do now.'));
      return;
    }
    final credits = offer.m('credits');
    final left = credits.n('left');
    final leftWords = left != null
        ? trf('{left} of {of} credits left, until {date}.', {'left': Fmt.n(left), 'of': Fmt.n(credits.n('of')), 'date': aDate(credits['resets'])})
        : tr(offer.s('error') ?? 'Firecrawl gave no credit count.');
    final mostRun = offer.i('most_per_run') ?? 50;
    final pages = what.i('pages') ?? 1;
    final most = pages.clamp(1, mostRun);
    final tooFew = left != null && left < 1;
    final words = _words[action]!;
    final count = action == 'map' || action == 'weekly' ? null : (left != null ? most.clamp(1, left.toInt().clamp(1, most)) : most);
    final perWeek = action == 'weekly' ? ' ${many(pages, '{n} page, ~{n} credit a week.', '{n} pages, ~{n} credits a week.')}' : '';
    final field = TextEditingController(text: count?.toString() ?? '');
    final c = C.of(context);
    String? problem;
    var busy = false;
    final done = await openSheet<bool>(context, title: tr(words.$1), builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr(words.$2), style: TextStyle(color: c.text2)),
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.warnPale, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                const BrandLogo('firecrawl', size: 16),
                const SizedBox(width: 8),
                Expanded(child: Text('$leftWords$perWeek${count != null ? ' ${trf('At most {n} pages a click.', {'n': Fmt.n(mostRun)})}' : ''}', style: TextStyle(color: c.warn, fontWeight: FontWeight.w600))),
              ]),
            ),
            if (count != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TextField(controller: field, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: many(pages, 'Pages to read, of {n}:', 'Pages to read, of {n}:'))),
              ),
            if (problem != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(problem!, style: TextStyle(color: c.down))),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: tooFew || busy
                  ? null
                  : () async {
                      set(() => busy = true);
                      try {
                        if (action == 'weekly') {
                          await Api.instance.post('competitors/${widget.comp.id}/firecrawl/weekly', {'site_id': widget.comp.siteId, 'on': true});
                        } else {
                          final n = int.tryParse(field.text.trim());
                          await Api.instance.post('competitors/${widget.comp.id}/firecrawl', {
                            'site_id': widget.comp.siteId,
                            'action': action,
                            if (count != null) 'pages': (n ?? count).clamp(1, most),
                          });
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } on ApiError catch (e) {
                        set(() {
                          busy = false;
                          problem = tr(e.message);
                        });
                      }
                    },
              child: Text(tr(words.$3)),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          ]);
        }));
    if (done != true || !mounted) return;
    toast(context, tr(action == 'map' ? 'Firecrawl listing pages…' : action == 'weekly' ? 'Done. Firecrawl checks them weekly from tonight.' : 'Firecrawl is reading. Keeps going if you leave.'));
    follow();
  }

  Future<void> _weeklyOff() async {
    try {
      await Api.instance.post('competitors/${widget.comp.id}/firecrawl/weekly', {'site_id': widget.comp.siteId, 'on': false});
      if (!mounted) return;
      toast(context, tr('Weekly check stopped. Nothing more is spent.'));
      follow();
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final tracking = trackingOf(widget.profile);
    final cr = crawl;
    final status = cr.s('status');
    final how = tracking == 'off' ? null : followLine(cr);
    final notes = _lines(cr, tracking);
    final canAct = access.canEdit('competitors');
    final stateIcon = tracking == 'off'
        ? Icon(LucideIcons.pause, size: 14, color: c.text2)
        : status == 'ok'
            ? Icon(LucideIcons.circleCheck, size: 14, color: c.up)
            : status == 'running' || status == 'queued'
                ? SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: c.blue))
                : status == 'blocked'
                    ? Icon(LucideIcons.triangleAlert, size: 14, color: c.warn)
                    : status == 'failed'
                        ? Icon(LucideIcons.octagonAlert, size: 14, color: c.down)
                        : Icon(LucideIcons.clock, size: 14, color: c.text2);
    final readCount = cr.i('pages_read') ?? 0;
    final lines = <Widget>[widget.head(watchingWords(cr, tracking))];
    // How it's followed, and how far a read has got: "12 pages read · all pages daily".
    final bits = [if (status == 'running' && readCount > 0) many(readCount, '{n} page read', '{n} pages read'), if (how != null) how.$1];
    if (bits.isNotEmpty) {
      lines.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          stateIcon,
          const SizedBox(width: 6),
          Flexible(child: Text(bits.join(' · '), style: TextStyle(fontSize: 13, color: c.text2))),
          if (how != null) TapTip(message: how.$2, child: Padding(padding: const EdgeInsets.all(6), child: Icon(LucideIcons.info, size: 14, color: c.muted))),
        ]),
      ));
    }
    if (tracking != 'off' && status == 'failed') {
      lines.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ToneLine('crit', tr('Last read failed. Trying again at the next daily read; rankings still work.')),
          if (known_(cr['message'])) Padding(padding: const EdgeInsets.only(left: 23, top: 2), child: Text(tr(cr.s('message')!), style: TextStyle(fontSize: 12, color: c.text2))),
          if (canAct) Padding(padding: const EdgeInsets.only(left: 15), child: TextButton.icon(onPressed: readNow, icon: const Icon(LucideIcons.refreshCw, size: 15), label: Text(tr('Try again')))),
        ]),
      ));
    }
    // Several notes fold behind a line that counts them; the first stays in view.
    for (var i = 0; i < notes.length; i++) {
      if (i > 0 && !_expanded) break;
      lines.add(Padding(padding: const EdgeInsets.only(top: 8), child: _noteView(notes[i], canAct && access.canSpend(), access.canEdit('competitors'))));
    }
    if (notes.length > 1) {
      lines.add(Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _expanded = !_expanded),
          icon: Icon(_expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 15),
          label: Text(_expanded ? tr('Show less') : many(notes.length - 1, '{n} more note', '{n} more notes')),
        ),
      ));
    }
    lines.add(Padding(padding: const EdgeInsets.only(top: 12), child: widget.actions(crawling(cr), readNow)));
    return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines));
  }

  Widget _noteView(_Note n, bool canSpend, bool canEdit) {
    final c = C.of(context);
    final acts = <Widget>[];
    for (final a in n.acts) {
      if (a.settings) {
        acts.add(TextButton(onPressed: () => context.go('/more/settings'), child: Text(a.label)));
      } else if (a.weeklyOff) {
        if (canEdit) acts.add(TextButton(onPressed: _weeklyOff, child: Text(a.label)));
      } else if (canSpend) {
        acts.add(RowButton(a.credits == null ? a.label : '${a.label} · ${many(a.credits!, '~{n} credit', '~{n} credits')}', icon: LucideIcons.flame, onPressed: fcBusy(crawl.m('firecrawl')) ? null : () => _firecrawl(a.action)));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: ToneLine(n.kind, n.text, spin: n.spin)),
        if (n.tip != null) TapTip(message: n.tip!, child: Padding(padding: const EdgeInsets.fromLTRB(6, 0, 4, 4), child: Icon(LucideIcons.info, size: 14, color: c.muted))),
      ]),
      if (n.progress != null)
        Padding(
          padding: const EdgeInsets.only(left: 23, top: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              label: trf('{tried} of {known} pages read', {'tried': Fmt.n(n.progress!.$1), 'known': Fmt.n(n.progress!.$2)}),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(minHeight: 6, value: (n.progress!.$1 / n.progress!.$2).clamp(.02, 1).toDouble()),
              ),
            ),
            const SizedBox(height: 4),
            Text('${Fmt.n(n.progress!.$1)} ${trf('of {known} pages read', {'known': Fmt.n(n.progress!.$2)})} · ${n.progress!.$3}', style: TextStyle(fontSize: 12, color: c.text2)),
          ]),
        ),
      if (acts.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 19, top: 4), child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: acts)),
    ]);
  }
}
