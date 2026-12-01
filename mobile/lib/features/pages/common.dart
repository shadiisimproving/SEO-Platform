import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/note_sheet.dart';

/// Pieces shared by the Pages area's screens (Pages, Content, Site map, Site health). Some could move to the toolkit:
/// [StatusTag], [Kpi]/[KpiGrid], [NoteBox], [NotesList], [RelatedTasks], [PageThumb], [SubTabs].

// ---- addresses ----------------------------------------------------------------------------------------------------

/// "/guide/brew/" from "https://site.example/guide/brew/" (decoded, like the web's pathOf).
String pathOf(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !u.hasScheme) return url;
  try {
    return Uri.decodeFull(u.path.isEmpty ? '/' : u.path);
  } catch (_) {
    return u.path;
  }
}

/// "site.example" from a full address, without www.
String hostOf(String url) {
  final u = Uri.tryParse(url.startsWith('http') ? url : 'https://$url');
  return (u?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');
}

/// The address without its scheme, for long lists of links ("site.example/old-offer").
String bareUrl(String url) => url.replaceFirst(RegExp(r'^https?://'), '');

/// Path and query of an address, "/" when empty (health.js pathOnly).
String pathOnly(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !u.hasScheme) return url;
  var s = u.path + (u.hasQuery ? '?${u.query}' : '');
  try {
    s = Uri.decodeFull(s);
  } catch (_) {}
  return s.isEmpty ? '/' : s;
}

/// My site's id for a host, or null when it isn't one of mine.
int? siteIdForHost(WidgetRef ref, String host) {
  for (final s in ref.read(bootProvider)?.sites ?? const <Site>[]) {
    if (s.host == host) return s.id;
  }
  return null;
}

/// Opens one page's view in Pages (other areas link here too: `/pages/page?url=<full address>`).
void openPageView(BuildContext context, String url) => context.push('/pages/page?url=${Uri.encodeComponent(url)}');

/// "Leads" → "Key events" while no site has picked its lead events (ga4-words.js GA4W.word).
String leadWord(String english, Map<String, dynamic> d) {
  const key = {
    'Leads': 'Key events', 'leads': 'key events', 'Pages that bring leads': 'Pages with key events', 'Lead rate': 'Key event rate, at most',
  };
  const mixed = {'Leads': 'Leads and key events', 'leads': 'leads and key events', 'Lead rate': 'Lead rate, at most'};
  final kind = d['lead_kind'] ?? d['kind'];
  if (kind == 'mixed') return mixed[english] ?? english;
  if (kind == 'key_events') return key[english] ?? english;
  return english;
}

String pctWord(num v, {int decimals = 0}) => Fmt.pct(v, decimals: decimals);

/// "%" or " %" (French puts a space before it).
String get pctUnit => Words.lang == 'fr' ? ' %' : '%';

/// A day ("2026-11-28" or a timestamp) as "28 Nov 2026".
String dayWord(String? iso) {
  if (iso == null || iso.length < 10) return '—';
  final d = iso.substring(0, 10);
  return Day.valid(d) ? Fmt.day(d) : iso;
}

/// A moment as "28 Nov 2026, 14:05" on the phone's own clock.
String stampWord(String? iso) {
  if (iso == null || iso.isEmpty) return '—';
  final t = DateTime.tryParse(iso.replaceFirst(' ', 'T'));
  if (t == null) return iso;
  final l = t.isUtc ? t.toLocal() : t;
  return '${Fmt.day(Day.iso(l))}, ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

// ---- small pieces -------------------------------------------------------------------------------------------------

enum Sev { good, warn, crit, info }

Sev sevOf(String? s) => switch (s) { 'crit' || 'serious' => Sev.crit, 'warn' => Sev.warn, 'good' => Sev.good, _ => Sev.info };

/// A status as a small tag with its icon and word (never colour alone): Critical, Warning, Info, OK…
class StatusTag extends StatelessWidget {
  const StatusTag(this.sev, this.label, {super.key});
  final Sev sev;
  final String label;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg, ic) = switch (sev) {
      Sev.crit => (c.down, c.downPale, LucideIcons.octagonAlert),
      Sev.warn => (c.warn, c.warnPale, LucideIcons.triangleAlert),
      Sev.good => (c.up, c.upPale, LucideIcons.circleCheck),
      Sev.info => (c.text2, c.track, LucideIcons.info),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ic, size: 12, color: fg),
        const SizedBox(width: 4),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg))),
      ]),
    );
  }
}

