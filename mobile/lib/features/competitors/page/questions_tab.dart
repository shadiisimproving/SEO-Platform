import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../../widgets/lists.dart';
import '../../../widgets/sheets.dart';
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import 'compare.dart';
import 'd_common.dart';

/// Questions: the questions their pages answer (headings ending in "?"), one card per page of theirs, my page beside it
/// (design/mockups/comp-profile-tabs.js questionsTab, questionsBody, mySide, noteContext, openMinePick).
/// Long-press (or the tick box) selects pages; the bar at the bottom adds one note per page with both pages' questions.
class QuestionsTab extends ConsumerStatefulWidget {
  const QuestionsTab(this.comp, {super.key});
  final CompRef comp;
  @override
  ConsumerState<QuestionsTab> createState() => _QuestionsTabState();
}

const _perPage = 3; // questions shown per page before "+n more"

String _shortUrl(String url) {
  final u = url.replaceFirst(RegExp(r'^https?://'), '').replaceFirst('www.', '');
  final i = u.indexOf('/');
  final path = i < 0 ? '/' : u.substring(i);
  return path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
}

class _QuestionsTabState extends ConsumerState<QuestionsTab> {
  final Set<String> _picked = {}, _open = {};
  bool _others = false;
  String _q = '';

  CompRef get comp => widget.comp;

  bool _matches(Map<String, dynamic> g) {
    if (_q.isEmpty) return true;
    final q = _q.toLowerCase();
    return [g.o('title').str ?? '', g.o('url').str ?? '', ...g.o('questions').list.map((e) => '$e')].any((s) => s.toLowerCase().contains(q));
  }

  /// What's saved under the note: both pages and all their questions (comp-profile-tabs.js noteContext).
  static String noteContext(Map<String, dynamic> g) {
    List<String> bullets(List<dynamic> l) => [for (final q in l) '- $q'];
    final m = g.o('mine');
    return [
      trf('Their page: {title}', {'title': g.o('title').str?.isNotEmpty == true ? g.o('title').str : _shortUrl(g.o('url').str ?? '')}),
      g.o('url').str ?? '',
      ...bullets(g.o('questions').list),
      '',
      if (m != null) ...[
        trf('Your page: {title}', {'title': m.map.o('title').str?.isNotEmpty == true ? m.map.o('title').str : _shortUrl(m.map.o('url').str ?? '')}),
        m.map.o('url').str ?? '',
        ...bullets(m.map.o('questions').list),
      ] else
        tr('Your page: none yet'),
    ].join('\n');
  }

