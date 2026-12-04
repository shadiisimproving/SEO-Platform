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
import '../../common/note_sheet.dart';
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import '../list/add_sheet.dart';
import 'activity_tab.dart';
import 'c_reading.dart';
import 'c_shared.dart';
import 'changes_tab.dart';
import 'keywords_tab.dart';
import 'pages_tab.dart';
import 'pairs_tab.dart';
import 'questions_tab.dart';
import 'their_site_tab.dart';

/// A competitor's page (the approved mockup's "Competitor page"; the web's comp-list.js profileBody + comp-profile-tabs.js):
/// back row, logo and name, facts, how its site is read, Refresh data and Notes, four number cards, then swipeable tabs.
/// Address: `/competitors/<id>?site=<site id>&tab=<changes|keywords|pages|questions|activity|site|map|gaps|pairs|ai>`
class CompetitorPage extends ConsumerWidget {
  const CompetitorPage({super.key, required this.id, this.siteId, this.tab});
  final int id;
  final int? siteId;
  final String? tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final site = siteId ?? ref.watch(siteProvider);
    if (site != null) return _Page(comp: CompRef(id, site), tab: tab);
    // All sites: the competitor's own site is the first of mine that lists it.
    return ref.watch(_siteOf(id)).when(
          data: (s) => s == null
              ? Scaffold(appBar: AppBar(), body: Empty(tr('Competitor not found.'), icon: LucideIcons.crosshair, action: tr('Back to competitors'), onAction: () => context.go('/competitors')))
              : _Page(comp: CompRef(id, s), tab: tab),
          loading: () => Scaffold(appBar: AppBar(), body: const Loading()),
          error: (e, _) => Scaffold(appBar: AppBar(), body: Failed(e, onRetry: () => ref.invalidate(_siteOf(id)))),
        );
  }
}

final _siteOf = FutureProvider.autoDispose.family<int?, int>((ref, id) async {
  final sites = asMap(await Api.instance.get('links/sites')).ms('sites');
  for (final s in sites) {
    final sid = s.i('id');
    if (sid == null) continue;
    final list = asMap(await Api.instance.get('competitors', query: {'site_id': sid})).ms('competitors');
    if (list.any((c) => c.i('id') == id)) return sid;
  }
  return null;
});

/// The tabs, in the web's order (comp-profile-tabs.js TABS).
const _tabs = [
  ('changes', 'Changes', LucideIcons.clock),
  ('keywords', 'Keywords', LucideIcons.keyRound),
  ('pages', 'Pages', LucideIcons.fileText),
  ('questions', 'Questions', LucideIcons.messageCircleQuestion),
  ('activity', 'Activity', LucideIcons.activity),
  ('site', 'Their site', LucideIcons.globe),
  ('map', 'Site map', LucideIcons.network),
  ('gaps', 'Link gaps', LucideIcons.link2Off),
  ('pairs', 'Page vs page', LucideIcons.columns3),
  ('ai', 'AI', LucideIcons.sparkles),
];

String _name(Map<String, dynamic> p) {
  final d = p.s('display');
  return d == null || d.isEmpty ? (p.s('host') ?? '') : d;
}

String _tracking(Map<String, dynamic> p) => p.s('tracking') ?? 'on';

class _Page extends ConsumerStatefulWidget {
  const _Page({required this.comp, this.tab});
  final CompRef comp;
  final String? tab;
  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page> with SingleTickerProviderStateMixin {
  late final TabController _tabsCtl;
  final _kwPick = ValueNotifier<String?>(null);

  @override
  void initState() {
    super.initState();
    final start = _tabs.indexWhere((t) => t.$1 == widget.tab);
    _tabsCtl = TabController(length: _tabs.length, vsync: this, initialIndex: start < 0 ? 0 : start);
  }

  /// Opened again with another ?tab= (a link from elsewhere while this page is open): go to that tab.
  @override
  void didUpdateWidget(covariant _Page old) {
    super.didUpdateWidget(old);
    if (widget.tab != old.tab && widget.tab != null) _goTab(widget.tab!);
  }

  @override
  void dispose() {
    _tabsCtl.dispose();
    _kwPick.dispose();
    super.dispose();
  }

  void _goTab(String id, {String? kw}) {
    final i = _tabs.indexWhere((t) => t.$1 == id);
    if (i >= 0) _tabsCtl.animateTo(i);
    if (kw != null) _kwPick.value = kw;
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/competitors');
    }
  }