/// A number card (the web's cb-kpi): label, value, a line under it; tapping it can filter a list.
class Kpi extends StatelessWidget {
  const Kpi({super.key, required this.label, required this.value, this.change, this.sub, this.onTap, this.selected = false, this.warn = false, this.extra});
  final String label, value;
  final Widget? change, sub, extra;
  final VoidCallback? onTap;
  final bool selected, warn;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final box = Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: selected ? c.bluePale : c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? c.blue : (warn ? c.warn : c.line)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.text2)),
        const SizedBox(height: 4),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 2, children: [
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.1, color: c.text, fontFeatures: const [FontFeature.tabularFigures()])),
          ?change,
        ]),
        if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: DefaultTextStyle.merge(style: TextStyle(fontSize: 12, color: c.muted), child: sub!)),
        ?extra,
      ]),
    );
    if (onTap == null) return box;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(color: Colors.transparent, child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: box)),
    );
  }
}

/// Number cards two by two.
class KpiGrid extends StatelessWidget {
  const KpiGrid(this.cards, {super.key});
  final List<Widget> cards;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: cards[i]),
            const SizedBox(width: 8),
            Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox.shrink()),
          ]),
        ),
      ));
    }
    return Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), child: Column(children: rows));
  }
}

/// A note line with its icon: info (grey), warn (amber), crit (red).
class NoteBox extends StatelessWidget {
  const NoteBox(this.text, {super.key, this.sev = Sev.info, this.action, this.onAction, this.margin = const EdgeInsets.fromLTRB(12, 0, 12, 10)});
  final String text;
  final Sev sev;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets margin;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg, ic) = switch (sev) {
      Sev.crit => (c.down, c.downPale, LucideIcons.octagonAlert),
      Sev.warn => (c.warn, c.warnPale, LucideIcons.triangleAlert),
      Sev.good => (c.up, c.upPale, LucideIcons.circleCheck),
      Sev.info => (c.text2, c.sunk, LucideIcons.info),
    };
    return Container(
      margin: margin,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: sev == Sev.info ? Border.all(color: c.line) : null),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(ic, size: 16, color: fg)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: sev == Sev.info ? c.text2 : fg, height: 1.35))),
        if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
      ]),
    );
  }
}

/// A small heading inside a card ("Searches that bring it").
class SubHead extends StatelessWidget {
  const SubHead(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(14, 14, 14, 6)});
  final String text;
  final Widget? trailing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.of(context).text))),
          ?trailing,
        ]),
      );
}

/// A quiet line of text inside a card.
class Quiet extends StatelessWidget {
  const Quiet(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(14, 4, 14, 12)});
  final String text;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Padding(padding: padding, child: SizedBox(width: double.infinity, child: Text(text, style: TextStyle(fontSize: 13, color: C.of(context).text2, height: 1.35))));
}

/// An address that opens in the phone's browser.
class LinkText extends StatelessWidget {
  const LinkText(this.url, {super.key, this.text, this.mono = true, this.maxLines = 2, this.size = 13});
  final String url;
  final String? text;
  final bool mono;
  final int maxLines;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      container: true,
      link: true,
      child: InkWell(
        onTap: () => openLink(url),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: Text(text ?? bareUrl(url), maxLines: maxLines, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: size, color: c.blueText, fontWeight: FontWeight.w500, decoration: TextDecoration.underline, decorationColor: c.soft)),
          ),
        ),
      ),
    );
  }
}