  Future<void> _pickMine(Map<String, dynamic> g) async {
    final their = g.o('url').str ?? '';
    final url = await pickMyPage(context, siteId: comp.siteId, current: g.o('mine').map.o('url').str, title: tr('Your page to compare'));
    if (url == null || url.trim().isEmpty || !mounted) return;
    try {
      await Api.instance.post('page-pairs/pick', {'site_id': comp.siteId, 'competitor_id': comp.id, 'my_url': url.trim(), 'their_url': their});
      if (mounted) toast(context, tr("Saved. Rankings won't replace it."));
      await reload(ref, insightsReq(comp));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
  }

  Future<void> _task(Map<String, dynamic> g, String theirHost, String myHost) {
    final qs = [for (final q in g.o('questions').list) '$q'];
    final url = g.o('url').str ?? '';
    return showNewTask(
      context,
      ref,
      siteId: comp.siteId,
      title: qs.length == 1
          ? trf('Answer "{q}" on your site', {'q': qs.first})
          : trf('Answer {n} questions from {page} on your site', {'n': Fmt.n(qs.length), 'page': _shortUrl(url)}),
      about: TaskAbout(
        main: 'competitor',
        items: [{'kind': 'competitor', 'ref': '${comp.id}', 'label': theirHost}],
        source: {'type': 'competitor', 'label': theirHost, 'host': myHost, 'facts': [...qs, url], 'link': '#competitors/list/${comp.id}', 'key': 'questions|${comp.id}|$url'},
      ),
    );
  }

  Future<void> _note(List<Map<String, dynamic>> picked) async {
    final saved = await openSheet<int>(context, title: tr('Add a note'), tall: true, builder: (ctx) => _NoteForm(comp: comp, groups: picked));
    if (saved != null && saved > 0 && mounted) {
      setState(() => _picked.clear());
      toast(context, many(saved, 'Note saved on {n} page.', 'Note saved on {n} pages.'));
    }
  }

  void _toggle(String url) => setState(() => _picked.contains(url) ? _picked.remove(url) : _picked.add(url));

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(accessProvider);
    return ProfileAndInsights(comp, builder: (p, ins) {
      final c = C.of(context);
      final theirHost = p.o('host').str ?? '';
      final myHost = myHostOf(p);
      final qs = ins.o('questions').map;
      final groups = qs.o('groups').list.map((g) => g.map).toList();
      final judged = qs.o('judged').yes;
      final related = groups.where((g) => g.o('related').yes).toList();
      final others = groups.where((g) => !g.o('related').yes).toList();
      final otherCount = others.fold<int>(0, (n, g) => n + g.o('questions').list.length);
      final showMine = mineRead(ins);
      final first = judged ? related : groups;
      final hits = first.where(_matches).toList();
      final otherHits = others.where(_matches).toList();
      final pickedGroups = groups.where((g) => _picked.contains(g.o('url').str)).toList();
      final canNote = access.canEdit('notes');
      final canTask = access.canEdit('tasks');
      final canPick = access.canEdit('competitors');

      final lead = !judged
          ? (tr('Grouped by the page that answers them.'), tr('Once Search Console is connected or you add keywords, the ones on your topics come first and the rest are folded away.'))
          : related.isNotEmpty
              ? (many(related.length, '{n} page of theirs', '{n} pages of theirs'), tr('Each row is one page of theirs: answer its questions on your site in one task.'))
              : (tr('None are on your topics.'), null);

      Widget card(Map<String, dynamic> g) => _PageCard(
            g: g,
            theirHost: theirHost,
            myHost: myHost,
            showMine: showMine,
            open: _open.contains(g.o('url').str),
            picked: _picked.contains(g.o('url').str),
            selecting: _picked.isNotEmpty,
            canSelect: canNote,
            onToggleOpen: () => setState(() {
              final u = g.o('url').str ?? '';
              _open.contains(u) ? _open.remove(u) : _open.add(u);
            }),
            onPick: () => _toggle(g.o('url').str ?? ''),
            onPickMine: canPick ? () => _pickMine(g) : null,
            onTask: canTask ? () => _task(g, theirHost, myHost) : null,
          );

      final list = ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DHead(
                tr('Questions they answer'),
                tip: tr('From their headings that end in a question mark. Author, tag, category and home pages are left out: their headings are other posts\' titles.'),
                trailing: judged && (qs.o('related').number ?? 0) > 0
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8, right: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)),
                          child: Text(many(qs.o('related').number!, '{n} on your topics', '{n} on your topics'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.text2)),
                        ),
                      )
                    : null,
              ),
              if (groups.isEmpty)
                DLine(tr('No questions in their headings yet.'))
              else
                DLine('${lead.$1}${showMine ? '' : ' ${tr("Your pages aren't read yet: some may already be answered.")}'}', tip: lead.$2),
            ]),
          ),
          if (groups.length > 10)
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: SearchField(hint: tr('Search pages and questions'), onChanged: (v) => setState(() => _q = v.trim()))),
          if (first.isNotEmpty && hits.isEmpty) Empty(tr('No page matches the search.'), icon: LucideIcons.searchX),
          for (final g in hits) card(g),
          if (judged && others.isNotEmpty) ...[
            if (!_others)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: () => setState(() => _others = true),
                  child: Text(many(otherCount, 'Show {n} question on other topics', 'Show {n} questions on other topics')),
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
                child: Row(children: [
                  Expanded(child: Text(many(otherCount, '{n} question on other topics', '{n} questions on other topics'), style: TextStyle(fontSize: 13, color: c.text2))),
                  TextButton(onPressed: () => setState(() => _others = false), child: Text(tr('Hide'))),
                ]),
              ),
              if (otherHits.isEmpty) Empty(tr('No page matches the search.'), icon: LucideIcons.searchX),
              for (final g in otherHits) card(g),
            ],
          ],
        ],
      );
      return Column(children: [
        Expanded(child: RefreshIndicator(onRefresh: () => reload(ref, insightsReq(comp)), child: list)),
        if (pickedGroups.isNotEmpty)
          SelectionBar(
            count: pickedGroups.length,
            onClear: () => setState(() => _picked.clear()),
            actions: [TextButton.icon(onPressed: () => _note(pickedGroups), icon: Icon(LucideIcons.pencil, size: 16, color: c.sky), label: Text(tr('Add a note')))],
          ),
      ]);
    });
  }
}

/// One page of theirs: its questions, and my page beside it with its own.
class _PageCard extends StatelessWidget {
  const _PageCard({
    required this.g, required this.theirHost, required this.myHost, required this.showMine, required this.open, required this.picked,
    required this.selecting, required this.canSelect, required this.onToggleOpen, required this.onPick, this.onPickMine, this.onTask,
  });
  final Map<String, dynamic> g;
  final String theirHost, myHost;
  final bool showMine, open, picked, selecting, canSelect;
  final VoidCallback onToggleOpen, onPick;
  final VoidCallback? onPickMine, onTask;

  static const _match = {
    'paired': ('Paired', 'You paired these two in Page vs page.'),
    'keyword': ('Same keyword', 'Both pages rank for the same keyword.'),
    'topic': ('Closest topic', 'Best guess: main headings share the most words.'),
  };

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final url = g.o('url').str ?? '';
    final name = (g.o('title').str?.isNotEmpty ?? false) ? g.o('title').str! : _shortUrl(url);
    final qs = [for (final q in g.o('questions').list) '$q'];
    final m = g['mine'] == null ? null : g.o('mine').map;
    final myAll = m == null ? <String>[] : [for (final q in m.o('questions').list) '$q'];
    final list = open ? qs : qs.take(_perPage).toList();
    final myList = open ? myAll : myAll.take(_perPage).toList();
    final hidden = qs.length - list.length + myAll.length - myList.length;
    final folds = qs.length > _perPage || myAll.length > _perPage;
    final how = _match[m?.o('how').str] ?? _match['topic']!;