  @override
  Widget build(BuildContext context) {
    final comp = widget.comp;
    final profile = ref.watch(apiGet(profileReq(comp)));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: profile.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          data: (raw) => _body(asMap(raw)),
          loading: () => ListView(children: [_backRow(null), const Loading()]),
          error: (e, _) => ListView(children: [_backRow(null), Failed(e, onRetry: () => ref.invalidate(apiGet(profileReq(comp))))]),
        ),
      ),
    );
  }

  Widget _backRow(Map<String, dynamic>? p) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 2),
      child: Row(children: [
        IconButton(onPressed: _back, tooltip: tr('Back to competitors'), icon: const Icon(LucideIcons.chevronLeft)),
        InkWell(onTap: _back, child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(tr('Competitors'), style: TextStyle(fontWeight: FontWeight.w600, color: c.text2)))),
        const Spacer(),
        if (p != null)
          PopupMenuButton<String>(
            tooltip: tr('More'),
            icon: const Icon(LucideIcons.ellipsis),
            onSelected: (v) => _menu(v, p),
            itemBuilder: (_) => [
              if (access.canEdit('competitors'))
                PopupMenuItem(value: 'tracking', child: _menuItem(LucideIcons.eye, trf('Tracking: {state}', {'state': trackingLabel(_tracking(p))}))),
              PopupMenuItem(value: 'open', child: _menuItem(LucideIcons.externalLink, tr('Open their site'))),
              if (access.canEdit('notes')) PopupMenuItem(value: 'note', child: _menuItem(LucideIcons.notebookPen, tr('Add a note'))),
              if (access.canEdit('tasks')) PopupMenuItem(value: 'task', child: _menuItem(LucideIcons.plus, tr('Task'))),
              if (access.canEdit('competitors')) PopupMenuItem(value: 'remove', child: _menuItem(LucideIcons.trash2, tr('Remove'), danger: true)),
            ],
          ),
      ]),
    );
  }

  Widget _menuItem(IconData icon, String label, {bool danger = false}) {
    final c = C.of(context);
    return Row(children: [Icon(icon, size: 18, color: danger ? c.down : c.text2), const SizedBox(width: 12), Text(label, style: TextStyle(color: danger ? c.down : c.text))]);
  }

  Future<void> _menu(String v, Map<String, dynamic> p) async {
    final comp = widget.comp;
    final name = _name(p);
    switch (v) {
      case 'tracking':
        final to = await pickTracking(context, id: comp.id, siteId: comp.siteId, current: _tracking(p), name: name);
        if (to != null) await Future.wait([reloadCompetitor(ref, comp), reloadCompetitorsScreen(ref, ref.read(siteProvider))]);
      case 'open':
        await openLink('https://${p.s('host')}/');
      case 'note':
        await showAddNote(context, ref, NoteAbout('competitor', label: name, siteId: comp.siteId, competitorId: comp.id));
      case 'task':
        await showNewTask(context, ref, title: '$name: ', siteId: comp.siteId, about: _about(p));
      case 'remove':
        final siteHost = ref.read(bootProvider)?.sites.where((s) => s.id == comp.siteId).firstOrNull?.host ?? '';
        final router = GoRouter.of(context);
        final box = ProviderScope.containerOf(context, listen: false);
        final gone = await removeCompetitor(context, id: comp.id, siteId: comp.siteId, name: name, host: p.s('host') ?? '', source: p.s('source'), siteHost: siteHost,
            onChanged: () => reloadCompetitorsIn(box, box.read(siteProvider)));
        if (gone) router.go('/competitors');
    }
  }

  TaskAbout _about(Map<String, dynamic> p) => TaskAbout(main: 'competitor', items: [
        {'kind': 'competitor', 'ref': '${widget.comp.id}', 'label': p.s('host') ?? ''},
      ]);

  /// Why this site's keyword numbers aren't known (comp-setup.js keywordsUnknown): no list, or a list never checked.
  String _kwUnknown() {
    final rivals = ref.watch(apiGet(Req('collective/rivals', {'site_id': widget.comp.siteId}))).value;
    final cov = asMap(rivals).m('coverage');
    if (rivals == null) return '';
    if ((cov.i('keywords') ?? 0) == 0) return 'no-keywords';
    if ((cov.i('checked') ?? 0) == 0) return 'unchecked';
    return '';
  }

  Widget _body(Map<String, dynamic> p) {
    final comp = widget.comp;
    final insightsAnswer = ref.watch(apiGet(insightsReq(comp)));
    final ins = insightsAnswer.hasValue ? asMap(insightsAnswer.value) : null;
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final tracking = _tracking(p);
    final allSites = ref.watch(siteProvider) == null;
    final header = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _backRow(p),
      ReadingBox(
        comp: comp,
        profile: p,
        head: (state) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            DomainLogo(p.s('host') ?? '', size: 48, them: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(_name(p), style: Theme.of(context).textTheme.headlineSmall)),
                const SizedBox(height: 2),
                Who('${tr('Competitor')} · $state'),
                if (allSites && p.m('site').s('host') != null)
                  Padding(padding: const EdgeInsets.only(top: 2), child: Text(trf('compared with {site}', {'site': p.m('site').s('host')}), style: TextStyle(fontSize: 12.5, color: c.text2))),
              ]),
            ),
          ]),
          _facts(ins),
        ]),
        actions: (reading, readNow) => Row(children: [
          if (tracking != 'off' && access.canEdit('competitors'))
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: reading ? null : readNow,
                icon: reading ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.refreshCw, size: 16),
                label: Text(tr('Refresh data')),
              ),
            ),
          if (tracking != 'off' && access.canEdit('competitors') && access.can('notes')) const SizedBox(width: 8),
          // Notes takes only its own width, so "Actualiser les données" fits on one line beside it.
          if (access.can('notes'))
            Flexible(
              flex: tracking != 'off' && access.canEdit('competitors') ? 0 : 1,
              fit: tracking != 'off' && access.canEdit('competitors') ? FlexFit.loose : FlexFit.tight,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: () => _notes(p),
                icon: const Icon(LucideIcons.notebookPen, size: 16),
                label: Text(tr('Notes')),
              ),
            ),
        ]),
      ),
      ..._cards(p, ins),
      const SizedBox(height: 6),
    ]);
    return NestedScrollView(
      headerSliverBuilder: (context, _) => [
        SliverToBoxAdapter(child: header),
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabsHeader(
            TabBar(
              controller: _tabsCtl,
              isScrollable: true,
              tabs: [for (final t in _tabs) Tab(text: tr(t.$2))],
            ),
            Theme.of(context).scaffoldBackgroundColor,
          ),
        ),
      ],
      body: TabBarView(controller: _tabsCtl, children: [
        for (final t in _tabs) _tab(t.$1, p),
      ]),
    );
  }

  Widget _tab(String id, Map<String, dynamic> p) {
    final comp = widget.comp;
    switch (id) {
      case 'changes':
        return ChangesTab(comp);
      case 'keywords':
        return KeywordsTab(comp, pick: _kwPick, unknown: _kwUnknown());
      case 'pages':
        return PagesTab(comp);
      case 'questions':
        return QuestionsTab(comp);
      case 'activity':
        return ActivityTab(comp);
      case 'site':
        return TheirSiteTab(comp);
      case 'pairs':
        return PairsTab(comp);
      case 'map':
        return _OtherArea(
          icon: LucideIcons.network,
          title: tr('Site map'),
          text: tr("Their pages as a map, by folder or by links, beside yours."),
          button: tr('Open the site map'),
          go: '/more/pages?tab=map&competitor=${comp.id}',
        );
      case 'gaps':
        return _OtherArea(
          icon: LucideIcons.link2Off,
          title: tr('Link gaps'),
          text: tr("Sites that link to them and not to you."),
          button: tr('Open Link gaps'),
          go: '/more/links?tab=gaps&competitor=${comp.id}',
        );
      default:
        return _OtherArea(
          icon: LucideIcons.sparkles,
          title: tr('AI'),
          text: tr("Where AI Overviews cite them, and where they cite you."),
          button: tr('Open AI Overview watch'),
          go: '/keywords?tab=ai-watch&competitor=${comp.id}',
        );
    }
  }

  /// One line of facts under the name, only what's known (comp-profile-tabs.js factsLine).
  Widget _facts(Map<String, dynamic>? ins) {
    final f = ins?.m('facts') ?? const <String, dynamic>{};
    final out = <String>[];
    final first = f.s('first_capture');
    if (first != null && first.length >= 7 && Day.valid(first.substring(0, 10))) out.add(trf('Online since {date}', {'date': monthYear(first.substring(0, 10))}));
    if (f.n('da') != null) out.add(trf('DA {n}', {'n': Fmt.n(f.n('da'))}));
    if (known(f.s('cms'))) out.add(f.s('cms')!);
    final langs = f.l('languages');
    if (langs.isNotEmpty) out.add(langs.map((l) => languageName('$l')).join(', '));
    if (out.isEmpty) return const SizedBox(height: 8);
    return Padding(padding: const EdgeInsets.only(top: 10), child: Text(out.join(' · '), style: TextStyle(fontSize: 12.5, color: C.of(context).text2)));
  }

  /// The four number cards and the verdict (comp-profile-tabs.js tiles + answer).
  List<Widget> _cards(Map<String, dynamic> p, Map<String, dynamic>? ins) {
    final c = C.of(context);
    final cmp = p.m('compare');
    final f = ins?.m('facts') ?? const <String, dynamic>{};
    final off = _tracking(p) != 'on';
    final unknown = _kwUnknown();
    final kwKnown = !off && unknown.isEmpty;
    final why = off ? tr('Not tracked for keywords.') : tr('Keywords not checked.');
    final blocked = p.m('crawl').s('status') == 'blocked';
    final theirPages = blocked ? null : f.i('pages');
    final myPages = f.i('my_pages');
    String fig(num? v) => v == null ? '—' : Fmt.n(v);
    final shared = cmp.i('shared') ?? 0;
    final new30 = cmp.m('pages').m('theirs').i('new_pages_30d');
    final pagesSub = myPages != null && myPages > 0
        ? trf('{mine} yours · {theirs} theirs', {'mine': Fmt.n(myPages), 'theirs': theirPages == null ? '—' : Fmt.n(theirPages)})
        : theirPages == null
            ? (blocked ? tr('Their site blocks bots') : tr('Not read yet'))
            : tr('Theirs · yours once read');
    final cards = <Widget>[
      NumCard(
        label: tr('Shared keywords'),
        value: kwKnown ? fig(cmp.i('shared')) : '—',
        under: Text(!kwKnown ? why : (shared > 0 ? trf('They lead {they}, you lead {mine}', {'they': Fmt.n(cmp.i('they_ahead') ?? 0), 'mine': Fmt.n(cmp.i('i_ahead') ?? 0)}) : tr('No shared keyword'))),
        onTap: () => _goTab('keywords', kw: 'shared'),
      ),
      NumCard(
        label: tr('Only them'),
        value: kwKnown ? fig(cmp.i('theirs_only')) : '—',
        under: kwKnown ? Who(tr("They rank, you don't"), lines: 2) : Text(why),
        onTap: () => _goTab('keywords', kw: 'theirs_only'),
      ),
      NumCard(
        label: tr('Only you'),
        value: kwKnown ? fig(cmp.i('mine_only')) : '—',
        under: kwKnown ? Who(tr("You rank, they don't"), you: true, lines: 2) : Text(why),
        onTap: () => _goTab('keywords', kw: 'mine_only'),
      ),
      NumCard(
        label: tr('Pages'),
        value: fig(theirPages),
        under: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(pagesSub),
          if (!blocked && new30 != null && new30 > 0) Text(trf('+{n} in 30 days', {'n': Fmt.n(new30)}), style: TextStyle(color: c.themText, fontWeight: FontWeight.w600)),
        ]),
        onTap: () => _goTab('pages'),
      ),
      if (f.n('da') != null || f.n('my_da') != null)
        NumCard(
          label: tr('Authority'),
          value: fig(f.n('da')),
          under: Text(f.n('my_da') != null ? trf('Yours {n}', {'n': Fmt.n(f.n('my_da'))}) : tr('Their score; yours not looked up')),
          onTap: () => _goTab('site'),
        ),
    ];
    // The verdict on shared keywords, in words with an icon (never colour alone), and what's missing.
    final they = cmp.i('they_ahead') ?? 0, mine = cmp.i('i_ahead') ?? 0;
    final missing = <String>[
      if (!off && shared == 0 && (cmp.i('theirs_only') ?? 0) == 0 && unknown.isEmpty) tr('No ranking check has seen you both yet.'),
      if ((f.i('my_pages') ?? 0) == 0 && ins != null) tr("Your site isn't read yet: no page comparison."),
    ];
    final verdict = !off && shared > 0
        ? (mine == they
            ? (LucideIcons.equal, c.text2, tr('Level'))
            : mine > they
                ? (LucideIcons.arrowUp, c.up, tr("You're ahead"))
                : (LucideIcons.arrowDown, c.warn, tr("They're ahead")))
        : null;
    final note = off ? trackingNote(_tracking(p), short: true) : (unknown == 'no-keywords' ? tr('No keyword list yet.') : unknown == 'unchecked' ? tr('Keywords not checked.') : null);
    return [
      NumGrid(cards),
      if (verdict != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Row(children: [
            Text('${tr('On shared keywords')}${Words.lang == 'fr' ? ' : ' : ': '}', style: TextStyle(fontSize: 13, color: c.text2)),
            Icon(verdict.$1, size: 15, color: verdict.$2),
            const SizedBox(width: 4),
            Text(verdict.$3, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: verdict.$2)),
          ]),
        ),
      if (note != null) QuietNote(note, icon: off ? LucideIcons.pause : LucideIcons.info, margin: const EdgeInsets.fromLTRB(12, 4, 12, 4)),
      if (missing.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: ToneLine('info', missing.join(' '))),
    ];
  }

  /// Notes: this competitor's notes (GET notes?scope=competitor&competitor_id), and Add a note.
  Future<void> _notes(Map<String, dynamic> p) async {
    final comp = widget.comp;
    final canAdd = ref.read(accessProvider).canEdit('notes');
    final req = Req('notes', {'scope': 'competitor', 'competitor_id': comp.id});
    await openSheet<void>(context, title: trf('Notes about {name}', {'name': _name(p)}), tall: true, builder: (ctx) => Consumer(builder: (ctx, ref, _) {
          final c = C.of(ctx);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (canAdd)
              FilledButton.icon(
                onPressed: () async {
                  final saved = await showAddNote(ctx, ref, NoteAbout('competitor', label: _name(p), siteId: comp.siteId, competitorId: comp.id));
                  if (saved) await reload(ref, req);
                },
                icon: const Icon(LucideIcons.plus, size: 16),
                label: Text(tr('Add a note')),
              ),
            const SizedBox(height: 8),
            Loaded(req, blocks: 2, data: (raw) {
              final notes = asMap(raw).ms('notes');
              if (notes.isEmpty) return Empty(tr('No notes yet.'), icon: LucideIcons.notebookPen);
              return Column(children: [
                for (final n in notes)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.s('body') ?? '', style: const TextStyle(fontSize: 14, height: 1.4)),
                      const SizedBox(height: 6),
                      Text([if (known(n.s('created_by'))) n.s('created_by')!, Fmt.ago(n.s('updated_at') ?? n.s('created_at'))].join(' · '), style: TextStyle(fontSize: 12, color: c.muted)),
                    ]),
                  ),
              ]);
            }),
          ]);
        }));
  }
}

