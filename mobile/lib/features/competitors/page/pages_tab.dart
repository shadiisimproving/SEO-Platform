import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../../../widgets/sheets.dart';
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import 'c_shared.dart';
import 'compare.dart';

/// Pages: their strongest pages (by my keywords they rank for) and where their pages are, by first folder
/// (comp-profile-tabs.js pagesTab, bestPages, sectionsBody). Tap a page for its facts, Compare and Task.
class PagesTab extends ConsumerStatefulWidget {
  const PagesTab(this.comp, {super.key});
  final CompRef comp;
  @override
  ConsumerState<PagesTab> createState() => _PagesTabState();
}

class _PagesTabState extends ConsumerState<PagesTab> {
  String _q = '';
  SortState? _sort;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => reloadCompetitor(ref, widget.comp),
      child: Loaded(insightsReq(widget.comp), data: (raw) {
        final p = asMap(ref.watch(apiGet(profileReq(widget.comp))).value);
        return _body(p, asMap(raw));
      }),
    );
  }

  Widget _body(Map<String, dynamic> p, Map<String, dynamic> ins) {
    final c = C.of(context);
    final best = ins.ms('best_pages');
    final sections = ins.ms('sections');
    final mineRead = (ins.m('facts').i('my_pages') ?? 0) > 0;
    final q = _q.trim().toLowerCase();
    var rows = best.where((b) => q.isEmpty || [b.s('title'), b.s('url'), b.s('my_title'), b.s('my_url')].any((v) => (v ?? '').toLowerCase().contains(q))).toList();
    final sort = _sort;
    if (sort != null) {
      final key = sort.id == 'position' ? 'best_position' : 'keywords';
      rows = [...rows]..sort((a, b) => ((a.n(key) ?? 999) - (b.n(key) ?? 999)).sign.toInt() * (sort.descending ? -1 : 1));
    }
    final children = <Widget>[
      PanelHead(tr('Their strongest pages'), trailing: Padding(padding: const EdgeInsets.only(right: 8), child: Text(tr('By your keywords they rank for'), style: TextStyle(fontSize: 12, color: c.muted)))),
      const SizedBox(height: 6),
    ];
    if (best.isEmpty) {
      children.add(Empty(tr('None yet: they appear after a ranking check.'), icon: LucideIcons.fileText));
    } else {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          if (best.length > 10) ...[Expanded(child: SearchField(hint: tr('Search pages'), onChanged: (v) => setState(() => _q = v))), const SizedBox(width: 8)] else const Spacer(),
          SortButton(
            options: const [SortOption('keywords', 'Keywords'), SortOption('position', 'Best position', descending: false)],
            value: _sort ?? const SortState('', true),
            onChanged: (s) => setState(() => _sort = s),
          ),
        ]),
      ));
      children.add(rows.isEmpty
          ? Empty(tr('No page matches the search.'), icon: LucideIcons.search)
          : GrowingList<Map<String, dynamic>>(items: rows, step: 25, row: (ctx, b, _) => _bestRow(p, ins, b)));
    }
    children.addAll([
      const SizedBox(height: 8),
      PanelHead(tr('Where their pages are'), trailing: Padding(padding: const EdgeInsets.only(right: 8), child: Text(tr('By first folder'), style: TextStyle(fontSize: 12, color: c.muted)))),
      const SizedBox(height: 6),
    ]);
    if (sections.isEmpty) {
      children.add(Empty(tr('Sections appear once their pages are read.'), icon: LucideIcons.folder));
    } else {
      children.add(GrowingList<Map<String, dynamic>>(items: sections, row: (ctx, x, _) => _sectionRow(x, mineRead)));
      if (!mineRead) children.add(QuietNote(_notReadWords(ins)));
    }
    return ListView(padding: const EdgeInsets.only(top: 6, bottom: 24), children: children);
  }

  /// Why "You" is missing: my site is being read for the first time, couldn't be read, or waits for tonight's run.
  String _notReadWords(Map<String, dynamic> ins) {
    final r = ins.m('facts').m('my_reading');
    if (r.isEmpty) return tr('Only their pages: yours are read tonight for the first time.');
    if (['queued', 'running'].contains(r.s('status')) && !r.b('read_once')) return tr('Only their pages: yours are being read for the first time.');
    if (r.s('status') == 'blocked' || r.s('status') == 'failed') return tr("Only their pages: your site couldn't be read. Trying again tonight.");
    return tr('Only their pages: none of yours found to compare.');
  }

  Widget _bestRow(Map<String, dynamic> p, Map<String, dynamic> ins, Map<String, dynamic> b) {
    final c = C.of(context);
    final myUrl = b.s('my_url');
    return RowTile(
      onTap: () => _open(p, b),
      title: Text(readable(b.s('title')).isNotEmpty ? readable(b.s('title')) : shortUrl(b.s('url')), maxLines: 2, overflow: TextOverflow.ellipsis),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(urlPath(b.s('url')), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted)),
        const SizedBox(height: 3),
        Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: c.blue, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Expanded(
            child: Text(myUrl == null ? tr('No page') : (readable(b.s('my_title')).isNotEmpty ? readable(b.s('my_title')) : urlPath(myUrl)),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: myUrl == null ? c.muted : c.blueText, fontWeight: FontWeight.w500)),
          ),
        ]),
      ]),
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        PosText(b.n('best_position'), size: 20),
        const SizedBox(height: 3),
        Text(many(b.i('keywords') ?? 0, '{n} keyword', '{n} keywords'), style: TextStyle(fontSize: 12, color: c.text2)),
      ]),
    );
  }

  Widget _sectionRow(Map<String, dynamic> x, bool mineRead) {
    final c = C.of(context);
    final n90 = x.i('new_90d') ?? 0;
    return RowTile(
      title: Text(x.s('path') ?? '/', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
      sub: Wrap(spacing: 10, children: [
        if (mineRead) Text('${tr('Your pages')}: ${Fmt.n(x.i('my_pages') ?? 0)}', style: TextStyle(color: c.blueText)),
        Text('${tr('New in 90 days')}: ${Fmt.n(n90)}', style: TextStyle(color: n90 > 0 ? c.themText : c.text2, fontWeight: n90 > 0 ? FontWeight.w700 : FontWeight.w400)),
        if (known(x.s('last_change'))) Text('${tr('Last change')}: ${Fmt.ago(x.s('last_change'))}'),
      ]),
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(Fmt.n(x.i('pages')), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.themText, fontFeatures: const [FontFeature.tabularFigures()])),
        Text(tr('Their pages'), style: TextStyle(fontSize: 12, color: c.text2)),
      ]),
    );
  }

  void _open(Map<String, dynamic> p, Map<String, dynamic> b) {
    final comp = widget.comp;
    final access = ref.read(accessProvider);
    final url = b.s('url') ?? '';
    final myUrl = b.s('my_url');
    final pair = b.i('pair_id');
    // The page's own facts, when a change of it carries them.
    final facts = p.ms('timeline').where((e) => e.s('url') == url && e.m('page').isNotEmpty).map((e) => e.m('page')).firstOrNull;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) {
      final c = C.of(ctx);
      return DetailPage(
        title: readable(b.s('title')).isNotEmpty ? readable(b.s('title')) : shortUrl(url),
        sub: LinkText(url),
        bottom: Row(children: [
          if (myUrl != null || pair != null)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => pair != null ? ctx.push('/competitors/${comp.id}/pairs/$pair?site=${comp.siteId}') : compareWithMyPage(ctx, ref, comp, theirUrl: url, myUrl: myUrl),
                icon: const Icon(LucideIcons.columns3, size: 16),
                label: Text(tr('Compare')),
              ),
            )
          else
            Expanded(child: OutlinedButton.icon(onPressed: () => compareWithMyPage(ctx, ref, comp, theirUrl: url), icon: const Icon(LucideIcons.columns3, size: 16), label: Text(tr('Compare with my page')))),
          if (access.canEdit('tasks')) ...[
            const SizedBox(width: 8),
            Expanded(child: FilledButton.icon(onPressed: () => _task(p, b), icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Task')))),
          ],
        ]),
        children: [
          Panel(child: Column(children: [
            FactRow(tr('Keywords'), Text(Fmt.n(b.i('keywords') ?? 0))),
            FactRow(tr('Best position'), Align(alignment: Alignment.centerLeft, child: PosText(b.n('best_position'), size: 15))),
            FactRow(
              tr('Your page'),
              myUrl == null
                  ? Text(tr('No page'), style: TextStyle(color: c.muted))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (readable(b.s('my_title')).isNotEmpty) Text(readable(b.s('my_title'))),
                      LinkText(myUrl, text: urlPath(myUrl)),
                    ]),
            ),
          ])),
          if (facts != null) ...[SubHead(padding: compHeadPad, tr('Details')), Panel(child: Column(children: pageFactRows(ctx, facts)))],
        ],
      );
    }));
  }

  /// With no page of mine against it: "Write a page against {url}"; else a task about their page.
  Future<void> _task(Map<String, dynamic> p, Map<String, dynamic> b) async {
    final comp = widget.comp;
    final url = b.s('url') ?? '';
    final host = p.s('host') ?? '';
    await showNewTask(context, ref,
        title: b.s('my_url') == null ? trf('Write a page against {url}', {'url': shortUrl(url)}) : '$host: ${shortUrl(url)}',
        siteId: comp.siteId,
        about: TaskAbout(main: 'competitor', pages: [?b.s('my_url')], items: [
          {'kind': 'competitor', 'ref': '${comp.id}', 'label': host},
        ], source: {
          'type': 'competitor',
          'label': host,
          'host': p.m('site').s('host'),
          'facts': [url, many(b.i('keywords') ?? 0, '{n} keyword', '{n} keywords')],
          'link': '#competitors/list/${comp.id}',
          'key': 'best|${comp.id}|$url',
        }));
  }
}
