import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/note_sheet.dart';
import 'common.dart';
import 'page_view.dart' show OutlineList, headingOutline;

/// Pages → Site map (design/mockups/site-map.js): one website's pages as a tree. On the phone a collapsible outline by
/// default, with the same four groupings, branch colours, comment and link counts, search, Open all / Close all; and a
/// Map mode with a pinch-zoom tree. A node opens its sheet: what the reader saw, links to and from, 28-day clicks,
/// comments, Open in Pages. `?competitor=<id>` opens a competitor's site.

const _views = [('folders', 'By folders'), ('category', 'By category'), ('links', 'By links'), ('inlinks', 'Internal links')];
const _viewTips = {
  'folders': 'Grouped by the folders in each page\'s address',
  'category': 'Each page under the category it says it belongs to',
  'links': 'How many clicks each page is from the home page',
  'inlinks': 'How many of your pages link to each page',
};
const _hues = 8; // the 9th (index 8) is the grey of a group of loose pages
const _first = 12, _step = 24;

/// Branch colours, the same eight as site-map.css (.sm-b0 … .sm-b7), light and dark. Not in the toolkit's tokens.
const _branchLight = [Color(0xFF0B7F72), Color(0xFFB45309), Color(0xFFBE185D), Color(0xFF15803D), Color(0xFF0369A1), Color(0xFFB91C1C), Color(0xFFA21CAF), Color(0xFF4D7C0F)];
const _branchDark = [Color(0xFF5EEAD4), Color(0xFFFBBF24), Color(0xFFF9A8D4), Color(0xFF86EFAC), Color(0xFF7DD3FC), Color(0xFFFCA5A5), Color(0xFFF0ABFC), Color(0xFFBEF264)];

Color branchColour(BuildContext context, int? hue) {
  final c = C.of(context);
  if (hue == null || hue >= _hues) return c.muted;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return (dark ? _branchDark : _branchLight)[hue % _hues];
}

class SmNode {
  SmNode(this.box, this.id);
  final Map<String, dynamic> box;
  final int id;
  final List<SmNode> kids = [];
  SmNode? up;
  int depth = 0;
  int? hue;
  bool hub = false;
  String? show;
  String get kind => box.s('kind') ?? 'page';
  String get label => box.s('label') ?? '';
  String get path => box.s('path') ?? '';
  String? get url => box.s('url');
  int get pages => box.i('pages') ?? 0;
  int get notes => box.i('notes') ?? 0;
  int? get inlinks => box.i('inlinks');
  bool get unread => box['read'] == false && kind == 'page';
  String get fold => '$label $path'.toLowerCase();
  bool get hasKids => kids.isNotEmpty;
}

class SmTree {
  SmTree(this.nodes, this.root);
  final List<SmNode> nodes;
  final SmNode? root;

  /// The server's flat list as a tree, with each main branch's colour, the same rules as site-map.js treeOf.
  static SmTree of(List<Map<String, dynamic>> boxes) {
    final nodes = [for (var i = 0; i < boxes.length; i++) SmNode(boxes[i], boxes[i].i('id') ?? i)];
    final byId = {for (final n in nodes) n.id: n};
    for (final n in nodes) {
      final p = n.box.i('parent');
      if (p != null && byId[p] != null) {
        n.up = byId[p];
        n.up!.kids.add(n);
      }
    }
    void depthOf(SmNode n, int d) {
      n.depth = d;
      for (final k in n.kids) {
        depthOf(k, d + 1);
      }
    }

    final root = nodes.isEmpty ? null : nodes.first;
    if (root != null) depthOf(root, 0);
    void paint(SmNode n, int hue) {
      n.hue = hue;
      for (final k in n.kids) {
        paint(k, hue);
      }
    }

    int size(SmNode n) => n.pages + (n.kind == 'page' ? 1 : 0);
    var turn = 0;
    void head(SmNode n, int hue) {
      paint(n, hue);
      n.hub = true;
    }

    void share(SmNode parent) {
      final total = parent.kids.fold<int>(0, (s, k) => s + size(k));
      for (final kid in parent.kids) {
        if (kid.kind == 'group' && kid.box['open'] == true) {
          head(kid, kid.box.i('hue') ?? (turn++ % _hues));
          continue;
        }
        if (kid.kind == 'group') {
          kid.hue = _hues;
          for (final page in kid.kids) {
            paint(page, turn++ % _hues);
          }
          continue;
        }
        final big = kid.kids.length >= 2 && total >= 10 && size(kid) >= .6 * total;
        if (big) {
          kid.hue = _hues;
          share(kid);
          continue;
        }
        if (parent != root && kid.kids.isEmpty) {
          paint(kid, turn++ % _hues);
          continue;
        }
        head(kid, turn++ % _hues);
      }
    }

    if (root != null) share(root);
    // Pages with the very same title show their address instead.
    for (final n in nodes) {
      final titled = <String, List<SmNode>>{};
      for (final k in n.kids.where((k) => k.kind == 'page')) {
        titled.putIfAbsent(k.label.toLowerCase(), () => []).add(k);
      }
      for (final twins in titled.values) {
        if (twins.length > 1) {
          for (final k in twins) {
            if (k.path.isNotEmpty) k.show = k.path;
          }
        }
      }
    }
    return SmTree(nodes, root);
  }

