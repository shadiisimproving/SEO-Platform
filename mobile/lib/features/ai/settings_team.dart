import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'ai_common.dart';

/// Settings → Team (settings-live.js teamTab, accessFields, showPassword): who can sign in, and what each one opens.

final teamReq = Req('team');

/// The sections, grouped as the menu reads (settings-live.js SECTIONS; keys are seo/accounts/access.py's).
const sections = [
  ('today', 'Today', '', 'Also shows each site\'s visits and leads totals.'),
  ('channels', 'Channels', 'Traffic', ''), ('conversions', 'Leads', 'Traffic', ''),
  ('overview', 'Overview', 'Search', ''), ('insights', 'Insights', 'Search', ''),
  ('keywords', 'Positions', 'Keywords', ''),
  ('pages', 'Pages', 'Pages', ''), ('content', 'Content', 'Pages', ''), ('map', 'Site map', 'Pages', ''), ('health', 'Site health', 'Pages', ''),
  ('competitors', 'Competitors', 'Competitors', 'Also opens Check any keyword and AI Overview watch (Keywords) and Link gaps (Links).'),
  ('backlinks', 'Backlinks', 'Links', ''),
  ('ai', 'AI search', 'AI search', ''),
  ('tasks', 'Tasks', 'Work', ''), ('notes', 'Notes', 'Work', ''), ('resources', 'Resources', 'Work', ''), ('social', 'Social', 'Work', ''),
];

/// "3 sections · all sites · no credits", as the web's accessSummary.
String accessSummary(Map<String, Object?> u, List<Site> own, {bool limited = false, bool everySite = false}) {
  if (u['role'] == 'admin') return tr('Admin');
  final a = u['access'].map;
  if (u['access'] == null) return tr('Full access');
  final s = a['sections'].map.length;
  final ids = a['sites'].list.map((e) => e.integer).toList();
  final n = limited ? ids.length : ids.where((id) => own.any((x) => x.id == id)).length;
  final all = limited ? everySite : own.isNotEmpty && own.every((x) => ids.contains(x.id));
  return [
    '$s ${tr(s == 1 ? 'section' : 'sections')}',
    all ? tr('all sites') : '$n ${tr(n == 1 ? 'site' : 'sites')}',
    tr(a['spend'] == true ? 'can spend credits' : 'no credits'),
  ].join(' · ');
}

/// The temporary password, shown once, with Copy.
Future<void> showTempPassword(BuildContext context, String name, String password) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Temporary password')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(name, style: TextStyle(color: C.of(ctx).text2)),
          const SizedBox(height: 10),
          NoteLine(tr('Shown once. Copy it and hand it over in person or privately. They change it at first login.'), tone: Tone.warn, padding: EdgeInsets.zero),
          const SizedBox(height: 8),
          CopyRow(password, big: true),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(doneWord()))],
      ),
    );

class TeamTab extends ConsumerWidget {
  const TeamTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final me = ref.watch(bootProvider)?.user.id;
    final own = ref.watch(bootProvider)?.sites ?? const <Site>[];
    return RefreshIndicator(
      onRefresh: () => reload(ref, teamReq),
      child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 28), children: [
        Loaded(teamReq, data: (raw) {
          final t = raw.map;
          if (t['users'] == null) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              GrowingList<Object?>(items: t['names'].list, row: (ctx, n, _) => RowTile(title: Text('$n'))),
              NoteLine(tr('Only an admin can add or change accounts.')),
            ]);
          }
          final users = t['users'].list.map((e) => e.map).toList();
          final owner = t['owner_id'].integer;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Team'), trailing: Padding(padding: const EdgeInsets.only(right: 10), child: FilledButton.icon(onPressed: () => context.push('/settings/team/new'), icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Add a person'))))), // 16 from the edge
            const SizedBox(height: 6),
            GrowingList<Map<String, Object?>>(
              items: users,
              row: (ctx, u, _) {
                final locked = u['id'] == owner && me != owner;
                final status = u['disabled'] == true
                    ? StatusPill(tr('Disabled'))
                    : u['locked'] == true
                        ? StatusPill(tr('Locked for now'), tone: Tone.warn)
                        : u['must_change_password'] == true
                            ? StatusPill(tr('Waiting for first login'))
                            : StatusPill(tr('Active'), tone: Tone.good);
                return RowTile(
                  title: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('${u['name']}'),
                    if (u['id'] == owner) StatusPill(tr('Owner'), tone: Tone.info, icon: LucideIcons.crown),
                    if (u['id'] == me) Who(tr('You'), you: true),
                  ]),
                  sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${u['email']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
                    const SizedBox(height: 3),
                    Text(accessSummary(u, own), style: TextStyle(color: u['access'] != null && u['role'] != 'admin' ? c.blueText : c.text2)),
                    if (locked) Text(tr('Only the owner changes this account'), style: TextStyle(color: c.muted, fontSize: 12)),
                  ]),
                  trailing: status,
                  onTap: locked ? null : () => ctx.push('/settings/team/${u['id']}'),
                );
              },
            ),
          ]);
        }),
      ]),
    );
  }
}