    Widget qList(List<String> l) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final q in l)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 7, right: 8), child: Container(width: 4, height: 4, decoration: BoxDecoration(color: c.muted, shape: BoxShape.circle))),
                Expanded(child: Text(q, style: const TextStyle(fontSize: 14, height: 1.35))),
              ]),
            ),
        ]);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Material(
        color: picked ? c.bluePale : c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: picked ? c.blue : c.line, width: picked ? 2 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onLongPress: canSelect ? onPick : null,
          onTap: selecting && canSelect ? onPick : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 8, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (canSelect)
                  Checkbox(value: picked, onChanged: (_) => onPick(), semanticLabel: trf('Select {page}', {'page': name}))
                else
                  const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
                      InkWell(
                        onTap: () => openLink(url),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(_shortUrl(url), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.blueText, fontWeight: FontWeight.w500)),
                        ),
                      ),
                    ]),
                  ),
                ),
                if (onTask != null) Padding(padding: const EdgeInsets.only(top: 4), child: RowButton(tr('Task'), icon: LucideIcons.plus, onPressed: onTask)),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 4, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SideMark(you: false, host: theirHost, label: tr('Their questions')),
                  qList(list),
                  const SizedBox(height: 12),
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 2, children: [
                    SideMark(you: true, host: myHost, label: tr('Your page')),
                    if (m != null)
                      TapTip(
                        message: tr(how.$2),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                          decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(6)),
                          child: Text(tr(how.$1), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.text2)),
                        ),
                      ),
                    if (onPickMine != null)
                      Semantics(
                        button: true,
                        label: trf(m != null ? 'Change your page compared with {page}' : 'Pick your page compared with {page}', {'page': name}),
                        excludeSemantics: true,
                        child: TextButton(onPressed: onPickMine, child: Text(tr(m != null ? 'Change page' : 'Pick a page'))),
                      ),
                  ]),
                  if (m == null)
                    Text(tr(showMine ? 'None yet.' : 'Not read yet'), style: TextStyle(fontSize: 13, color: c.text2))
                  else ...[
                    Text((m.o('title').str?.isNotEmpty ?? false) ? m.o('title').str! : _shortUrl(m.o('url').str ?? ''), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    InkWell(
                      onTap: () => openLink(m.o('url').str ?? ''),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(_shortUrl(m.o('url').str ?? ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.blueText, fontWeight: FontWeight.w500)),
                      ),
                    ),
                    if (!m.o('read').yes)
                      Text(tr('Not read yet'), style: TextStyle(fontSize: 13, color: c.text2))
                    else if (myList.isEmpty)
                      Text(tr('No questions.'), style: TextStyle(fontSize: 13, color: c.text2))
                    else
                      qList(myList),
                  ],
                  if (hidden > 0 || (open && folds))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: TextButton(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(44, 40), alignment: Alignment.centerLeft),
                        onPressed: onToggleOpen,
                        child: Text(hidden > 0 ? trf('+{n} more', {'n': Fmt.n(hidden)}) : tr('Show fewer')),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One note per ticked page, with both pages and their questions saved under the words (POST notes, scope page).
class _NoteForm extends ConsumerStatefulWidget {
  const _NoteForm({required this.comp, required this.groups});
  final CompRef comp;
  final List<Map<String, dynamic>> groups;
  @override
  ConsumerState<_NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends ConsumerState<_NoteForm> {
  final _text = TextEditingController();
  late final List<Map<String, dynamic>> _left = [...widget.groups];
  int _saved = 0;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final words = _text.text.trim();
    try {
      // One at a time, each dropped once saved, so trying again never writes a note twice.
      while (_left.isNotEmpty) {
        final g = _left.first;
        await Api.instance.post('notes', {
          'scope': 'page',
          'body': '${words.isEmpty ? '' : '$words\n\n'}${_QuestionsTabState.noteContext(g)}',
          'site_id': widget.comp.siteId,
          'competitor_id': widget.comp.id,
          'page_url': g.o('url').str,
        });
        _left.removeAt(0);
        _saved++;
      }
      if (mounted) Navigator.pop(context, _saved);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message.isEmpty ? tr("The note didn't save. Your text is still here.") : tr(e.message);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(many(widget.groups.length, 'One note on this page', 'One note per page, {n} pages'), style: TextStyle(color: c.text2, fontSize: 13)),
      const SizedBox(height: 10),
      TextField(controller: _text, autofocus: true, minLines: 4, maxLines: 10, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: tr('Your note'), alignLabelWithHint: true)),
      const SizedBox(height: 12),
      Text(tr('Saved with it'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.muted)),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
        child: Text(widget.groups.map(_QuestionsTabState.noteContext).join('\n\n———\n\n'), style: TextStyle(fontSize: 12.5, color: c.text2, height: 1.4)),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: c.down)))),
      const SizedBox(height: 14),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Save note'))),
    ]);
  }
}
