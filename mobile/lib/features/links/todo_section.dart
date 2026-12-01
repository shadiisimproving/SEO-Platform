import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'backlinks_screen.dart';
import 'csv_tools.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

class TodoState {
  String mediator = '', sent = '', q = '';
  final Set<int> picked = {};
  void reset() {
    mediator = sent = q = '';
    picked.clear();
  }
}

final _guest = RegExp('guest|invit', caseSensitive: false);
bool needsArticle(Backlink b) => _guest.hasMatch(b.linkType ?? '') && b.articleUrl == null;

/// To do: links chosen from In consideration, on their way to a mediator, until they're placed (links-todo.js).
class TodoSection extends ConsumerWidget {
  const TodoSection({super.key, required this.data, required this.s, required this.edit, required this.onChange, required this.openSection});
  final LinksData data;
  final TodoState s;
  final bool edit;
  final VoidCallback onChange;
  final ValueChanged<String> openSection;

  void _set(VoidCallback f) {
    f();
    s.picked.clear();
    onChange();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final all = data.planned;
    if (all.isEmpty) {
      return sectionEmpty(tr('Nothing to do yet'), tr('Move links here from In consideration, add articles, then send them to your mediator.'),
          icon: LucideIcons.clock, action: tr('Open In consideration'), onAction: () => openSection('consideration'));
    }
    final names = {...data.mediatorNames, for (final b in all) ?b.mediator}.toList()..sort();
    if (s.mediator.isNotEmpty && !names.contains(s.mediator)) s.mediator = '';
    final mine = s.mediator.isEmpty ? all : all.where((b) => b.mediator == s.mediator).toList();
    final toSend = mine.where((b) => b.sentAt == null).length;
    final list = mine
        .where((b) => s.sent.isEmpty || (s.sent == 'sent') == (b.sentAt != null))
        .where((b) => matches(s.q, [b.src, b.domain, b.mediator, b.linkType, b.articleUrl, b.site]))
        .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: FilledButton.icon(onPressed: () => _export(context, ref), icon: const Icon(LucideIcons.download, size: 16), label: Text(tr('Export for a mediator'))),
      ),
      SearchSort(
        hint: tr('Search sites or mediators'),
        q: s.q,
        onSearch: (v) => _set(() => s.q = v),
        sort: names.isEmpty
            ? null
            : OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                icon: const Icon(LucideIcons.user, size: 16),
                label: Text(s.mediator.isEmpty ? tr('All mediators') : s.mediator, overflow: TextOverflow.ellipsis),
                onPressed: () async {
                  final v = await pickOne<String>(context, title: tr('Mediator'), current: s.mediator, options: [('', tr('All mediators')), for (final n in names) (n, n)]);
                  if (v != null) _set(() => s.mediator = v);
                },
              ),
      ),
      ChipRow(
        items: [ChipItem('', tr('All'), count: mine.length), ChipItem('tosend', tr('To send'), count: toSend), ChipItem('sent', tr('Sent'), count: mine.length - toSend)],
        selected: s.sent,
        onSelect: (v) => _set(() => s.sent = v),
      ),
      GrowingList<Backlink>(
        items: list,
        empty: Panel(
          child: Empty(tr(mine.isNotEmpty ? 'Nothing here with this search or status.' : 'Nothing here for this mediator.'),
              action: tr(mine.isNotEmpty ? 'Clear search and status' : 'Show all mediators'), onAction: () => _set(() {
                    s.sent = '';
                    s.mediator = '';
                    s.q = '';
                  })),
        ),
        row: (context, b, _) {
          final picked = s.picked.contains(b.id);
          final scores = [
            if (b.auth != null) '${tr('Authority')} ${Fmt.n(b.auth)}',
            if (b.pageAuthority != null) '${tr('Page authority')} ${Fmt.n(b.pageAuthority)}',
            if (b.rating != null) '${tr('Rating')} ${b.rating}',
          ].join(' · ');
          return Semantics(
            button: true,
            selected: picked,
            child: RowTile(
              selected: picked,
              leading: picked ? Icon(LucideIcons.circleCheck, size: 28, color: c.blue) : DomainLogo(b.domain, size: 28),
              title: Text(b.domain),
              sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SourceLink(b.src, text: bare(b.src), size: 12.5),
                if (scores.isNotEmpty) Text(scores),
                if (data.sites.length > 1) Text('${tr('for')} ${b.site}', style: TextStyle(color: c.muted)),
              ]),
              trailing: Pill(tr(b.sentAt != null ? 'Sent' : 'To send'), tone: b.sentAt != null ? Tone.good : Tone.idle),
              below: Wrap(spacing: 6, runSpacing: 4, children: [
                if (b.linkType != null) Pill(tr(b.linkType!)),
                if (b.mediator != null) Pill(b.mediator!, icon: LucideIcons.user),
                if (b.articleUrl != null) Pill(tr('Article'), icon: LucideIcons.fileText, tone: Tone.info),
                if (needsArticle(b)) Pill(tr('Needs an article'), tone: Tone.warn, icon: LucideIcons.triangleAlert),
              ]),
              onTap: s.picked.isNotEmpty ? () => _toggle(b.id) : () => _sheet(context, ref, b, names),
              onLongPress: edit ? () => _toggle(b.id) : null,
            ),
          );
        },
      ),
      listEnd(tr('Not counted in the cards above or checked until placed.')),
    ]);
  }

  void _toggle(int id) {
    s.picked.contains(id) ? s.picked.remove(id) : s.picked.add(id);
    onChange();
  }

  /// A To do link's sheet: link type, article, mediator and To send / Sent as pickers; Mark placed; Back to In consideration.
  void _sheet(BuildContext context, WidgetRef ref, Backlink b, List<String> names) {
    Future<bool> save(Map<String, Object?> body) async {
      try {
        await Api.instance.patch('backlinks/${b.id}/todo', body);
      } on ApiError catch (e) {
        if (context.mounted) toast(context, tr(e.message));
        return false;
      }
      await reloadLinks(ref);
      return true;
    }

    openSheet<void>(context, title: b.domain, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SourceLink(b.src, text: b.src),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: edit,
            leading: const Icon(LucideIcons.tag),
            title: Text(tr('Link type')),
            trailing: Text(b.linkType == null ? '—' : tr(b.linkType!)),
            onTap: () async {
              final v = await pickOne<String>(ctx, title: tr('Link type'), current: b.linkType ?? '', options: [('', '—'), for (final t in linkTypes) (t, tr(t))]);
              if (v == null) return;
              if (ctx.mounted) Navigator.pop(ctx);
              await save({'link_type': v.isEmpty ? null : v});
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: edit,
            leading: const Icon(LucideIcons.fileText),
            title: Text(tr('Article')),
            subtitle: Text(b.articleUrl ?? (needsArticle(b) ? tr('Needs an article') : '—'), maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: b.articleUrl == null ? null : IconButton(tooltip: tr('Open the article'), icon: const Icon(LucideIcons.externalLink, size: 18), onPressed: () => openLink(b.articleUrl!)),
            onTap: () async {
              final v = await askText(ctx, title: tr('Article'), hint: 'https://docs.google.com/…', initial: b.articleUrl ?? '', keyboard: TextInputType.url);
              if (v == null) return;
              if (ctx.mounted) Navigator.pop(ctx);
              await save({'article_url': v.isEmpty ? null : v});
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: edit,
            leading: const Icon(LucideIcons.user),
            title: Text(tr('Mediator')),
            trailing: Text(b.mediator ?? '—'),
            onTap: () async {
              final ctl = TextEditingController(text: b.mediator ?? '');
              final v = await openSheet<String>(ctx, title: tr('Mediator'), builder: (c2) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    NameField(controller: ctl, label: tr('Mediator'), names: names, autofocus: true),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => Navigator.pop(c2, ctl.text.trim()), child: Text(tr('Save'))),
                  ]));
              if (v == null) return;
              if (v.isEmpty) {
                if (ctx.mounted) toast(ctx, tr('Choose a mediator.'));
                return;
              }
              if (ctx.mounted) Navigator.pop(ctx);
              await save({'mediator': v});
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: edit,
            leading: const Icon(LucideIcons.send),
            title: Text(tr('Status')),
            trailing: Text(tr(b.sentAt != null ? 'Sent' : 'To send')),
            onTap: () async {
              final v = await pickOne<bool>(ctx, title: tr('Status'), current: b.sentAt != null, options: [(false, tr('To send')), (true, tr('Sent'))]);
              if (v == null) return;
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) await _setSent(context, ref, [b.id], v);
            },
          ),
          const SizedBox(height: 8),
          if (edit)
            FilledButton.icon(
              icon: const Icon(LucideIcons.check, size: 16),
              label: Text(tr('Mark placed')),
              onPressed: () {
                Navigator.pop(ctx);
                _placed(context, ref, b);
              },
            ),
          if (edit) const SizedBox(height: 8),
          if (edit)
            OutlinedButton.icon(
              icon: const Icon(LucideIcons.cornerDownLeft, size: 16),
              label: Text(tr('Back to In consideration')),
              onPressed: () async {
                Navigator.pop(ctx);
                await moveBack(context, ref, [b]);
              },
            ),
        ]));
  }

  /// Mark placed: the exact published address, then the link moves to Done (links-todo.js openPlaced / savePlaced).
  Future<void> _placed(BuildContext context, WidgetRef ref, Backlink b) async {
    final field = TextEditingController(text: b.src);
    final ok = await openSheet<bool>(context, title: tr('Mark placed'), builder: (ctx) {
      String? error;
      var busy = false;
      return StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(b.domain, style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 10),
            TextField(controller: field, autofocus: true, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: '${tr('Published address')} *', hintText: 'https://')),
            const SizedBox(height: 6),
            Text(tr("The exact page it's published on; the monthly check reads it."), style: Theme.of(ctx).textTheme.bodySmall),
            FormError(error),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final address = field.text.trim();
                      if (address.isEmpty) {
                        set(() => error = tr("Paste the article's address."));
                        return;
                      }
                      set(() => busy = true);
                      try {
                        await Api.instance.post('backlinks/${b.id}/placed', {'live_url': address});
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } on ApiError catch (e) {
                        set(() {
                          busy = false;
                          error = tr(e.message);
                        });
                      }
                    },
              child: Text(tr('Move to Done')),
            ),
          ]));
    });
    if (ok != true) return;
    await reloadLinks(ref);
    if (context.mounted) toast(context, '${b.domain}: ${tr('Live in Done')}');
  }

  /// One file per mediator: site, link type, article; then those links are marked Sent, with Undo (links-todo.js openExport).
  void _export(BuildContext context, WidgetRef ref) {
    final by = <String, List<Backlink>>{};
    for (final b in data.planned) {
      by.putIfAbsent(b.mediator ?? '', () => []).add(b);
    }
    final groups = by.entries.toList()..sort((a, b) => a.key.isEmpty ? 1 : b.key.isEmpty ? -1 : a.key.compareTo(b.key));
    openSheet<void>(context, title: tr('Export for a mediator'), builder: (ctx) {
      final c = C.of(ctx);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('One file each: site, link type, article.'), style: Theme.of(ctx).textTheme.bodySmall),
        Note(tr('Set each Google Doc to "Anyone with the link can view" first, or the mediator can\'t open it.')),
        for (final g in groups)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
            child: () {
              final links = g.value;
              if (g.key.isEmpty) {
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('No mediator'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${Fmt.n(links.length)} ${tr(links.length == 1 ? 'link' : 'links')}. ${tr('Give them a mediator first.')}', style: Theme.of(ctx).textTheme.bodySmall),
                ]);
              }
              final toSend = links.where((b) => b.sentAt == null).toList();
              final missing = toSend.where(needsArticle).length;
              final sent = links.length - toSend.length;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(g.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${Fmt.n(toSend.length)} ${tr('to send')}${sent > 0 ? ' · ${Fmt.n(sent)} ${tr('sent')}' : ''}', style: Theme.of(ctx).textTheme.bodySmall),
                if (missing > 0) Note('${Fmt.n(missing)} ${tr(missing == 1 ? 'guest post has no article link' : 'guest posts have no article link')}', warn: true, icon: LucideIcons.triangleAlert),
                const SizedBox(height: 6),
                Actions2([
                  if (toSend.isNotEmpty)
                    FilledButton.icon(
                      icon: const Icon(LucideIcons.download, size: 16),
                      label: Text('${tr('Export')} ${Fmt.n(toSend.length)}'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _runExport(context, ref, g.key, links, false);
                      },
                    ),
                  if (sent > 0)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _runExport(context, ref, g.key, links, true);
                      },
                      child: Text(tr(toSend.isNotEmpty ? 'Include sent' : 'Download again')),
                    ),
                ]),
              ]);
            }(),
          ),
      ]);
    });
  }

  Future<void> _runExport(BuildContext context, WidgetRef ref, String name, List<Backlink> links, bool includeSent) async {
    final toSend = links.where((b) => b.sentAt == null).toList();
    final file = includeSent ? links : toSend;
    final safe = name.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-').replaceAll(RegExp(r'^-|-$'), '');
    final text = csvFile([
      ['Site', 'Link type', 'Article'],
      for (final b in file) [b.domain, b.linkType ?? '', b.articleUrl ?? ''],
    ]);
    await shareCsv('links-for-${safe.isEmpty ? 'mediator' : safe}-${Day.iso(DateTime.now())}.csv', text);
    if (toSend.isEmpty) {
      if (context.mounted) toast(context, tr('File downloaded'));
      return;
    }
    if (!context.mounted) return;
    await _setSent(context, ref, [for (final b in toSend) b.id], true, words: '${Fmt.n(toSend.length)} ${tr(toSend.length == 1 ? 'link marked Sent' : 'links marked Sent')}');
  }
}

