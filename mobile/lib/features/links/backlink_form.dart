import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'csv_tools.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// Add backlink / Edit backlink: the web's addBacklinkPanel (mockup.js) as a full page. Our site and the source page are
/// needed; the rest sits in folded groups (Target, Status and type, UTM, Mediator, Cost) that open when they hold something.
class BacklinkFormPage extends ConsumerStatefulWidget {
  const BacklinkFormPage({super.key, required this.data, this.edit, this.copy, this.prospect, this.src, this.target, this.site});
  final LinksData data;
  final Backlink? edit, copy;
  final Prospect? prospect;
  final String? src, target, site;
  @override
  ConsumerState<BacklinkFormPage> createState() => _BacklinkFormPageState();
}

class _BacklinkFormPageState extends ConsumerState<BacklinkFormPage> {
  late final Backlink? from = widget.edit ?? widget.copy;
  late String? site;
  late final src = TextEditingController(text: widget.edit?.src ?? widget.src ?? '');
  late final target = TextEditingController(text: widget.target ?? from?.target ?? '');
  late final anchor = TextEditingController(text: from?.anchor ?? '');
  late final keyword = TextEditingController(text: from?.keyword ?? '');
  late String anchorKind = from?.anchorKind ?? '';
  late String status = from?.status ?? 'live';
  late final linkType = TextEditingController(text: from?.linkType ?? '');
  final paste = TextEditingController();
  late final utmSource = TextEditingController(text: from?.utmSource ?? '');
  late final utmMedium = TextEditingController(text: from?.utmMedium ?? '');
  late final utmCampaign = TextEditingController(text: from?.utmCampaign ?? '');
  late final mediator = TextEditingController(text: from?.mediator ?? '');
  late final contact = TextEditingController(text: from?.contact ?? '');
  late final platform = TextEditingController(text: from?.platform ?? '');
  late final billed = TextEditingController(text: from?.billedText ?? (from?.billed != null ? '${from!.billed}' : ''));
  late final cost = TextEditingController(text: from?.priceText ?? (from != null && from!.cost != 0 ? '${from!.cost}' : ''));
  late String owner = from?.owner ?? '';
  late final placed = TextEditingController(text: from?.placed ?? '');
  late final due = TextEditingController(text: from?.due ?? '');
  late final renewal = TextEditingController(text: from?.renewal ?? '');
  late final notes = TextEditingController(text: from?.notes ?? '');
  String? srcError, pasteNote, generated, generateError, medHelp, saveError;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final sites = widget.data.sites;
    final picked = ref.read(siteHostProvider);
    site = widget.edit?.site ?? widget.site ?? widget.copy?.site ?? picked ?? (sites.length == 1 ? sites.first.host : null);
    if (site != null && !_allSites.any((s) => s == site)) site = null;
  }

  List<String> get _allSites => [for (final s in ref.read(bootProvider)?.sites ?? const <Site>[]) s.host];

  String? _validate() {
    final v = src.text.trim();
    if (v.isEmpty) return tr('Enter the linking page');
    if (!RegExp(r'^https?://[^\s.]+\.[^\s]+').hasMatch(v)) return tr('Enter a full https:// address');
    return null;
  }

  /// "Already links to {site}: {n}." and the other-language hint (backlinks-seo.js duplicateNote / languageNote).
  List<Widget> _notes() {
    final out = <Widget>[];
    final domain = rootDomain(src.text.trim());
    if (domain.isEmpty || site == null) return out;
    final same = widget.data.links.where((b) => b.site == site && b.domain == domain && b.id != widget.edit?.id && b.status != 'planned').length;
    if (same > 0) {
      out.add(Note(trf('Already links to {site}: {n}.', {'site': site, 'n': same == 1 ? tr('1 link') : '${Fmt.n(same)} ${tr('links')}'}), icon: LucideIcons.copy, warn: true));
    }
    final mine = _siteLang(site!), theirs = _guessLang(src.text.trim(), domain);
    if (mine != null && theirs != null && !_sameLang(theirs.$1, mine)) {
      out.add(Note(trf('Looks to be in {a} ({why}); {site} is in {b}.', {'a': theirs.$1.toUpperCase(), 'why': theirs.$2, 'site': site, 'b': mine.toUpperCase()})));
    }
    return out;
  }

  static const _langs = {'en', 'fr', 'de', 'es', 'it', 'nl', 'pt', 'pl', 'ru', 'ja', 'zh', 'ar', 'sv', 'da', 'no', 'nb', 'fi', 'cs', 'el', 'tr', 'ro', 'hu', 'ko', 'he', 'uk', 'id', 'th', 'vi'};
  static const _tldLang = {'fr': 'fr', 'de': 'de', 'at': 'de', 'es': 'es', 'mx': 'es', 'cl': 'es', 'it': 'it', 'nl': 'nl', 'pt': 'pt', 'br': 'pt', 'pl': 'pl', 'ru': 'ru', 'jp': 'ja', 'cn': 'zh', 'se': 'sv', 'dk': 'da', 'no': 'no', 'fi': 'fi', 'cz': 'cs', 'gr': 'el', 'tr': 'tr', 'ro': 'ro', 'hu': 'hu', 'kr': 'ko', 'il': 'he', 'ua': 'uk', 'uk': 'en', 'au': 'en', 'nz': 'en', 'ie': 'en', 'sa': 'ar', 'eg': 'ar'};
  bool _sameLang(String a, String b) => a == b || ({'no', 'nb'}.contains(a) && {'no', 'nb'}.contains(b));

  String? _siteLang(String host) {
    final known = widget.data.facts[host]?['lang'].str;
    if (known != null && known.isNotEmpty) return known;
    final counts = <String, int>{};
    for (final b in widget.data.links) {
      final l = (b.check['target_lang'].str ?? '');
      if (b.site == host && l.length >= 2) counts[l.substring(0, 2)] = (counts[l.substring(0, 2)] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    return (counts.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
  }

  (String, String)? _guessLang(String address, String domain) {
    for (final b in widget.data.links) {
      final l = b.check['page_lang'].str;
      if (b.domain == domain && l != null && l.length >= 2) return (l.substring(0, 2), tr('from an earlier check'));
    }
    final u = Uri.tryParse(address);
    if (u == null || u.host.isEmpty) return null;
    final first = u.pathSegments.where((s) => s.isNotEmpty).firstOrNull ?? '';
    final m = RegExp(r'^([a-z]{2})(?:[-_][a-z]{2})?$', caseSensitive: false).firstMatch(first);
    if (m != null && _langs.contains(m[1]!.toLowerCase())) return (m[1]!.toLowerCase(), trf('from {x} in the address', {'x': '/$first/'}));
    final labels = u.host.toLowerCase().split('.');
    if (labels.length > 2 && _langs.contains(labels.first)) return (labels.first, trf('from {x} in the address', {'x': '${labels.first}.'}));
    final tld = labels.last;
    if (_tldLang.containsKey(tld)) return (_tldLang[tld]!, trf('from {x} in the address', {'x': '.$tld'}));
    return null;
  }

  /// UTM values read from a link pasted as placed.
  void _readPaste(String v) {
    final u = Uri.tryParse(v.trim());
    if (u == null) return;
    final q = u.queryParameters;
    if ((q['utm_source'] ?? '').isNotEmpty || (q['utm_campaign'] ?? '').isNotEmpty) {
      setState(() {
        utmSource.text = q['utm_source'] ?? '';
        utmMedium.text = q['utm_medium'] ?? '';
        utmCampaign.text = q['utm_campaign'] ?? '';
        pasteNote = tr('UTM values read from the link');
        if (target.text.isEmpty) target.text = u.path;
      });
    }
  }

  /// Filled in where empty, so what's saved is exactly what's in the address (mockup.js #bl-generate).
  void _generate() {
    final source = utmSource.text.trim().isNotEmpty ? utmSource.text.trim() : (RegExp(r'^https?://(?:www\.)?([^./]+)', caseSensitive: false).firstMatch(src.text)?.group(1)?.toLowerCase() ?? 'backlink');
    final medium = utmMedium.text.trim().isNotEmpty ? utmMedium.text.trim() : 'backlink';
    final used = {for (final b in widget.data.links) ?b.utmCampaign};
    var next = widget.data.links.fold<int>(100, (m, b) => b.id > m ? b.id : m) + 1;
    while (used.contains('bl-$next')) {
      next++;
    }
    final campaign = utmCampaign.text.trim().isNotEmpty ? utmCampaign.text.trim() : 'bl-$next';
    final (url, error) = taggedLink(site: site ?? '', target: target.text, source: source, medium: medium, campaign: campaign);
    setState(() {
      generateError = error == null ? null : tr(error);
      generated = url;
      if (url != null) {
        utmSource.text = source;
        utmMedium.text = medium;
        utmCampaign.text = campaign;
      }
    });
  }

  void _mediatorTyped(String v) {
    final known = widget.data.mediators.where((m) => (m['name'].str ?? '').toLowerCase().trim() == v.toLowerCase().trim()).firstOrNull;
    setState(() {
      if (known != null) {
        if (contact.text.trim().isEmpty && known['contact'].str != null) contact.text = known['contact'].str!;
        if (platform.text.trim().isEmpty && known['platform'].str != null) platform.text = known['platform'].str!;
        if (cost.text.trim().isEmpty && known['price_text'].str != null) cost.text = known['price_text'].str!;
        medHelp = tr('Known mediator: empty fields filled in.');
      } else {
        medHelp = v.trim().isEmpty ? tr('Pick a name or type a new one') : trf('New mediator: {name}, added on save.', {'name': v.trim()});
      }
    });
  }

  Map<String, Object?> _row(int siteId) {
    String? f(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    return {
      'site_id': siteId, 'source_url': src.text.trim(), 'status': status, 'target_url': f(target), 'anchor': f(anchor), 'link_type': f(linkType),
      'placed': f(placed), 'due': f(due), 'renewal': f(renewal), 'price_text': f(cost), 'billed_text': f(billed), 'mediator': f(mediator),
      'contact': f(contact), 'platform': f(platform), 'utm_source': f(utmSource), 'utm_medium': f(utmMedium), 'utm_campaign': f(utmCampaign),
      'owner': owner.isEmpty ? null : owner, 'notes': f(notes), 'keyword': f(keyword), 'anchor_kind': anchorKind.isEmpty ? null : anchorKind,
    };
  }

  String _serverSays(String m) {
    final row = RegExp(r'^(.+?): ([^:]+)$', dotAll: true).firstMatch(m);
    return row != null ? '${row[1]}: ${tr(row[2]!)}' : tr(m);
  }

  Future<void> _save() async {
    final err = _validate();
    if (err != null) {
      setState(() => srcError = err);
      return;
    }
    if (site == null) {
      setState(() => srcError = tr('Add your own website first'));
      return;
    }
    final siteId = (ref.read(bootProvider)?.sites ?? const <Site>[]).firstWhere((s) => s.host == site).id;
    final nav = Navigator.of(context);
    setState(() {
      busy = true;
      saveError = null;
    });
    try {
      if (widget.edit != null) {
        await Api.instance.put('backlinks/${widget.edit!.id}', _row(siteId));
        await reloadLinks(ref);
        if (!mounted) return;
        Navigator.pop(context);
        toast(context, tr('Backlink updated'));
        return;
      }
      final Object? a = await Api.instance.post('backlinks/bulk', {'rows': [_row(siteId)]});
      final saved = a.map['saved'].list;
      final removed = [for (final x in a.map['prospects_removed'].list) x.integer];
      final p = widget.prospect;
      if (saved.isEmpty && p == null) {
        setState(() {
          busy = false;
          srcError = tr('Already logged');
        });
        return;
      }
      // Saving a link is what takes its prospect off In consideration; if the server didn't already, it goes here.
      if (p != null && !removed.contains(p.id)) await Api.instance.delete('prospects/${p.id}').catchError((_) => null);
      await reloadLinks(ref);
      if (!mounted) return;
      final ctx = nav.context;
      nav.pop();
      if (!ctx.mounted) return;
      if (saved.isEmpty) {
        toast(ctx, tr('Already logged. Removed from In consideration.'));
        return;
      }
      final id = saved.first.map['id'].integer;
      toast(ctx, tr('Backlink saved'), action: tr('Undo'), onAction: () async {
        final stuck = await deleteMany(ref, [?id]);
        if (stuck == 0 && p != null) await restoreProspects(ref, [p]);
        await reloadLinks(ref);
      });
    } on ApiError catch (e) {
      setState(() {
        busy = false;
        srcError = _serverSays(e.message);
      });
    }
  }

  Widget _date(TextEditingController c, String label) => TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: tr(label),
          hintText: 'YYYY-MM-DD',
          suffixIcon: IconButton(
            tooltip: tr(label),
            icon: const Icon(LucideIcons.calendar, size: 18),
            onPressed: () async {
              final now = DateTime.now();
              final d = await showDatePicker(context: context, firstDate: DateTime(now.year - 10), lastDate: DateTime(now.year + 5), initialDate: Day.valid(c.text) ? Day.parse(c.text) : now);
              if (d != null) setState(() => c.text = Day.iso(d));
            },
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final edit = widget.edit;
    final boot = ref.watch(bootProvider);
    final owners = {...?boot?.team, if (owner.isNotEmpty) owner}.toList();
    final siteHosts = _allSites;
    final types = [for (final t in linkTypes) tr(t)];
    return Scaffold(
      appBar: AppBar(title: Text(tr(edit != null ? 'Edit backlink' : 'Add backlink'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        if (edit == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(tr(widget.prospect != null ? 'From In consideration; moves to Done when you save.' : 'Everything else is optional'), style: TextStyle(color: c.text2)),
          ),
        DropdownButtonFormField<String>(
          initialValue: site,
          decoration: InputDecoration(labelText: '${tr('Our site')} *'),
          items: [for (final h in siteHosts) DropdownMenuItem(value: h, child: Text(h))],
          onChanged: (v) => setState(() => site = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: src,
          autofocus: widget.prospect == null && edit == null && (widget.src ?? '').isEmpty,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(labelText: '${tr('Source page')} *', hintText: 'https://', errorText: srcError, errorMaxLines: 3),
          onChanged: (_) => setState(() => srcError = null),
          onEditingComplete: () => setState(() => srcError = src.text.trim().isEmpty ? null : _validate()),
        ),
        ..._notes(),
        Fold(title: tr('Target'), hint: tr('optional'), open: widget.target != null || widget.prospect != null || from?.anchor != null || from?.keyword != null || from?.anchorKind != null, children: [
          TextField(controller: target, autocorrect: false, decoration: InputDecoration(labelText: tr('Target page'), hintText: '/page/')),
          TextField(controller: anchor, decoration: InputDecoration(labelText: tr('Anchor text'))),
          TextField(controller: keyword, decoration: InputDecoration(labelText: tr('Keyword'))),
          DropdownButtonFormField<String>(
            initialValue: anchors.containsKey(anchorKind) ? anchorKind : '',
            decoration: InputDecoration(labelText: tr('Anchor type')),
            items: [DropdownMenuItem(value: '', child: Text(tr('Automatic'))), for (final e in anchors.entries) DropdownMenuItem(value: e.key, child: Text(tr(e.value.$1)))],
            onChanged: (v) => anchorKind = v ?? '',
          ),
        ]),
        Fold(title: tr('Status and type'), hint: tr('optional'), open: from != null, children: [
          DropdownButtonFormField<String>(
            initialValue: status,
            decoration: InputDecoration(labelText: tr('Status')),
            items: [
              DropdownMenuItem(value: 'live', child: Text(tr('Live '))),
              DropdownMenuItem(value: 'lost', child: Text(tr('Lost '))),
              DropdownMenuItem(value: 'planned', child: Text(tr('Planned'))),
              if (from?.status == 'nofollow') DropdownMenuItem(value: 'nofollow', child: Text(tr('Nofollow'))),
            ],
            onChanged: (v) => status = v ?? status,
          ),
          NameField(controller: linkType, label: tr('Link type'), names: types),
        ]),
        Fold(title: tr('UTM in this link?'), hint: tr('optional'), open: from?.hasUtm ?? false, children: [
          TextField(
            controller: paste,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: tr('Link as placed'), hintText: 'https://site/page/?utm_source=…', helperText: pasteNote),
            onChanged: _readPaste,
          ),
          Row(children: [
            Expanded(child: TextField(controller: utmSource, autocorrect: false, decoration: InputDecoration(labelText: tr('Source')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: utmMedium, autocorrect: false, decoration: InputDecoration(labelText: tr('Medium')))),
          ]),
          TextField(controller: utmCampaign, autocorrect: false, decoration: InputDecoration(labelText: tr('Campaign'))),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: _generate, child: Text(tr('Generate tagged link')))),
          if (generateError != null) FormError(generateError),
          if (generated != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('Give this link to the mediator.'), style: TextStyle(color: c.text2, fontSize: 13)),
                const SizedBox(height: 6),
                SelectableText(generated!, style: TextStyle(fontSize: 13, color: c.text)),
                const SizedBox(height: 6),
                Actions2([
                  OutlinedButton.icon(
                    icon: const Icon(LucideIcons.copy, size: 16),
                    label: Text(tr('Copy')),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: generated!));
                      if (context.mounted) toast(context, tr('Copied'));
                    },
                  ),
                  OutlinedButton.icon(icon: const Icon(LucideIcons.share2, size: 16), label: Text(tr('Share')), onPressed: () => shareText(generated!)),
                ]),
                Text(tr("UTM values are case sensitive: don't retype it."), style: TextStyle(color: c.muted, fontSize: 12.5)),
              ]),
            ),
        ]),
        Fold(title: tr('Mediator'), hint: tr('optional'), open: from?.mediator != null || from?.contact != null || from?.platform != null, children: [
          NameField(controller: mediator, label: tr('Mediator'), names: widget.data.mediatorNames, helper: medHelp ?? tr('Pick a name or type a new one'), onChanged: _mediatorTyped),
          TextField(controller: contact, decoration: InputDecoration(labelText: tr('Contact'))),
          TextField(controller: platform, decoration: InputDecoration(labelText: tr('Platform'))),
        ]),
        Fold(
          title: tr('Cost'),
          hint: tr('optional'),
          open: cost.text.isNotEmpty || billed.text.isNotEmpty || owner.isNotEmpty || placed.text.isNotEmpty || due.text.isNotEmpty || renewal.text.isNotEmpty || notes.text.isNotEmpty,
          children: [
            Row(children: [
              Expanded(child: TextField(controller: billed, decoration: InputDecoration(labelText: tr('Billed'), hintText: '1 131 €', helperText: tr('What you were billed')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: cost, decoration: InputDecoration(labelText: tr('Real cost'), hintText: '870 €', helperText: ' '))),
            ]),
            DropdownButtonFormField<String>(
              initialValue: owner,
              decoration: InputDecoration(labelText: tr('Owner')),
              items: [const DropdownMenuItem(value: '', child: Text('—')), for (final n in owners) DropdownMenuItem(value: n, child: Text(n))],
              onChanged: (v) => owner = v ?? '',
            ),
            _date(placed, 'Date placed'),
            _date(due, 'Due date'),
            _date(renewal, 'Renewal date'),
            TextField(controller: notes, minLines: 2, maxLines: 6, decoration: InputDecoration(labelText: tr('Notes'))),
          ],
        ),
        FormError(saveError),
      ]),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(children: [
              Expanded(child: FilledButton(onPressed: busy ? null : _save, child: Text(tr('Save')))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(context), child: Text(tr('Cancel')))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Puts prospects back on the server after an Undo (comp-gaps.js prospectRestored).
Future<void> restoreProspects(WidgetRef ref, List<Prospect> list) async {
  for (final back in list) {
    try {
      if (back.sourceKind == 'csv') {
        await Api.instance.post('prospects', {
          'site_id': back.siteId, 'file': back.file.isEmpty ? null : back.file, 'authority_label': back.authorityLabel,
          'rows': [{'url': back.url, 'authority': back.authority, 'page_authority': back.pageAuthority, 'rating': back.rating, 'spam_score': back.spam, 'owner': back.owner.isEmpty ? null : back.owner, 'stage': back.stage}],
        });
      } else {
        final Object? a = await Api.instance.post('link-gaps/add', {'site_id': back.siteId, 'domains': [back.domain]});
        if (a.map['added'].list.contains(back.domain) && (back.stage != 'new' || back.owner.isNotEmpty || back.rating != null)) {
          final Object? rows = await Api.instance.get('prospects', query: {'site_id': back.siteId});
          final row = rows.map['prospects'].list.where((r) => r.map['domain'] == back.domain).firstOrNull;
          if (row != null) await Api.instance.patch('prospects/${row.map['id']}', {'stage': back.stage, 'owner': back.owner, 'rating': back.rating});
        }
      }
    } on ApiError catch (_) {/* the list shows what's really there after the reload */}
  }
  ref.invalidate(apiGet(prospectsReq));
}