  /// Open at the start: the home page, and its branches while the map stays small enough to read at a glance.
  Set<int> firstOpen() {
    final open = <int>{};
    final r = root;
    if (r == null) return open;
    open.add(r.id);
    var rows = math.min(r.kids.length, _first + 1);
    for (final kid in r.kids.take(_first)) {
      final extra = math.min(kid.kids.length, _first + 1) - 1;
      if (kid.kids.isNotEmpty && (kid.kind != 'group' || kid.box['open'] == true) && rows + extra <= 28) {
        open.add(kid.id);
        rows += extra;
      }
    }
    return open;
  }
}

class SiteMapScreen extends ConsumerStatefulWidget {
  const SiteMapScreen({super.key});
  @override
  ConsumerState<SiteMapScreen> createState() => _SiteMapScreenState();
}

class _MapState {
  String view = 'folders';
  final open = <String, Set<int>>{};
  final more = <String, Map<int, int>>{};
}

class _SiteMapScreenState extends ConsumerState<SiteMapScreen> {
  final _states = <String, _MapState>{}; // "site:1" / "competitor:4" → its own view, open branches
  int? _rival; // competitor shown, or null for my own site
  String? _rivalHost;
  bool _askedParam = false;
  String _q = '';
  bool _mapMode = false;
  Map<String, dynamic>? _reading;
  StreamSubscription<Map<String, dynamic>>? _watch;
  final _search = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_askedParam) return;
    _askedParam = true;
    try {
      final q = GoRouterState.of(context).uri.queryParameters;
      final id = int.tryParse(q['competitor'] ?? '');
      if (id != null) _rival = id;
      final view = q['view'];
      if (_views.any((v) => v.$1 == view)) _pendingView = view;
    } catch (_) {
      /* not opened through the router */
    }
  }

  String? _pendingView;

  @override
  void dispose() {
    _watch?.cancel();
    _search.dispose();
    super.dispose();
  }

  Map<String, Object?> _who(int siteId) => _rival != null ? {'competitor_id': _rival} : {'site_id': siteId};
  String _key(int siteId) => _rival != null ? 'competitor:$_rival' : 'site:$siteId';

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final siteId = ref.watch(siteProvider);
    final boot = ref.watch(bootProvider);
    if (siteId == null) {
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          // As on the web (site-map.js data-sm-pick → UI.pickSite), picking here sets the app's site: said before and after.
          Empty(tr('Pick a website'), detail: '${tr('A map shows one website at a time.')} ${tr('Picking one here switches the whole app to it, as the site menu at the top does.')}', icon: LucideIcons.network),
          for (final s in boot?.sites ?? const <Site>[])
            Panel(
              onTap: () {
                ref.read(siteProvider.notifier).set(s.id);
                toast(context, trf('The whole app now shows {site}. Change it in the site menu at the top.', {'site': s.host}));
              },
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  DomainLogo(s.host, them: false),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(s.host, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
                ],
              ),
            ),
        ],
      );
    }
    final host = ref.watch(siteHostProvider) ?? '';
    final rivalsReq = Req('competitors', {'site_id': siteId});
    final rivals = [for (final r in asMap(ref.watch(apiGet(rivalsReq)).value).ms('competitors')) (id: r.i('id')!, host: r.s('host') ?? '')]..sort((a, b) => a.host.compareTo(b.host));
    if (_rival != null && rivals.isNotEmpty && !rivals.any((r) => r.id == _rival)) {
      _rival = null; // not one of this site's competitors
    }
    if (_rival != null) _rivalHost = rivals.where((r) => r.id == _rival).firstOrNull?.host ?? _rivalHost;
    final st = _states.putIfAbsent(_key(siteId), _MapState.new);
    if (_pendingView != null) {
      st.view = _pendingView!;
      _pendingView = null;
    }
    final req = Req('site-map', {..._who(siteId), 'view': st.view});
    final folders = ref.watch(apiGet(Req('site-map', {..._who(siteId), 'view': 'folders'}))).value;
    _ensureReading(siteId);

    return RefreshIndicator(
      onRefresh: () => reload(ref, req),
      child: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          _whoRow(context, host, rivals),
          if (folders != null) _kpis(context, asMap(folders)),
          Loaded(req, data: (raw) => _mapBody(context, siteId, st, asMap(raw))),
        ],
      ),
    );
  }

  // ---- whose site -----------------------------------------------------------------------------------------------------
  Widget _whoRow(BuildContext context, String host, List<({int id, String host})> rivals) {
    final c = C.of(context);
    Widget chip({required bool on, required bool you, required Widget child, required VoidCallback onTap, required String semantic}) => Semantics(
      container: true,
      button: true,
      selected: on,
      label: semantic,
      excludeSemantics: true,
      child: Material(
        color: on ? (you ? c.bluePale : c.themPale) : c.card,
        shape: StadiumBorder(
          side: BorderSide(color: on ? (you ? c.blue : c.them) : c.line, width: on ? 1.5 : 1),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 12), child: child),
        ),
      ),
    );
    final mine = _rival == null;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Row(
        children: [
          chip(
            on: mine,
            you: true,
            semantic: labelled(tr('You'), host),
            onTap: () => setState(() {
              _rival = null;
              _resetReading();
            }),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Who(tr('You'), you: true),
                const SizedBox(width: 8),
                DomainLogo(host, them: false, size: 18),
                const SizedBox(width: 6),
                Text(
                  host,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.text),
                ),
              ],
            ),
          ),
          if (rivals.isNotEmpty) ...[
            const SizedBox(width: 8),
            chip(
              on: !mine,
              you: false,
              semantic: !mine ? '${tr('Them')}: $_rivalHost' : trf(rivals.length == 1 ? '{n} competitor' : '{n} competitors', {'n': rivals.length}),
              onTap: () async {
                final pick = await pickOne<int>(
                  context,
                  title: tr('Competitors'),
                  current: _rival,
                  options: [for (final r in rivals) (r.id, r.host)],
                  leading: (id) => DomainLogo(rivals.firstWhere((r) => r.id == id).host, size: 20),
                );
                if (pick != null) {
                  setState(() {
                    _rival = pick;
                    _rivalHost = rivals.firstWhere((r) => r.id == pick).host;
                    _resetReading();
                  });
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Who(tr(mine ? 'Competitors' : 'Them')),
                  const SizedBox(width: 8),
                  if (!mine) ...[DomainLogo(_rivalHost ?? '', size: 18), const SizedBox(width: 6)],
                  Text(
                    mine ? trf(rivals.length == 1 ? '{n} competitor' : '{n} competitors', {'n': Fmt.n(rivals.length)}) : _rivalHost ?? '',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: !mine ? c.text : c.text2),
                  ),
                  const SizedBox(width: 4),
                  Icon(LucideIcons.chevronDown, size: 16, color: c.muted),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---- number cards (ocean siteMap) -----------------------------------------------------------------------------------
  Widget _kpis(BuildContext context, Map<String, dynamic> d) {
    final c = C.of(context);
    final boxes = d.ms('boxes');
    if (boxes.isEmpty) return const SizedBox.shrink();
    final kids = boxes.where((b) => b['parent'] == 0 && b['kind'] != 'page').toList();
    final loose = boxes.where((b) => b['parent'] == 0 && b['kind'] == 'page').length;
    final list = [
      for (final b in kids) (b['kind'] == 'group' ? tr('Pages with no folder') : b.s('label') ?? '', b.n('pages') ?? 0),
      if (loose > 0) (tr('Pages with no folder'), loose),
    ].where((x) => x.$2 > 0).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    // The map's top box (the home page) is one of the Pages counted: its own row, so the rows add up to Pages (8, not 7).
    final rest = (d.n('pages') ?? 0) - list.fold<num>(0, (s, x) => s + x.$2);
    if (rest > 0) list.add((tr(rest == 1 && boxes.any((b) => b['kind'] == 'home') ? 'Home page' : 'Other pages'), rest));
    final total = list.fold<num>(0, (s, x) => s + x.$2);
    final notes = boxes.fold<num>(0, (s, b) => s + (b.n('notes') ?? 0));
    final read = d.m('links');
    final palette = [c.blue, c.sky, c.soft, c.them, c.prev];
    final shown = list.length > 4 ? [...list.take(4), (tr('Other'), list.skip(4).fold<num>(0, (s, x) => s + x.$2))] : list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KpiGrid([
          Kpi(label: tr('Pages'), value: Fmt.n(d.n('pages')), sub: Text(_foldersWord(kids.where((b) => b['kind'] == 'folder').length))),
          Kpi(
            label: tr('Links read'),
            value: '${Fmt.n(read.n('read') ?? 0)} / ${Fmt.n(read.n('of') ?? 0)}',
            sub: Text(tr((read.n('read') ?? 0) >= (read.n('of') ?? 0) ? 'Every page read' : 'The rest fill in as the reader passes')),
          ),
          Kpi(label: tr('Comments'), value: notes > 0 ? Fmt.n(notes) : '—', sub: Text(tr('on pages and folders'))),
        ]),
        if (total > 0)
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SubHead(compact: true, tr('Where the pages sit'), padding: const EdgeInsets.fromLTRB(0, 10, 0, 8)),
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          for (var i = 0; i < shown.length; i++)
                            Expanded(
                              flex: (shown[i].$2 * 1000 / total).round().clamp(1, 1000000),
                              child: Container(color: palette[i % palette.length]),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < shown.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: palette[i % palette.length], borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(shown[i].$1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                        ),
                        Text(Fmt.n(shown[i].$2), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        SizedBox(
                          width: 44,
                          child: Text(
                            Fmt.pct(shown[i].$2 / total * 100),
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ---- reading again --------------------------------------------------------------------------------------------------
  String? _readingFor;
  void _resetReading() {
    _watch?.cancel();
    _watch = null;
    _reading = null;
    _readingFor = null;
  }

  void _ensureReading(int siteId) {
    final key = _key(siteId);
    if (_readingFor == key) return;
    _readingFor = key;
    _reading = null;
    final who = _who(siteId);
    Api.instance
        .get('site-map/reading', query: who)
        .then((r) {
          if (!mounted || _readingFor != key) return;
          setState(() => _reading = asMap(r));
          if (_reading!.y('busy')) _follow(siteId, key);
        })
        .catchError((_) {
          if (mounted) setState(() => _reading = {'busy': false});
        });
  }

  void _follow(int siteId, String key) {
    _watch?.cancel();
    final wasBusy = _reading?.y('busy') ?? false;
    _watch = poll('site-map/reading', query: _who(siteId), done: (r) => r['busy'] != true).listen((now) {
      if (!mounted || _readingFor != key) return;
      setState(() => _reading = now);
      if (wasBusy && now['busy'] != true) {
        for (final v in _views) {
          ref.invalidate(apiGet(Req('site-map', {..._who(siteId), 'view': v.$1})));
        }
        toast(context, now['status'] == 'ok' || now['status'] == 'done' ? tr('Read again: the map is up to date.') : (now.s('message') ?? tr('The reading stopped.')));
      }
    }, onError: (_) {});
  }

  Future<void> _readAgain(int siteId) async {
    if (_reading?.y('busy') == true) return;
    final key = _key(siteId);
    setState(() => _reading = {...?_reading, 'busy': true});
    try {
      final r = await Api.instance.send('POST', 'site-map/read', query: _who(siteId), body: const <String, Object?>{});
      if (!mounted) return;
      setState(() => _reading = asMap(r));
      toast(context, tr("Reading the website again. The map updates when it's done."));
      if (_reading!.y('busy')) _follow(siteId, key);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _reading = {'busy': false});
      toast(context, e.message.isEmpty ? tr("That didn't start") : e.message);
    }
  }

  // ---- the map --------------------------------------------------------------------------------------------------------
  Widget _mapBody(BuildContext context, int siteId, _MapState st, Map<String, dynamic> d) {
    final c = C.of(context);
    final view = st.view;
    final boxes = d.ms('boxes');
    final tree = SmTree.of(boxes);
    final open = st.open.putIfAbsent(view, tree.firstOpen);
    final more = st.more.putIfAbsent(view, () => {});
    final own = d.m('site').s('kind') == 'own';
    final busy = _reading?.y('busy') ?? false;

    Widget? standIn;
    if (boxes.isEmpty) {
      standIn = Empty(
        tr('No pages read yet'),
        detail: tr(
          own
              ? 'The page reader reads your site every day, and with Refresh data. The map draws itself from what it finds.'
              : "The map draws itself once the page reader has read this competitor's pages.",
        ),
        icon: LucideIcons.network,
      );
    } else if (view == 'category' && (d.m('places').n('read') ?? 0) == 0 && (d.m('links').n('read') ?? 0) == 0) {
      standIn = Empty(
        tr('Categories not read yet'),
        detail: tr('The page reader saves where each page says it belongs (its breadcrumb and category) the next time it reads the site. This view fills in by itself.'),
        action: tr('See it by folders'),
        onAction: () => setState(() => st.view = 'folders'),
        icon: LucideIcons.folderTree,
      );
    } else if (view != 'folders' && view != 'category' && (d.m('links').n('read') ?? 0) == 0) {
      standIn = Empty(
        tr('Links not read yet'),
        detail: tr("The page reader saves each page's links the next time it reads the site. This view fills in by itself."),
        action: tr('See it by folders'),
        onAction: () => setState(() => st.view = 'folders'),
        icon: LucideIcons.link2,
      );
    }

    String? progress;
    double share = 0;
    final places = d.m('places'), links = d.m('links');
    if (view == 'category' && (places.n('read') ?? 0) < (places.n('of') ?? 0)) {
      progress = trf('Categories read on {a} of {b} pages. The rest fill in as the reader passes.', {'a': Fmt.n(places.n('read')), 'b': Fmt.n(places.n('of'))});
      share = (places.n('read') ?? 0) / math.max(1, places.n('of') ?? 1);
    } else if ((view == 'links' || view == 'inlinks') && (links.n('read') ?? 0) > 0 && (links.n('read') ?? 0) < (links.n('of') ?? 0)) {
      progress = trf('Links read on {a} of {b} pages. The rest fill in as the reader passes.', {'a': Fmt.n(links.n('read')), 'b': Fmt.n(links.n('of'))});
      share = (links.n('read') ?? 0) / math.max(1, links.n('of') ?? 1);
    }

    // What shows: with a search, the matches and the ways to them; else the open branches.
    final q = _q.trim().toLowerCase();
    final hits = q.isEmpty ? <SmNode>[] : tree.nodes.where((n) => n.kind != 'group' && n.fold.contains(q)).toList();
    final must = <int>{};
    for (final h in hits) {
      for (var u = h.up; u != null; u = u.up) {
        must.add(u.id);
      }
    }
    final rows = <SmNode>[];
    final moreRows = <SmNode, int>{}; // a node → how many of its pages are still hidden
    void walk(SmNode n) {
      rows.add(n);
      final isOpen = q.isEmpty ? open.contains(n.id) : must.contains(n.id);
      if (!isOpen) return;
      final kids = q.isEmpty ? n.kids : n.kids.where((k) => must.contains(k.id) || hits.contains(k)).toList();
      final limit = q.isEmpty ? (_first + (more[n.id] ?? 0)) : kids.length;
      for (final k in kids.take(limit)) {
        walk(k);
      }
      if (kids.length > limit) moreRows[n] = kids.length - limit;
    }

    if (tree.root != null) walk(tree.root!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChipRow(items: [for (final v in _views) ChipItem(v.$1, tr(v.$2))], selected: view, onSelect: (v) => setState(() => st.view = v)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(tr(_viewTips[view]!), style: TextStyle(fontSize: 12.5, color: c.muted)),
        ),
        if (standIn != null)
          standIn
        else ...[
          if (progress != null)
            Panel(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(progress, style: TextStyle(fontSize: 13, color: c.text2)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: share.toDouble(), minHeight: 6, backgroundColor: c.track, color: c.blue),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SearchField(controller: _search, hint: tr('Search the map'), onChanged: (v) => setState(() => _q = v)),
          ),
          if (q.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(hits.isEmpty ? tr('No page matches.') : trf(hits.length == 1 ? '{n} match' : '{n} matches', {'n': Fmt.n(hits.length)}), style: TextStyle(fontSize: 12.5, color: c.text2)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, icon: const Icon(LucideIcons.listTree, size: 16), label: Text(tr('Outline'))),
                    ButtonSegment(value: true, icon: const Icon(LucideIcons.network, size: 16), label: Text(tr('Map'))),
                  ],
                  selected: {_mapMode},
                  onSelectionChanged: (s) => setState(() => _mapMode = s.first),
                ),
                OutlinedButton(
                  onPressed: () => setState(() {
                    open
                      ..clear()
                      ..addAll(tree.nodes.where((n) => n.hasKids).map((n) => n.id));
                  }),
                  child: Text(tr('Open all')),
                ),
                OutlinedButton(
                  onPressed: () => setState(() {
                    open
                      ..clear()
                      ..addAll([if (tree.root != null) tree.root!.id]);
                    more.clear();
                  }),
                  child: Text(tr('Close all')),
                ),
                Tooltip(
                  message: busy
                      ? tr('The page reader is on it.')
                      : (_reading?.s('finished_at') != null ? trf('Last read {when}', {'when': Fmt.ago(_reading!.s('finished_at'))}) : tr("Read this website's pages again now")),
                  child: OutlinedButton.icon(
                    onPressed: busy || _reading == null ? null : () => _readAgain(siteId),
                    icon: busy ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.muted)) : const Icon(LucideIcons.refreshCw, size: 16),
                    label: Text(tr(busy ? 'Reading…' : 'Read again')),
                  ),
                ),
              ],
            ),
          ),
          if (_reading?.s('finished_at') != null && !busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(trf('Last read {when}', {'when': Fmt.ago(_reading!.s('finished_at'))}), style: TextStyle(fontSize: 12, color: c.muted)),
            ),
          if (_mapMode)
            _MindMap(rows: rows, open: q.isEmpty ? open : must, hits: hits.map((h) => h.id).toSet(), onTap: (n) => _tap(context, siteId, st, n, own), onToggle: (n) => setState(() => _toggle(open, n)))
          else
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: c.line),
                    _OutlineRow(
                      node: rows[i],
                      open: q.isEmpty ? open.contains(rows[i].id) : must.contains(rows[i].id),
                      hit: q.isNotEmpty && hits.contains(rows[i]),
                      view: view,
                      onTap: () => _tap(context, siteId, st, rows[i], own),
                      onToggle: q.isEmpty ? () => setState(() => _toggle(open, rows[i])) : null,
                    ),
                  ],
                  for (final e in moreRows.entries)
                    ListTile(
                      minTileHeight: 46,
                      leading: Icon(LucideIcons.chevronsDown, size: 18, color: c.blue),
                      title: Text(
                        trf('{n} more under {name}', {'n': Fmt.n(e.value), 'name': _labelOf(e.key)}),
                        style: TextStyle(fontSize: 13.5, color: c.blueText, fontWeight: FontWeight.w600),
                      ),
                      onTap: () => setState(() => more[e.key.id] = (more[e.key.id] ?? 0) + _step),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }


  void _toggle(Set<int> open, SmNode n) {
    if (!n.hasKids) return;
    if (!open.remove(n.id)) open.add(n.id);
  }

  void _tap(BuildContext context, int siteId, _MapState st, SmNode n, bool own) {
    if (n.kind == 'group') {
      setState(() => _toggle(st.open[st.view]!, n));
      return;
    }
    if (n.kind == 'more') return;
    _openSheet(context, siteId, st, n, own);
  }

  Future<void> _openSheet(BuildContext context, int siteId, _MapState st, SmNode n, bool own) async {
    final goto = await openSheet<String>(
      context,
      title: n.kind == 'group' ? tr(n.label) : n.label,
      tall: true,
      builder: (ctx) => _NodeSheet(node: n, view: st.view, who: _who(siteId), own: own, siteId: siteId),
    );
    if (goto == null || !context.mounted) return;
    // "Links to / Linked from": the page tapped opens its own sheet, its branch opened on the map.
    final req = Req('site-map', {..._who(siteId), 'view': st.view});
    final data = ref.read(apiGet(req)).value;
    final tree = SmTree.of(asMap(data).ms('boxes'));
    final target = tree.nodes.where((x) => x.url == goto).firstOrNull;
    if (target == null) {
      openLink(goto);
      return;
    }
    setState(() {
      for (var u = target.up; u != null; u = u.up) {
        st.open[st.view]!.add(u.id);
      }
    });
    if (context.mounted) _openSheet(context, siteId, st, target, own);
  }
}

String _labelOf(SmNode n) => n.kind == 'group' ? tr(n.label) : (n.show ?? n.label);

IconData? _kindIcon(String kind) => switch (kind) {
  'home' => LucideIcons.house,
  'folder' => LucideIcons.folder,
  'group' => LucideIcons.layers,
  _ => null,
};

String _pagesWord(int n) => trf(n == 1 ? '{n} page' : '{n} pages', {'n': Fmt.n(n)});

class _OutlineRow extends StatelessWidget {
  const _OutlineRow({required this.node, required this.open, required this.hit, required this.view, required this.onTap, this.onToggle});
  final SmNode node;
  final bool open, hit;
  final String view;
  final VoidCallback onTap;
  final VoidCallback? onToggle;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final n = node;
    final col = branchColour(context, n.hue);
    final label = _labelOf(n);
    final said = [
      label,
      if (n.inlinks != null) trf(n.inlinks == 1 ? '{n} page links to it' : '{n} pages link to it', {'n': Fmt.n(n.inlinks)}),
      if (n.kind == 'folder') tr('folder'),
      if (n.hasKids) _pagesWord(n.pages),
      if (n.notes > 0) trf(n.notes == 1 ? '{n} comment' : '{n} comments', {'n': Fmt.n(n.notes)}),
      if (n.box['unlisted'] == true) tr("Its category page doesn't link to it"),
      if (n.box.l('also_in').isNotEmpty) trf('Also in: {names}', {'names': n.box.l('also_in').join(', ')}),
    ].join(', ');
    final indent = math.min(n.depth, 6) * 14.0;
    final ic = _kindIcon(n.kind);
    return Material(
      color: hit ? c.bluePale : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Semantics(
          container: true,
          button: true,
          label: said,
          expanded: n.hasKids ? open : null,
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                SizedBox(width: 6 + indent),
                Container(
                  width: 4,
                  height: 28,
                  decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2)),
                ),
                SizedBox(
                  width: 40,
                  height: 48,
                  child: n.hasKids && onToggle != null
                      ? IconButton(
                          onPressed: onToggle,
                          tooltip: trf(open ? 'Close {name}' : 'Open {name}: {pages}', {'name': label, 'pages': _pagesWord(n.pages)}),
                          icon: Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 18, color: c.text2),
                        )
                      : (n.hasKids ? Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 18, color: c.muted) : null),
                ),
                if (ic != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(ic, size: 16, color: n.hub ? col : c.text2),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: n.hub || n.depth == 0 ? FontWeight.w700 : FontWeight.w500,
                            color: n.unread ? c.muted : c.text,
                            fontStyle: n.unread ? FontStyle.italic : null,
                          ),
                        ),
                        if (n.kind == 'page' && n.path.isNotEmpty && n.show == null)
                          Text(
                            n.path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                      ],
                    ),
                  ),
                ),
                if (n.box['unlisted'] == true)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(LucideIcons.link2Off, size: 14, color: c.warn),
                  ),
                if (n.inlinks != null) _count(context, LucideIcons.link2, n.inlinks!),
                if (n.notes > 0) _count(context, LucideIcons.stickyNote, n.notes),
                if (n.hasKids) _count(context, LucideIcons.fileText, n.pages > 0 ? n.pages : n.kids.length),
                const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _count(BuildContext context, IconData ic, int n) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ic, size: 13, color: c.muted),
          const SizedBox(width: 3),
          Text(
            Fmt.n(n),
            style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

/// The Map mode: the open tree drawn left to right, pinch to zoom, drag to move. A box opens its sheet; the round
/// button at its edge opens and closes its branch.
class _MindMap extends StatefulWidget {
  const _MindMap({required this.rows, required this.open, required this.hits, required this.onTap, required this.onToggle});
  final List<SmNode> rows;
  final Set<int> open, hits;
  final ValueChanged<SmNode> onTap, onToggle;
  @override
  State<_MindMap> createState() => _MindMapState();
}

class _MindMapState extends State<_MindMap> {
  final _ctl = TransformationController();
  static const boxW = 176.0, boxH = 34.0, row = 44.0, gap = 44.0, pad = 20.0, tog = 26.0;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  static const _viewH = 520.0;
  double _viewW = 360;
  bool _fitted = false;

  /// The whole open tree in view (never bigger than its real size).
  void _fit(double width, double height) {
    final s = math.min(1.0, math.min(_viewW / width, _viewH / height)).clamp(.55, 1.0);
    _ctl.value = Matrix4.identity()..scaleByDouble(s, s, 1, 1);
  }

  void _zoom(double f) {
    final m = _ctl.value.clone();
    final s = m.getMaxScaleOnAxis();
    final next = (s * f).clamp(.3, 1.6);
    _ctl.value = m..scaleByDouble(next / s, next / s, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final rows = widget.rows;
    // Leaves take one row each; a parent sits in the middle of its children (a tidy tree).
    final pos = <int, Offset>{};
    var next = 0.0;
    double place(SmNode n) {
      final kids = rows.where((r) => r.up == n).toList();
      double y;
      if (kids.isEmpty) {
        y = next;
        next += row;
      } else {
        final ys = [for (final k in kids) place(k)];
        y = (ys.first + ys.last) / 2;
      }
      pos[n.id] = Offset(pad + n.depth * (boxW + gap + tog), pad + y);
      return y;
    }

    if (rows.isNotEmpty) place(rows.first);
    final maxDepth = rows.fold<int>(0, (m, n) => math.max(m, n.depth));
    final width = pad * 2 + (maxDepth + 1) * (boxW + gap + tog);
    final height = pad * 2 + math.max(next, row);
    final edges = <(Offset, Offset, Color)>[
      for (final n in rows)
        if (n.up != null && pos[n.up!.id] != null && pos[n.id] != null) (pos[n.up!.id]! + const Offset(boxW + tog, boxH / 2), pos[n.id]! + const Offset(0, boxH / 2), branchColour(context, n.hue)),
    ];
    if (!_fitted) {
      _fitted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fit(width, height);
      });
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      height: _viewH,
      decoration: BoxDecoration(
        color: c.sunk,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, box) {
          _viewW = box.maxWidth;
          return Stack(
            children: [
              InteractiveViewer(
                transformationController: _ctl,
                constrained: false,
                minScale: .3,
                maxScale: 1.6,
                boundaryMargin: const EdgeInsets.all(240),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: Stack(
                    children: [
                      Positioned.fill(child: CustomPaint(painter: _Edges(edges))),
                      for (final n in rows)
                        if (pos[n.id] != null) ...[
                          Positioned(left: pos[n.id]!.dx, top: pos[n.id]!.dy, width: boxW, height: boxH, child: _box(context, n)),
                          if (n.hasKids) Positioned(left: pos[n.id]!.dx + boxW + 2, top: pos[n.id]!.dy + (boxH - 24) / 2, width: 24, height: 24, child: _toggle(context, n)),
                        ],
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 8,
                child: Row(
                  children: [
                    IconButton.outlined(
                      style: IconButton.styleFrom(backgroundColor: c.card),
                      tooltip: tr('Zoom out'),
                      onPressed: () => _zoom(.8),
                      icon: const Icon(LucideIcons.minus, size: 18),
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      style: IconButton.styleFrom(backgroundColor: c.card),
                      tooltip: tr('Zoom in'),
                      onPressed: () => _zoom(1.25),
                      icon: const Icon(LucideIcons.plus, size: 18),
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      style: IconButton.styleFrom(backgroundColor: c.card),
                      tooltip: tr('Fit the map'),
                      onPressed: () => _fit(width, height),
                      icon: const Icon(LucideIcons.maximize, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _box(BuildContext context, SmNode n) {
    final c = C.of(context);
    final col = branchColour(context, n.hue);
    final solid = n.hub && (n.hue ?? _hues) < _hues && !n.unread;
    final hit = widget.hits.contains(n.id);
    final label = _labelOf(n);
    final ic = _kindIcon(n.kind);
    return Semantics(
      container: true,
      button: true,
      label: label,
      child: Material(
        color: solid ? col : (hit ? c.bluePale : c.card),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: hit ? c.blue : (solid ? col : col.withValues(alpha: .55)), width: hit ? 2 : 1.2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => widget.onTap(n),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                if (ic != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: Icon(ic, size: 14, color: solid ? Colors.white : col),
                  ),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: n.hub ? FontWeight.w700 : FontWeight.w500, color: solid ? Colors.white : (n.unread ? c.muted : c.text)),
                  ),
                ),
                if (n.inlinks != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      Fmt.n(n.inlinks),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: solid ? Colors.white : c.text2),
                    ),
                  ),
                if (n.notes > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(LucideIcons.stickyNote, size: 12, color: solid ? Colors.white : c.muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _toggle(BuildContext context, SmNode n) {
    final c = C.of(context);
    final col = branchColour(context, n.hue);
    final open = widget.open.contains(n.id);
    return Semantics(
      container: true,
      button: true,
      label: trf(open ? 'Close {name}' : 'Open {name}: {pages}', {'name': _labelOf(n), 'pages': _pagesWord(n.pages)}),
      excludeSemantics: true,
      child: Material(
        color: c.card,
        shape: CircleBorder(side: BorderSide(color: col, width: 1.2)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => widget.onToggle(n),
          child: Center(
            child: open
                ? Icon(LucideIcons.minus, size: 12, color: col)
                : Text(
                    Fmt.compact(n.pages > 0 ? n.pages : n.kids.length),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: col),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Edges extends CustomPainter {
  _Edges(this.edges);
  final List<(Offset, Offset, Color)> edges;
  @override
  void paint(Canvas canvas, Size size) {
    for (final (a, b, col) in edges) {
      final mx = (a.dx + b.dx) / 2;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
      canvas.drawPath(
        path,
        Paint()
          ..color = col.withValues(alpha: .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  @override
  bool shouldRepaint(_Edges old) => old.edges != edges;
}

/// A node's sheet (site-map.js panelBody): what the reader saw, links to and from, 28-day clicks, comments, Open in Pages.
class _NodeSheet extends ConsumerWidget {
  const _NodeSheet({required this.node, required this.view, required this.who, required this.own, required this.siteId});
  final SmNode node;
  final String view;
  final Map<String, Object?> who;
  final bool own;
  final int siteId;

  static String folderOf(String url) {
    final base = url.split('?').first;
    return base.endsWith('/') ? base : '$base/';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final n = node;
    final access = ref.watch(accessProvider);
    final canNote = access.canEdit('notes');
    final noteSite = own ? siteId : ref.watch(siteProvider);
    final kidsLine = n.hasKids
        ? Quiet(trf(view == 'links' ? '{pages} reached through it on this map.' : '{pages} under it.', {'pages': _pagesWord(n.pages)}), padding: const EdgeInsets.only(bottom: 8))
        : null;
    final head = <Widget>[if (n.url != null) LinkText(n.url!, text: '${bareUrl(n.url!)} ↗')];
    if (n.kind == 'folder') {
      final whole = n.depth == 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...head,
          Quiet(tr('A folder of the address, not a page itself.'), padding: const EdgeInsets.symmetric(vertical: 8)),
          ?kidsLine,
          if (!whole && n.url != null) ...[
            NotesList(
              about: NoteAbout('section', label: n.label, siteId: noteSite, pageUrl: folderOf(n.url!)),
              title: tr('Comments on this folder'),
              canEdit: canNote,
            ),
            Quiet(tr('A comment here applies to every page under this folder.')),
          ],
        ],
      );
    }
    final url = n.url ?? '';
    final cardReq = Req('site-map/page', {...who, 'url': url});
    final profileReq = own ? Req('site-pages/profile', {'site_id': siteId, 'url': url}) : null;
    final profile = profileReq == null ? null : ref.watch(apiGet(profileReq)).value;
    final extra = profile == null ? null : asMap(profile);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...head,
        ?kidsLine,
        Loaded(
          cardReq,
          blocks: 2,
          data: (raw) {
            final card = asMap(raw);
            Widget dash = Text('—', style: TextStyle(color: c.muted));
            final out = card['links_out'] == null ? null : card.ms('links_out');
            final into = card.ms('links_in');
            final outline = headingOutline(card, skipH1InHeadings: false);
            Widget linkList(List<Map<String, dynamic>> list) => Column(
              children: [
                for (final l in list.take(200))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    minTileHeight: 44,
                    title: Text(
                      l.s('label')?.isNotEmpty == true ? l.s('label')! : l.s('path') ?? '',
                      style: TextStyle(fontSize: 13.5, color: c.blueText, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(l.s('path') ?? '', style: TextStyle(fontSize: 12, color: c.muted)),
                    onTap: () => Navigator.pop(context, l.s('url')),
                  ),
              ],
            );
            Widget fold(String title, String count, Widget body) => Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Row(
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    const SizedBox(width: 6),
                    Text(
                      count,
                      style: TextStyle(color: c.muted, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                children: [body],
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FactRow(tr('Title'), card.s('title') != null ? Text(card.s('title')!) : dash),
                FactRow(tr('Words'), card['read'] == true ? Text(Fmt.n(card.n('word_count') ?? 0)) : Text(tr('Not read yet'), style: TextStyle(color: c.muted))),
                if (extra != null) ...[
                  FactRow(tr('Google clicks, 28 days'), extra.m('google_28d').n('clicks') == null ? dash : Text(Fmt.n(extra.m('google_28d').n('clicks')))),
                  FactRow(tr('Position'), extra.m('google_28d').n('position') == null ? dash : Text(Fmt.n(extra.m('google_28d').n('position'), decimals: 1))),
                  FactRow(tr('Backlinks'), Text(Fmt.n(extra.l('backlinks').length))),
                ],
                FactRow(tr('Last change seen'), card.s('last_changed_at') != null ? Text(dayWord(card.s('last_changed_at'))) : dash),
                FactRow(tr('Read on'), card.s('last_checked_at') != null ? Text(dayWord(card.s('last_checked_at'))) : dash),
                fold(
                  tr('Links to'),
                  out == null ? '—' : Fmt.n(out.length),
                  out == null
                      ? Quiet(tr("This page's links haven't been read yet."), padding: EdgeInsets.zero)
                      : out.isEmpty
                      ? Quiet(tr('It links to no other page of the site.'), padding: EdgeInsets.zero)
                      : linkList(out),
                ),
                fold(
                  tr('Linked from'),
                  card['links_known'] == true ? Fmt.n(into.length) : '—',
                  card['links_known'] != true
                      ? Quiet(tr("Links aren't read yet for this site."), padding: EdgeInsets.zero)
                      : into.isEmpty
                      ? Quiet(tr('No page read so far links to it.'), padding: EdgeInsets.zero)
                      : linkList(into),
                ),
                fold(tr('Outline'), Fmt.n(outline.length), OutlineList(outline)),
              ],
            );
          },
        ),
        if (url.isNotEmpty)
          NotesList(
            about: NoteAbout('page', label: n.label, siteId: noteSite, pageUrl: url),
            title: tr('Comments on this page'),
            canEdit: canNote,
          ),
        if (n.kind == 'page' && n.hasKids && view == 'folders' && url.split('?').first.endsWith('/'))
          NotesList(
            about: NoteAbout('section', label: n.label, siteId: noteSite, pageUrl: folderOf(url)),
            title: tr('Comments on everything under it'),
            canEdit: canNote,
          ),
        if (own && url.isNotEmpty && access.can('pages'))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.icon(
              icon: const Icon(LucideIcons.layers, size: 16),
              label: Text(tr('Open in Pages')),
              onPressed: () {
                Navigator.pop(context);
                openPageView(context, url);
              },
            ),
          ),
      ],
    );
  }
}

String _foldersWord(int n) => '${Fmt.n(n)} ${tr(n == 1 ? 'folder' : 'folders')}';