/// Add a person, or one person's access (role, websites, each section No access / View / Edit, can spend credits), with
/// Reset password and Disable for an existing account.
class PersonPage extends ConsumerStatefulWidget {
  const PersonPage({super.key, this.userId});
  final int? userId;
  @override
  ConsumerState<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends ConsumerState<PersonPage> {
  final name = TextEditingController(), email = TextEditingController();
  String role = 'full';
  final sitesPicked = <int>{};
  final levels = <String, String>{};
  bool spend = false, filled = false, busy = false;
  String error = '';
  // Which field the server's refusal is about ('name' / 'email'), so it shows under that field, not at the page's end.
  String errorField = '';
  bool nameTouched = false, emailTouched = false;
  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$'), _userRe = RegExp(r'^[a-z0-9][a-z0-9._-]{2,59}$');
  // The username's check shows once the person leaves the field (not on the first letter typed).
  final FocusNode emailFocus = FocusNode();
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    emailFocus.addListener(() {
      if (!emailFocus.hasFocus && email.text.isNotEmpty && mounted) setState(() => emailTouched = true);
    });
  }

  @override
  void dispose() {
    emailFocus.dispose();
    scroll.dispose();
    name.dispose();
    email.dispose();
    super.dispose();
  }

  /// The same checks as the server (seo/accounts/service.py _name, _email), in its words.
  String nameWhy() => name.text.trim().isEmpty ? 'Enter a name.' : '';
  String emailWhy() {
    final e = email.text.trim().toLowerCase();
    return (_emailRe.hasMatch(e) || _userRe.hasMatch(e)) && e.length <= 190 ? '' : 'Enter a username of at least 3 letters or numbers, or an email address.';
  }

  void fill(Map<String, Object?>? u, List<Site> own) {
    if (filled) return;
    filled = true;
    if (u == null) {
      if (own.length == 1) sitesPicked.add(own.first.id);
      return;
    }
    role = u['role'] == 'admin' ? 'admin' : u['access'] == null ? 'full' : 'chosen';
    final a = u['access'].map;
    sitesPicked.addAll(a['sites'].list.map((e) => e.integer).whereType<int>());
    a['sections'].map.forEach((k, v) => levels[k] = '$v');
    spend = a['spend'] == true;
  }

  String why() {
    if (widget.userId == null) {
      final w = nameWhy().isNotEmpty ? nameWhy() : emailWhy();
      if (w.isNotEmpty) return w;
    }
    if (role != 'chosen') return '';
    final noSite = sitesPicked.isEmpty, noSection = !levels.values.any((v) => v == 'view' || v == 'edit');
    return noSite && noSection ? 'Pick at least one website and one section.' : noSite ? 'Pick at least one website.' : noSection ? 'Pick at least one section.' : '';
  }

  Map<String, Object?> body() => role == 'admin'
      ? {'role': 'admin'}
      : {
          'role': 'member',
          'access': role == 'full'
              ? null
              : {
                  'sites': sitesPicked.toList(),
                  'sections': {for (final e in levels.entries) if (e.value == 'view' || e.value == 'edit') e.key: e.value},
                  'spend': spend,
                },
        };