/// Tabs inside a screen (Content's All pages / Content tracker…, Site health's four parts): a row of chips.
class SubTabs extends StatelessWidget {
  const SubTabs({super.key, required this.tabs, required this.selected, required this.onSelect});
  final List<ChipItem> tabs;
  final String selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) => ChipRow(items: tabs, selected: selected, onSelect: onSelect, padding: const EdgeInsets.fromLTRB(12, 12, 12, 12));
}

/// A switch with its words, 44 px tall at least.
class SwitchLine extends StatelessWidget {
  const SwitchLine({super.key, required this.label, required this.value, required this.onChanged, this.sub});
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return MergeSemantics(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        minTileHeight: 48,
        title: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: sub == null ? null : Text(sub!, style: TextStyle(fontSize: 12.5, color: c.muted)),
        trailing: Switch(value: value, onChanged: onChanged),
        onTap: onChanged == null ? null : () => onChanged!(!value),
      ),
    );
  }
}

/// A progress card for a long job: what it does, a bar, and Stop.
class JobProgress extends StatelessWidget {
  const JobProgress({super.key, required this.text, this.sub, required this.share, this.onStop, this.stopping = false, this.paused = false});
  final String text;
  final String? sub;
  final double share;
  final VoidCallback? onStop;
  final bool stopping, paused;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (!paused) SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: c.blue)) else Icon(LucideIcons.pause, size: 18, color: c.warn),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                if (sub != null) Text(sub!, style: TextStyle(fontSize: 12.5, color: c.text2)),
              ]),
            ),
            if (onStop != null || stopping) OutlinedButton(onPressed: stopping ? null : onStop, child: Text(tr(stopping ? 'Stopping…' : 'Stop'))),
          ]),
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: share.clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: c.track, color: c.blue)),
        ]),
      ),
    );
  }
}

/// Where a choice of website sits: a button with the site's logo that opens a list.
class SitePickButton extends StatelessWidget {
  const SitePickButton({super.key, required this.host, required this.onTap, this.label = 'Website', this.them = false, this.enabled = true});
  final String host;
  final String label;
  final VoidCallback onTap;
  final bool them, enabled;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      container: true,
      button: true,
      label: '${tr(label)}: $host',
      excludeSemantics: true,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 12), alignment: Alignment.centerLeft),
        onPressed: enabled ? onTap : null,
        child: Row(children: [
          DomainLogo(host, them: them, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(host, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text))),
          Icon(LucideIcons.chevronDown, size: 16, color: c.muted),
        ]),
      ),
    );
  }
}

// ---- page pictures (page-thumbs.js) -------------------------------------------------------------------------------

final picturesReq = Req('site-pages/pictures');

/// The picture a page of my sites shares, else its site's logo in the same box, so titles line up.
class PageThumb extends ConsumerWidget {
  const PageThumb(this.url, {super.key, this.image, this.size = 44});
  final String url;
  final String? image;
  final double size;

  static String _key(String path) {
    var p = path.split('?').first.split('#').first;
    while (p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return '$p/';
  }

  /// The title and picture the page reader saw, from /api/site-pages/pictures ({sites: {host: {path/: [title, image]}}}).
  static List<dynamic>? facts(dynamic pictures, String url) {
    final host = hostOf(url);
    final site = asMap(pictures).m('sites')[host];
    if (site is! Map) return null;
    final v = site[_key(pathOf(url))];
    return v is List ? v : null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final pics = ref.watch(apiGet(picturesReq)).value;
    final fact = facts(pics, url);
    final given = image != null && image!.startsWith('http') ? image : null;
    final src = given ?? (fact != null && fact.length > 1 && '${fact[1]}'.startsWith('http') ? '${fact[1]}' : null);
    final host = hostOf(url);
    final logo = Container(
      width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.line)),
      child: DomainLogo(host, them: false, size: size / 2),
    );
    if (src == null) return ExcludeSemantics(child: logo);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(src, width: size, height: size, fit: BoxFit.cover, webHtmlElementStrategy: WebHtmlElementStrategy.fallback, errorBuilder: (_, _, _) => logo),
      ),
    );
  }
}

