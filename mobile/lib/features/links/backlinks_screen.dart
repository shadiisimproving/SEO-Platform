import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'bought_screen.dart';
import 'consideration_section.dart';
import 'done_section.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';
import 'todo_section.dart';

/// Links → Backlinks: the web's backlinksPage() (design/mockups/mockup.js) on a phone. Six number cards, then the
/// sections as chips (In consideration · To do · Done · Bought links · Boost URL), each a list of rows; long-press ticks rows.
class BacklinksScreen extends ConsumerStatefulWidget {
  const BacklinksScreen({super.key});
  @override
  ConsumerState<BacklinksScreen> createState() => _BacklinksScreenState();
}

class _BacklinksScreenState extends ConsumerState<BacklinksScreen> {
  String _section = 'done';
  final _done = DoneState();
  final _cons = ConsiderationState();
  final _todo = TodoState();
  int? _siteSeen;

  void _setSection(String s) => setState(() {
        _section = s;
        _done.picked.clear();
        _cons.picked.clear();
        _todo.picked.clear();
      });

  @override
  Widget build(BuildContext context) {
    final sites = linkSites(ref);
    final site = ref.watch(siteProvider);
    if (_siteSeen != site) {
      // Another site picked: every list starts again on its first rows, unsorted, with no search (resetBacklinkPages).
      _siteSeen = site;
      _done.reset();
      _cons.reset();
      _todo.reset();
    }
    final access = ref.watch(accessProvider);
    final edit = access.canEdit('backlinks');
    if (sites.isEmpty) {
      return Empty(tr('No backlinks yet'), detail: tr('Add your own website first'), icon: LucideIcons.link2);
    }
    final async = ref.watch(linksDataProvider(linksKey(sites)));
    Future<void> refresh() => reloadLinks(ref);
    return async.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => ListView(children: const [SizedBox(height: 12), Loading(blocks: 4)]),
      error: (e, _) => ListView(children: [Failed(e, onRetry: refresh)]),
      data: (d) {
        final picked = switch (_section) { 'done' => _done.picked.length, 'consideration' => _cons.picked.length, 'todo' => _todo.picked.length, _ => 0 };
        final list = RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: EdgeInsets.only(top: 12, bottom: picked > 0 ? 96 : 24),
            children: [
              _head(context, d, edit, access.can('competitors')),
              _numbers(context, d),
              ChipRow(
                items: [
                  ChipItem('consideration', tr('In consideration'), count: d.prospects.length),
                  ChipItem('todo', tr('To do'), count: d.planned.length),
                  ChipItem('done', tr('Done'), count: d.done.length),
                  ChipItem('bought', tr('Bought links')),
                  ChipItem('boost', tr('Boost URL')),
                ],
                selected: _section,
                onSelect: _setSection,
              ),
              switch (_section) {
                'consideration' => ConsiderationSection(data: d, s: _cons, edit: edit, onChange: () => setState(() {})),
                'todo' => TodoSection(data: d, s: _todo, edit: edit, onChange: () => setState(() {}), openSection: _setSection),
                'bought' => BoughtSection(data: d, edit: edit),
                'boost' => BoostSection(data: d, edit: edit),
                _ => DoneSection(data: d, s: _done, edit: edit, onChange: () => setState(() {})),
              },
            ],
          ),
        );
        return Stack(children: [
          Positioned.fill(child: list),
          if (picked > 0)
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: switch (_section) {
                'consideration' => considerationBar(context, ref, d, _cons, () => setState(() {}), () => _setSection('todo')),
                'todo' => todoBar(context, ref, d, _todo, () => setState(() {})),
                _ => doneBar(context, ref, d, _done, () => setState(() {})),
              },
            ),
        ]);
      },
    );
  }

  /// Add backlink, the other ways to add, and Find prospects (Link gaps, the sites linking to competitors and not to me).
  Widget _head(BuildContext context, LinksData d, bool edit, bool gaps) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Links built and what they brought'), style: TextStyle(color: c.text2, fontSize: 13)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (edit)
            FilledButton.icon(
              onPressed: () => openBacklinkForm(context, ref, data: d),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: Text(tr('Add backlink')),
            ),
          if (edit)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => _addMenu(context, d),
              icon: const Icon(LucideIcons.listPlus, size: 16),
              label: Text(tr('More ways to add')),
            ),
          if (gaps)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () {
                final tabs = DefaultTabController.maybeOf(context);
                if (tabs != null && tabs.length > 1) {
                  tabs.animateTo(tabs.length - 1);
                } else {
                  context.go('/more/links?tab=gaps');
                }
              },
              icon: const Icon(LucideIcons.link2Off, size: 16),
              label: Text(tr('Find prospects')),
            ),
        ]),
      ]),
    );
  }

  void _addMenu(BuildContext context, LinksData d) {
    openSheet<void>(context, title: tr('More ways to add'), builder: (ctx) => Column(children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.listPlus),
            title: Text(tr('Import a CSV file')),
            onTap: () {
              Navigator.pop(ctx);
              openBulkImport(context, ref, d);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const BrandLogo('search console', size: 20),
            title: Text(tr('Import from Search Console')),
            onTap: () {
              Navigator.pop(ctx);
              openGscImport(context, ref, d);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.download),
            title: Text(tr('Download the CSV template')),
            onTap: () {
              Navigator.pop(ctx);
              shareTemplate();
            },
          ),
        ]));
  }

  /// Total, Live, Lost, New, Visits, Leads: To do never counts (mockup.js backlinksPage tiles).
  Widget _numbers(BuildContext context, LinksData d) {
    final all = d.done;
    final lost = all.where((b) => b.status == 'lost').length;
    final live = all.length - lost;
    final period = ref.watch(periodProvider);
    final w = period.window(ref.watch(lastDayProvider));
    final to = period.preset == 'custom' ? w.to : Day.iso(DateTime.now());
    final fresh = all.where((b) => isNewLink(b, w.from, to)).length;
    final sum = trafficTotals(all);
    final read = all.where((b) => b.status == 'live' && b.verdict != null).toList();
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));
    final lostWeek = all.where((b) {
      final at = DateTime.tryParse(b.check['lost_at'].str ?? '');
      return b.status == 'lost' && at != null && at.isAfter(weekAgo);
    }).length;
    void filter(String f) => setState(() {
          _section = 'done';
          _done
            ..tab = 'all'
            ..filter = f
            ..mediator = ''
            ..domain = '';
        });
    return NumGrid([
      NumCard(label: tr('Total'), value: Fmt.n(all.length), icon: LucideIcons.link2, onTap: () => filter('all')),
      NumCard(
        label: tr('Live'), value: Fmt.n(live), icon: LucideIcons.circleCheck, onTap: () => filter('all'),
        note: read.isEmpty ? null : Text('${Fmt.n(read.where((b) => b.verdict == 'counts').length)} ${tr('useful')}'),
      ),
      NumCard(
        label: tr('Lost'), value: Fmt.n(lost), icon: LucideIcons.link2Off, tone: lost > 0 ? Tone.bad : null, onTap: lost > 0 ? () => filter('lost') : null,
        note: lostWeek > 0 ? Pill(lostWeek == 1 ? tr('1 lost this week') : '${Fmt.n(lostWeek)} ${tr('lost this week')}', tone: Tone.bad) : null,
      ),
      NumCard(label: tr('New'), value: Fmt.n(fresh), icon: LucideIcons.plus, note: Text(period.label)),
      NumCard(label: tr('Visits'), value: sum.known ? Fmt.n(sum.visits) : '—', icon: LucideIcons.eye, note: Text(tr(sum.known ? 'Last 12 months' : 'GA4 not connected'))),
      NumCard(label: tr('Leads'), value: sum.known ? Fmt.n(sum.leads) : '—', icon: LucideIcons.users, note: Text(tr(sum.known ? 'Last 12 months' : 'GA4 not connected'))),
    ]);
  }
}