  Future<void> save() async {
    setState(() {
      busy = true;
      error = '';
      errorField = '';
    });
    try {
      if (widget.userId != null) {
        await Api.instance.patch('team/${widget.userId}', body());
        await reload(ref, teamReq);
        if (mounted) {
          toast(context, tr('Access saved'));
          leave(context);
        }
      } else {
        final made = asMap(await Api.instance.post('team', {'name': name.text, 'email': email.text, ...body()}));
        await reload(ref, teamReq);
        if (!mounted) return;
        await showTempPassword(context, '${made['user'].map['name']}', '${made['temporary_password']}');
        if (mounted) leave(context);
      }
    } on ApiError catch (e) {
      final m = e.message;
      setState(() {
        error = tr(m);
        errorField = m.toLowerCase().contains('name') && !m.contains('username') ? 'name' : (m.contains('username') || m.contains('account with')) ? 'email' : '';
      });
      // A refusal about the name or username: back up to that field, which now says what's wrong.
      if (errorField.isNotEmpty && scroll.hasClients) scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(bootProvider)?.sites ?? const <Site>[];
    if (widget.userId == null) {
      fill(null, own);
      return _page(context, null, own);
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('Access'))),
      body: SizedBox(width: double.infinity, child: Loaded(teamReq, data: (raw) {
        final u = raw.map['users'].list.map((e) => e.map).where((x) => x['id'] == widget.userId).firstOrNull;
        if (u == null) return Empty(tr("That account doesn't exist."));
        fill(u, own);
        return _form(context, u, own);
      })),
      bottomNavigationBar: _bottom(context),
    );
  }

  Widget _page(BuildContext context, Map<String, Object?>? u, List<Site> own) => Scaffold(
        appBar: AppBar(title: Text(tr('Add a person'))),
        body: _form(context, u, own),
        bottomNavigationBar: _bottom(context),
      );

  Widget _bottom(BuildContext context) {
    final c = C.of(context);
    final w = why();
    return DecoratedBox(
      decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // What's missing, or the server's refusal, sits right above Add: never hidden at the end of a long form.
            if (error.isNotEmpty)
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Semantics(liveRegion: true, child: Text(error, style: TextStyle(color: c.down, fontSize: 12.5))))
            else if (w.isNotEmpty)
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Semantics(liveRegion: true, child: Text(tr(w), style: TextStyle(color: c.text2, fontSize: 12.5)))),
            FilledButton(onPressed: busy || w.isNotEmpty ? null : save, child: Text(tr(busy ? (widget.userId == null ? 'Adding…' : 'Saving…') : widget.userId == null ? 'Add' : 'Save'))),
          ]),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, Map<String, Object?>? u, List<Site> own) {
    final c = C.of(context);
    var group = '-';
    final rows = <Widget>[];
    for (final (key, label, g, note) in sections) {
      if (g != group) {
        group = g;
        if (g.isNotEmpty) rows.add(Padding(padding: const EdgeInsets.only(top: 14, bottom: 4), child: Text(tr(g), style: TextStyle(fontWeight: FontWeight.w700, color: c.text2, fontSize: 13))));
      }
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr(label), style: const TextStyle(fontWeight: FontWeight.w600)),
          if (note.isNotEmpty) Text(tr(note), style: TextStyle(color: c.muted, fontSize: 12)),
          const SizedBox(height: 4),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [ButtonSegment(value: 'none', label: Text(tr('No access'))), ButtonSegment(value: 'view', label: Text(tr('View'))), ButtonSegment(value: 'edit', label: Text(tr('Edit')))],
            selected: {levels[key] ?? 'none'},
            onSelectionChanged: (v) => setState(() => levels[key] = v.first),
          ),
        ]),
      ));
    }
    return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      if (u == null) ...[
        Text(tr('They get a temporary password, and choose their own at first login.'), style: TextStyle(color: c.text2)),
        const SizedBox(height: 14),
        LabeledField(
          label: tr('Name'),
          child: TextField(
            controller: name,
            autofocus: true,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {
              nameTouched = true;
              if (errorField == 'name') error = errorField = '';
            }),
            decoration: InputDecoration(errorText: errorField == 'name' ? error : nameTouched && nameWhy().isNotEmpty ? tr(nameWhy()) : null),
          ),
        ),
        LabeledField(
          label: tr('Username or email'),
          child: TextField(
            controller: email,
            focusNode: emailFocus,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            textCapitalization: TextCapitalization.none,
            onChanged: (_) => setState(() {
              if (errorField == 'email') error = errorField = '';
            }),
            decoration: InputDecoration(errorMaxLines: 3, errorText: errorField == 'email' ? error : emailTouched && emailWhy().isNotEmpty ? tr(emailWhy()) : null),
          ),
        ),
      ] else ...[
        Text('${u['name']}', style: Theme.of(context).textTheme.headlineSmall),
        Text('${u['email']}', style: TextStyle(color: c.text2, fontFamily: 'monospace')),
        const SizedBox(height: 12),
      ],
      Text(tr('Role'), style: const TextStyle(fontWeight: FontWeight.w700)),
      RadioGroup<String>(
        groupValue: role,
        onChanged: (v) => setState(() => role = v ?? 'full'),
        child: Column(children: [
          RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'admin', title: Text(tr('Admin')), subtitle: Text(tr('Everything, including Settings and the team.'))),
          RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'full', title: Text(tr('Member: full access')), subtitle: Text(tr('Every website and section.'))),
          RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'chosen', title: Text(tr('Member: chosen access')), subtitle: Text(tr('Only the websites and sections you pick.'))),
        ]),
      ),
      if (role == 'chosen') ...[
        const Divider(height: 24),
        Text(tr('Websites'), style: const TextStyle(fontWeight: FontWeight.w700)),
        if (own.isEmpty) NoteLine(tr('Add one of your websites first, in the Sites tab.'), padding: EdgeInsets.zero),
        for (final s in own)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: sitesPicked.contains(s.id),
            onChanged: (v) => setState(() => v == true ? sitesPicked.add(s.id) : sitesPicked.remove(s.id)),
            title: Row(children: [DomainLogo(s.host, size: 18, them: false), const SizedBox(width: 8), Flexible(child: Text(s.host, textDirection: TextDirection.ltr))]),
          ),
        const Divider(height: 24),
        Text(tr('Sections'), style: const TextStyle(fontWeight: FontWeight.w700)),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(tr('Set every section to'), style: TextStyle(color: c.text2, fontSize: 13)),
          for (final (v, w) in [('view', 'View'), ('edit', 'Edit'), ('none', 'No access')])
            TextButton(onPressed: () => setState(() => [for (final s in sections) levels[s.$1] = v]), child: Text(tr(w))),
        ]),
        ...rows,
        const Divider(height: 24),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: spend,
          onChanged: (v) => setState(() => spend = v == true),
          title: Text(tr('Can spend credits')),
          subtitle: Text(tr('Paid searches, Firecrawl, AI answers and Moz.')),
        ),
        NoteLine(tr("A person without every website can't change things all sites share (link gaps, mediators, competitor page reads)."), padding: const EdgeInsets.only(top: 4)),
      ],
      if (u != null) NoteLine(tr('Taking access away signs them out everywhere.'), padding: const EdgeInsets.only(top: 8)),
      if (u != null) ...[
        const Divider(height: 28),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            icon: const Icon(LucideIcons.keyRound, size: 16),
            label: Text(tr('Reset password')),
            onPressed: () async {
              final ok = await confirmAction(context, title: tr("Reset this person's password? They'll be signed out."), detail: '${u['name']}', confirm: tr('Reset password'));
              if (!ok || !context.mounted) return;
              try {
                final a = asMap(await Api.instance.post('team/${u['id']}/reset', {}));
                await reload(ref, teamReq);
                if (context.mounted) await showTempPassword(context, '${u['name']}', '${a['temporary_password']}');
              } on ApiError catch (e) {
                if (context.mounted) toast(context, tr(e.message));
              }
            },
          ),
          OutlinedButton(
            onPressed: () async {
              final ok = await act(context, () => Api.instance.patch('team/${u['id']}', {'disabled': u['disabled'] != true}));
              if (ok) await reload(ref, teamReq);
            },
            child: Text(tr(u['disabled'] == true ? 'Enable' : 'Disable')),
          ),
        ]),
      ],
    ]);
  }
}