// ---- notes about a page or a folder (comp-notes.js block) -----------------------------------------------------------

/// The notes on one page (scope page) or one folder (scope section), newest first, with Add, Edit and Delete (Undo).
class NotesList extends ConsumerWidget {
  const NotesList({super.key, required this.about, this.title, this.canEdit = true});
  final NoteAbout about;
  final String? title;
  final bool canEdit;

  Req get req => about.scope == 'section'
      ? Req('notes', {'scope': 'section', 'page_url': about.pageUrl})
      : Req('notes', {'page_url': about.pageUrl});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (title != null)
        SubHead(title!, trailing: canEdit ? TextButton.icon(
          icon: const Icon(LucideIcons.plus, size: 16),
          label: Text(tr('Add a note')),
          onPressed: () async {
            if (await showAddNote(context, ref, about)) reload(ref, req);
          },
        ) : null),
      Loaded(req, blocks: 1, data: (d) {
        final notes = asMap(d).l('notes');
        if (notes.isEmpty) return Quiet(tr('No notes yet.'));
        return Column(children: [
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 6, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 3), child: Icon(LucideIcons.stickyNote, size: 15, color: c.muted)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(asMap(n).s('body') ?? '', style: const TextStyle(fontSize: 14, height: 1.35)),
                    const SizedBox(height: 2),
                    Text([asMap(n).s('updated_by') ?? asMap(n).s('created_by'), Fmt.ago(asMap(n).s('updated_at') ?? asMap(n).s('created_at'))].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
                        style: TextStyle(fontSize: 12, color: c.muted)),
                  ]),
                ),
                if (canEdit)
                  PopupMenuButton<String>(
                    tooltip: tr('More'),
                    icon: Icon(LucideIcons.ellipsisVertical, size: 18, color: c.muted),
                    onSelected: (what) => what == 'edit' ? _edit(context, ref, asMap(n)) : _delete(context, ref, asMap(n)),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'edit', child: Text(tr('Edit'))),
                      PopupMenuItem(value: 'delete', child: Text(tr('Delete'))),
                    ],
                  ),
              ]),
            ),
        ]);
      }),
    ]);
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Map<String, dynamic> n) async {
    final text = await askText(context, title: tr('Edit the note'), initial: n.s('body') ?? '', lines: 4);
    if (text == null || text.isEmpty || !context.mounted) return;
    try {
      await Api.instance.patch('notes/${n['id']}', {'body': text, if (n['updated_at'] != null) 'expected_updated_at': n['updated_at']});
      await reload(ref, req);
      if (context.mounted) toast(context, tr('Saved'));
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Map<String, dynamic> n) async {
    try {
      await Api.instance.delete('notes/${n['id']}');
      await reload(ref, req);
      if (!context.mounted) return;
      toast(context, tr('Note deleted'), action: tr('Undo'), onAction: () async {
        try {
          await Api.instance.post('notes/${n['id']}/restore');
          await reload(ref, req);
        } catch (_) {}
      });
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }
}

// ---- tasks about a page (tasks.js relatedTasks) ---------------------------------------------------------------------

final tasksReq = Req('tasks');

({String host, String path}) _pageParts(String value) {
  var text = value.trim().toLowerCase();
  try {
    text = Uri.decodeFull(text);
  } catch (_) {}
  text = text.replaceFirst(RegExp(r'^[a-z][a-z0-9+.-]*://'), '').replaceFirst(RegExp(r'^www\.'), '').replaceFirst(RegExp(r'[?#].*$'), '');
  final first = text.split('/').first;
  final host = first.contains('.') ? first : '';
  var path = host.isNotEmpty ? text.substring(first.length) : (text.startsWith('/') ? text : '/$text');
  path = path.replaceFirst(RegExp(r'/+$'), '');
  return (host: host, path: path);
}

bool samePage(String a, String b) {
  final x = _pageParts(a), y = _pageParts(b);
  return x.path == y.path && (x.host.isEmpty || y.host.isEmpty || x.host == y.host);
}

bool taskOpen(Map<String, dynamic> t) => t['status'] != 'done';

/// The tasks about one page, open ones first.
List<Map<String, dynamic>> tasksAbout(dynamic answer, {required String host, required String page}) {
  final out = <Map<String, dynamic>>[];
  for (final t in asMap(answer).l('tasks')) {
    final m = asMap(t);
    final th = m.s('site_host');
    if (host.isNotEmpty && th != null && th.isNotEmpty && th != host) continue;
    if (m.l('pages').any((p) => samePage('$p', page))) out.add(m);
  }
  out.sort((a, b) => (taskOpen(a) ? 0 : 1) - (taskOpen(b) ? 0 : 1));
  return out;
}

/// The tasks linked to a page, as rows; tapping one shows its details.
class RelatedTasks extends ConsumerWidget {
  const RelatedTasks({super.key, required this.host, required this.page});
  final String host, page;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    return Loaded(tasksReq, blocks: 1, data: (d) {
      final list = tasksAbout(d, host: host, page: page);
      if (list.isEmpty) return Quiet(tr('No task is about this page yet.'));
      return Column(children: [
        for (final t in list)
          RowTile(
            title: Text(t.s('title') ?? '', style: TextStyle(decoration: taskOpen(t) ? null : TextDecoration.lineThrough, color: taskOpen(t) ? c.text : c.muted)),
            sub: Text([tr(_statusWord(t.s('status'))), t.s('owner_label'), if (t.s('due') != null && Day.valid(t.s('due'))) Fmt.dayShort(t.s('due')!)].whereType<String>().where((s) => s.isNotEmpty).join(' · ')),
            trailing: Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
            onTap: () => _showTask(context, t),
          ),
      ]);
    });
  }

  static String _statusWord(String? s) => switch (s) { 'doing' || 'in_progress' => 'In progress', 'done' => 'Done', 'review' => 'Review', _ => 'To do' };

  void _showTask(BuildContext context, Map<String, dynamic> t) {
    final c = C.of(context);
    openSheet<void>(context, title: t.s('title') ?? '', builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FactRow(tr('Status'), Text(tr(_statusWord(t.s('status'))))),
          FactRow(tr('Assigned to'), Text(t.s('owner_label') ?? tr('No one yet'))),
          FactRow(tr('Due date'), Text(t.s('due') != null && Day.valid(t.s('due')) ? Fmt.day(t.s('due')!) : '—')),
          FactRow(tr('Priority'), Text(tr(switch (t.s('priority')) { 'high' => 'High', 'low' => 'Low', _ => 'Medium' }))),
          if ((t.s('description') ?? '').isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 0), child: Text(t.s('description')!, style: TextStyle(color: c.text2))),
        ]));
  }
}

// ---- reading server answers ---------------------------------------------------------------------------------------
// The toolkit's Json extension can't be used on a Map (Map.map wins) nor on dynamic values (extensions don't apply), so
// this area reads answers with these: r.n('clicks'), r.s('title'), r.m('summary'), r.l('pages'), asMap(x).

Map<String, dynamic> asMap(Object? x) => x is Map ? x.cast<String, dynamic>() : const {};
List<dynamic> asList(Object? x) => x is List ? x : const [];
num? asNum(Object? x) => x is num ? x : (x is String ? num.tryParse(x) : null);
String? asStr(Object? x) => x == null ? null : '$x';

extension JsonMap on Map<String, dynamic> {
  num? n(String k) => asNum(this[k]);
  int? i(String k) => asNum(this[k])?.toInt();
  String? s(String k) => asStr(this[k]);
  Map<String, dynamic> m(String k) => asMap(this[k]);
  List<dynamic> l(String k) => asList(this[k]);
  List<Map<String, dynamic>> ms(String k) => [for (final x in asList(this[k])) asMap(x)];
  bool y(String k) => this[k] == true;
}