/// Matches a search box against several fields, the way table-pages.js TP.matches does (every word, any field).
bool matches(String q, Iterable<String?> fields) {
  final words = q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final hay = fields.whereType<String>().join(' ').toLowerCase();
  return words.every(hay.contains);
}

/// Sorts with unknown values last, whichever way (backlinks-seo.js sortRows).
List<T> sortRows<T>(List<T> list, SortState? sort, Map<String, Comparable? Function(T)> getters) {
  if (sort == null || !getters.containsKey(sort.id)) return list;
  final get = getters[sort.id]!;
  final out = [...list];
  out.sort((a, b) {
    final x = get(a), y = get(b);
    if (x == null) return y == null ? 0 : 1;
    if (y == null) return -1;
    final r = x is String && y is String ? x.toLowerCase().compareTo(y.toLowerCase()) : x.compareTo(y);
    return sort.descending ? -r : r;
  });
  return out;
}

/// The search box and the Sort (& filter) button side by side, as every list on the phone has.
class SearchSort extends StatelessWidget {
  const SearchSort({super.key, required this.hint, required this.q, required this.onSearch, this.sort});
  final String hint, q;
  final ValueChanged<String> onSearch;
  final Widget? sort;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          Expanded(child: _Search(hint: hint, q: q, onSearch: onSearch)),
          if (sort != null) ...[const SizedBox(width: 8), sort!],
        ]),
      );
}