Future<void> _setSent(BuildContext context, WidgetRef ref, List<int> ids, bool sent, {String? words}) async {
  try {
    await Api.instance.post('backlinks/todo/sent', {'ids': ids, 'sent': sent});
  } on ApiError catch (e) {
    if (context.mounted) toast(context, words == null ? tr(e.message) : '${tr('Downloaded, but not marked as Sent.')} ${tr(e.message)}');
    return;
  }
  await reloadLinks(ref);
  if (words != null && context.mounted) {
    toast(context, words, action: tr('Undo'), onAction: () async {
      await Api.instance.post('backlinks/todo/sent', {'ids': ids, 'sent': false}).catchError((_) => null);
      await reloadLinks(ref);
    });
  }
}

/// Back to In consideration (links-todo.js moveBack).
Future<void> moveBack(BuildContext context, WidgetRef ref, List<Backlink> list) async {
  try {
    await Api.instance.post('backlinks/todo/move-back', {'ids': [for (final b in list) b.id]});
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
    return;
  }
  await reloadLinks(ref);
  if (context.mounted) toast(context, list.length == 1 ? '${list.first.domain}: ${tr('back in In consideration')}' : '${Fmt.n(list.length)} ${tr('back in In consideration')}');
}

Widget todoBar(BuildContext context, WidgetRef ref, LinksData d, TodoState s, VoidCallback changed) {
  final list = [for (final id in s.picked) ?d.byId(id)];
  void done() {
    s.picked.clear();
    changed();
  }

  return SelectionBar(
    count: list.length,
    onClear: done,
    actions: [
      TextButton(
        onPressed: () async {
          await _setSent(context, ref, [for (final b in list) b.id], true);
          done();
        },
        child: Text(tr('Sent')),
      ),
      TextButton(
        onPressed: () async {
          await moveBack(context, ref, list);
          done();
        },
        child: Text(tr('Back to In consideration')),
      ),
    ],
  );
}
