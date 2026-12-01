import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../shell/top_bar.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'today_links.dart';
import 'today_words.dart';

/// The bell's full list (the web's notifications.js): new Google searches, pages Google dropped, sitemap problems,
/// Google updates and the morning's Social drafts, one block per site. Unread rows carry a dot; opening one marks it read.
/// `GET notifications?site_id` · `POST notifications/<id>/read {read}` · `POST notifications/read-all {site_id}`.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

const _queryKinds = ['new_query', 'new_queries', 'new_query_more'];
const _groupShown = 3;

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  /// Read changes made here, shown at once while the server is told.
  final Map<int, bool> _read = {};
  final Set<int> _opened = {};

  Req get _req {
    final site = ref.read(siteProvider);
    return Req('notifications', {'site_id': ?site});
  }

  Future<void> _refresh() async {
    _read.clear();
    ref.invalidate(unreadProvider);
    await reload(ref, _req);
  }

  Future<void> _setRead(Map<String, dynamic> item, bool read) async {
    final id = asInt(item['id'])!;
    if ((_read[id] ?? item['read'] == true) == read) return;
    setState(() => _read[id] = read);
    try {
      await Api.instance.post('notifications/$id/read', {'read': read});
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _read.remove(id));
        toast(context, e.message);
      }
    }
    ref.invalidate(unreadProvider);
  }

  Future<void> _readAll(List<Map<String, dynamic>> items) async {
    final site = ref.read(siteProvider);
    setState(() {
      for (final i in items) {
        _read[asInt(i['id'])!] = true;
      }
    });
    try {
      await Api.instance.post('notifications/read-all', {'site_id': ?site});
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
    ref.invalidate(unreadProvider);
    await reload(ref, _req);
    if (mounted) setState(_read.clear);
  }

  /// Opening a row: the screen the web opens for it, on that row's site.
  void _open(Map<String, dynamic> item, {Map<String, dynamic>? query}) {
    _setRead(item, true);
    final d = asMap(item['detail']);
    final host = asStr(item['host']);
    final siteId = asInt(item['site_id']);
    String? route;
    switch (item['kind']) {
      case 'page_dropped':
        final url = asStr(d['url']);
        route = url == null || url.isEmpty ? '/more/pages?tab=pages' : pageRoute(url);
      case 'sitemap_problem':
        route = '/more/pages?tab=health';
      case 'google_update':
        route = '/more/search?tab=overview';
      case 'social_ready':
        route = '/work?tab=social';
      default:
        final q = asStr((query ?? d)['query']) ?? '';
        route = '/more/search?tab=overview${q.isEmpty ? '' : '&query=${Uri.encodeQueryComponent(q)}'}';
    }
    openFor(context, ref, route, host: host, siteId: siteId);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    ref.watch(langProvider);
    ref.watch(siteProvider);
    final req = _req;
    final v = ref.watch(apiGet(req));
    final data = v.value == null ? null : asMap(v.value);
    final items = data == null ? const <Map<String, dynamic>>[] : asList(data['items']).map(asMap).toList();
    bool isRead(Map<String, dynamic> i) => _read[asInt(i['id'])] ?? i['read'] == true;
    final unread = items.where((i) => !isRead(i)).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Notifications')),
        actions: [
          if (unread > 0) TextButton(onPressed: () => _readAll(items), child: Text(tr('Mark all read'))),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: v.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          loading: () => ListView(children: const [Loading(blocks: 4)]),
          error: (e, _) => ListView(children: [Failed(e, onRetry: () => ref.invalidate(apiGet(req)))]),
          data: (_) {
            if (items.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Empty(
                    tr('No notifications yet'),
                    detail: tr('First-time Google searches for your sites, pages Google drops from its index, and sitemap problems, appear here.'),
                    icon: LucideIcons.bellOff,
                  ),
                ],
              );
            }
            // One block per site, in the order the newest rows come.
            final hosts = <String, List<Map<String, dynamic>>>{};
            for (final i in items) {
              hosts.putIfAbsent('${i['host']}', () => []).add(i);
            }
            final floors = items.where((i) => i['kind'] == 'new_queries').map((i) => asInt(asMap(i['detail'])['min_impressions']) ?? 10).toSet();
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Text(unread > 0 ? trf('Notifications, {n} unread', {'n': Fmt.n(unread)}) : tr('All read'), style: TextStyle(color: c.text2, fontSize: 13)),
                ),
                for (final e in hosts.entries) _siteBlock(context, e.key, e.value, isRead),
                if (floors.length == 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Text(trf('{n}+ impressions only', {'n': Fmt.n(floors.first)}), style: TextStyle(fontSize: 12, color: c.muted)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  int _countOf(Map<String, dynamic> i) {
    if (!_queryKinds.contains(i['kind'])) return 0;
    if (i['kind'] == 'new_query') return 1;
    final d = asMap(i['detail']);
    return asInt(d['count']) ?? asList(d['queries']).length;
  }

  Widget _siteBlock(BuildContext context, String host, List<Map<String, dynamic>> rows, bool Function(Map<String, dynamic>) isRead) {
    final c = C.of(context);
    final n = rows.fold<int>(0, (s, i) => s + _countOf(i));
    final searches = rows.any((i) => _queryKinds.contains(i['kind']));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Row(
              children: [
                DomainLogo(host, size: 18, them: false),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    host,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                if (n > 0) Text(trf('{n} new', {'n': Fmt.n(n)}), style: TextStyle(fontSize: 12.5, color: c.text2)),
              ],
            ),
          ),
          for (final i in rows) ...[Divider(height: 1, color: c.line), if (searches && i == rows.firstWhere((x) => _queryKinds.contains(x['kind']))) _columns(c), _row(context, i, isRead(i))],
        ],
      ),
    );
  }

  Widget _columns(C c) => Padding(
    padding: const EdgeInsets.fromLTRB(30, 8, 4, 0),
    child: ExcludeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Text(tr('New on Google'), style: TextStyle(fontSize: 12, color: c.muted)),
          ),
          SizedBox(
            width: 44,
            child: Text(
              tr('Pos.'),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              tr('Impr.'),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    ),
  );

  String _dayLabel(String? iso) {
    if (iso == null || !Day.valid(iso)) return '';
    final d = Day.parse(iso), now = DateTime.now();
    final back = DateTime(now.year, now.month, now.day).difference(d).inDays;
    if (back == 0) return tr('Today');
    if (back == 1) return tr('Yesterday');
    return DateFormat('EEE d MMM', Words.lang == 'fr' ? 'fr_FR' : 'en_GB').format(d);
  }

  Widget _readButton(Map<String, dynamic> item, bool read) {
    final c = C.of(context);
    final words = tr(read ? 'Mark as unread' : 'Mark as read');
    return IconButton(
      tooltip: words,
      onPressed: () => _setRead(item, !read),
      icon: Icon(read ? LucideIcons.circle : LucideIcons.check, size: 18, color: c.text2),
    );
  }

  Widget _dot(bool read) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: read ? Colors.transparent : C.of(context).blue, shape: BoxShape.circle),
  );

  Widget _row(BuildContext context, Map<String, dynamic> item, bool read) {
    if (_queryKinds.contains(item['kind'])) return _dayRow(context, item, read);
    final c = C.of(context);
    final d = asMap(item['detail']);
    String title;
    final meta = <String>[];
    IconData icon = LucideIcons.triangleAlert;
    Color iconColor = c.warn;
    String? extra;
    switch (item['kind']) {
      case 'google_update':
        final pct = asNum(d['clicks_pct']);
        final pctText = pct == null ? '' : Fmt.pct(pct.abs().round());
        const verdicts = {
          'lost': 'you lost {n} of clicks',
          'gained': 'you gained {n} of clicks',
          'normal': 'within your usual ups and downs',
          'season': 'probably the season',
          'little': 'too few clicks to tell',
        };
        title = d['state'] == 'ended' ? '${d['name']}: ${tr(verdicts[d['verdict']] ?? 'finished').replaceAll('{n}', pctText)}' : tr('Google started the {name}').replaceAll('{name}', '${d['name']}');
        meta.add(
          d['state'] == 'ended' && d['ended'] != null ? tr('Finished {day}').replaceAll('{day}', _dayLabel(asStr(d['ended']))) : tr('Began {day}').replaceAll('{day}', _dayLabel(asStr(d['began']))),
        );
        icon = d['verdict'] == 'lost' ? LucideIcons.arrowDown : LucideIcons.activity;
        iconColor = d['verdict'] == 'lost' ? c.down : c.blueText;
      case 'page_dropped':
        title = tr('Google dropped this page from its index');
        meta.addAll([asStr(d['path']) ?? pathOf(asStr(d['url'])), _dayLabel(asStr(d['day']))]);
        extra = asStr(d['coverage']);
      case 'sitemap_problem':
        final after = asInt(d['after']) ?? 0;
        title = d['state'] == 'unreachable'
            ? tr("The sitemap can't be read any more")
            : tr(after == 1 ? '1 listed page gives an error, up from {b}' : '{n} listed pages give an error, up from {b}')
                  .replaceAll('{n}', Fmt.n(after))
                  .replaceAll('{b}', Fmt.n(asInt(d['before']) ?? 0));
        meta.addAll([tr('Sitemap'), _dayLabel(asStr(d['day']))]);
      case 'social_ready':
        title = tr(asStr(item['title']) ?? 'Drafts ready');
        meta.add(_dayLabel(asStr(d['day'])));
        icon = LucideIcons.messageSquareText;
        iconColor = c.blueText;
      default:
        return const SizedBox.shrink(); // a kind this screen doesn't know yet
    }
    return Semantics(
      container: true,
      button: true,
      label: title,
      onTap: () => _open(item),
      child: InkWell(
        onTap: () => _open(item),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 6), child: _dot(read)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 14, fontWeight: read ? FontWeight.w500 : FontWeight.w700, height: 1.3)),
                    const SizedBox(height: 2),
                    Text(meta.where((m) => m.isNotEmpty).join(' · '), style: TextStyle(fontSize: 12.5, color: c.text2)),
                    if (extra != null && extra.isNotEmpty) Text(extra, style: TextStyle(fontSize: 12.5, color: c.muted)),
                  ],
                ),
              ),
              _readButton(item, read),
            ],
          ),
        ),
      ),
    );
  }

  /// One day's new searches: the day, then one line per search, best position first.
  Widget _dayRow(BuildContext context, Map<String, dynamic> item, bool read) {
    final c = C.of(context);
    final d = asMap(item['detail']);
    final id = asInt(item['id'])!;
    final open = _opened.contains(id);
    List<Map<String, dynamic>> lines;
    var hidden = 0;
    if (item['kind'] == 'new_query') {
      lines = [d];
    } else {
      final all = asList(d['queries']).map(asMap).toList()..sort((a, b) => (asNum(a['position']) ?? 999).compareTo(asNum(b['position']) ?? 999));
      final keep = item['kind'] == 'new_query_more' ? (open ? all.length : 0) : (open ? all.length : _groupShown);
      hidden = item['kind'] == 'new_query_more' ? (asInt(d['count']) ?? all.length) : (all.length - _groupShown).clamp(0, 1 << 30);
      lines = all.take(keep).toList();
    }
    final canTrack = ref.watch(accessProvider).canEdit('keywords');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 0),
          child: Row(
            children: [
              _dot(read),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _dayLabel(asStr(d['day'])),
                  style: TextStyle(fontSize: 13, fontWeight: read ? FontWeight.w500 : FontWeight.w700, color: c.text2),
                ),
              ),
              _readButton(item, read),
            ],
          ),
        ),
        for (final q in lines)
          InkWell(
            onTap: () => _open(item, query: q),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(30, 0, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${q['query'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: c.blueText),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      asNum(q['position']) == null ? '—' : Fmt.n((asNum(q['position'])! * 10).round() / 10, decimals: asNum(q['position'])! == asNum(q['position'])!.roundToDouble() ? 0 : 1),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: (asNum(q['position']) ?? 99) <= 10 ? FontWeight.w700 : FontWeight.w500,
                        color: (asNum(q['position']) ?? 99) <= 10 ? c.up : c.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      asNum(q['impressions']) == null ? '—' : Fmt.n(asNum(q['impressions'])),
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 13.5, color: c.text2, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: canTrack
                        ? IconButton(
                            tooltip: '${tr('Track')}: ${q['query']}',
                            icon: Icon(LucideIcons.plus, size: 18, color: c.blueText),
                            onPressed: () => _track(item, '${q['query']}'),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        if (hidden > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 0, 4),
              child: TextButton(
                onPressed: () {
                  setState(() => open ? _opened.remove(id) : _opened.add(id));
                  _setRead(item, true);
                },
                child: Text(open ? tr('Show less') : trf('{n} more', {'n': Fmt.n(hidden)})),
              ),
            ),
          ),
        const SizedBox(height: 6),
      ],
    );
  }

  /// Track: the search goes into Keywords for that site (POST keywords/upload), as the web's Add keywords panel.
  Future<void> _track(Map<String, dynamic> item, String query) async {
    _setRead(item, true);
    final siteId = asInt(item['site_id']);
    final text = await askText(context, title: tr('Add keywords'), label: trf('Keywords, one per line · {site}', {'site': '${item['host']}'}), initial: query, lines: 3, confirm: 'Add keywords');
    if (text == null || text.trim().isEmpty || !mounted) return;
    try {
      await Api.instance.post('keywords/upload', {'site_id': siteId, 'text': text, 'country': '', 'language': ''});
      if (mounted) toast(context, tr('Keywords added'));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }
}