/// Site map, Link gaps and AI open their own areas with this competitor picked.
class _OtherArea extends StatelessWidget {
  const _OtherArea({required this.icon, required this.title, required this.text, required this.button, required this.go});
  final IconData icon;
  final String title, text, button, go;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: [
      Panel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(icon, size: 20, color: c.themText), const SizedBox(width: 8), Text(title, style: Theme.of(context).textTheme.titleMedium)]),
          const SizedBox(height: 6),
          Text(text, style: TextStyle(color: c.text2)),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: () => context.go(go), icon: const Icon(LucideIcons.arrowRight, size: 16), label: Text(button)),
        ]),
      ),
    ]);
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader(this.bar, this.bg);
  final TabBar bar;
  final Color bg;
  @override
  double get minExtent => bar.preferredSize.height;
  @override
  double get maxExtent => bar.preferredSize.height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => Container(color: bg, child: bar);
  @override
  bool shouldRebuild(_TabsHeader old) => old.bar != bar || old.bg != bg;
}

/// "Jan 2017" in the language on screen.
String monthYear(String day) {
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const fr = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  final d = Day.parse(day);
  return '${(Words.lang == 'fr' ? fr : en)[d.month - 1]} ${d.year}';
}

/// A language's name from its code, in the language on screen (the web uses Intl.DisplayNames).
String languageName(String code) {
  const names = {
    'en': ('English', 'anglais'), 'fr': ('French', 'français'), 'ar': ('Arabic', 'arabe'), 'ja': ('Japanese', 'japonais'), 'de': ('German', 'allemand'),
    'es': ('Spanish', 'espagnol'), 'it': ('Italian', 'italien'), 'pt': ('Portuguese', 'portugais'), 'ru': ('Russian', 'russe'), 'zh': ('Chinese', 'chinois'),
    'nl': ('Dutch', 'néerlandais'), 'hi': ('Hindi', 'hindi'), 'ur': ('Urdu', 'ourdou'), 'fa': ('Persian', 'persan'), 'tr': ('Turkish', 'turc'),
    'ko': ('Korean', 'coréen'), 'pl': ('Polish', 'polonais'), 'sv': ('Swedish', 'suédois'), 'he': ('Hebrew', 'hébreu'), 'el': ('Greek', 'grec'),
  };
  final base = code.toLowerCase().split(RegExp('[-_]')).first;
  final n = names[base];
  if (n == null) return code.toUpperCase();
  return Words.lang == 'fr' ? n.$2 : n.$1;
}