class _Search extends StatefulWidget {
  const _Search({required this.hint, required this.q, required this.onSearch});
  final String hint, q;
  final ValueChanged<String> onSearch;
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  late final _c = TextEditingController(text: widget.q);
  @override
  void didUpdateWidget(covariant _Search old) {
    super.didUpdateWidget(old);
    if (widget.q != _c.text) _c.text = widget.q;
  }

  @override
  Widget build(BuildContext context) => SearchField(hint: widget.hint, controller: _c, onChanged: widget.onSearch);
}

/// Filters in use, as chips with an ×, under the search.
class OnChips extends StatelessWidget {
  const OnChips(this.chips, {super.key});
  final List<(String, VoidCallback)> chips;
  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty) return const SizedBox.shrink();
    final c = C.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Row(children: [
        for (final ch in chips)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Semantics(
              button: true,
              label: '${tr('Remove the filter')}: ${ch.$1}',
              child: Material(
                color: c.bluePale,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: ch.$2,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      ExcludeSemantics(child: Text(ch.$1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.blueText))),
                      const SizedBox(width: 4),
                      Icon(LucideIcons.x, size: 14, color: c.blueText),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A section title line inside a sheet.
class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.of(context).text2, letterSpacing: .2)),
      );
}

/// Choice chips that wrap, inside a sheet.
class SheetChips extends StatelessWidget {
  const SheetChips({super.key, required this.items, required this.selected, required this.onSelect});
  final List<ChipItem> items;
  final String selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final it in items)
          ChoiceChip(
            showCheckmark: false,
            selected: it.id == selected,
            selectedColor: c.ink,
            backgroundColor: c.card,
            side: BorderSide(color: it.id == selected ? c.ink : c.line),
            labelStyle: TextStyle(color: it.id == selected ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 13),
            label: Text(it.count == null ? it.label : '${it.label}  ${Fmt.n(it.count)}'),
            onSelected: (_) => onSelect(it.id),
          ),
      ]),
    );
  }
}

/// Space at the bottom of a list so its last row isn't hidden under the selection bar.
Widget listEnd(String words) => Builder(builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Text(words, style: TextStyle(fontSize: 12.5, color: C.of(context).muted)),
    ));

extension LinksReq on WidgetRef {
  /// Reads a cached GET (for the small lists inside sections: reclaim, bought, boosts, budget).
  AsyncValue<Object?> getReq(Req r) => watch(apiGet(r));
}
