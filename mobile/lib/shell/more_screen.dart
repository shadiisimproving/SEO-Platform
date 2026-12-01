import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/server.dart';
import '../core/state.dart';
import '../features/auth/change_password_screen.dart';
import '../i18n/words.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'areas.dart';

/// More: the areas that don't fit the bottom bar, Settings, and the person's own choices (look, language, sign out).
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final user = ref.watch(bootProvider)?.user;
    final theme = ref.watch(themeProvider);
    final lang = ref.watch(langProvider);
    final shown = [for (final id in moreAreas) areaById(id)].where((a) => a.tabs.any((t) => access.can(t.section))).toList();

    Widget row(IconData icon, String label, VoidCallback onTap, {String? sub}) => ListTile(
          leading: Container(
            width: 36, height: 36,
            decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 19, color: c.text),
          ),
          title: Text(tr(label), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          subtitle: sub == null ? null : Text(sub, style: TextStyle(color: c.text2, fontSize: 12.5)),
          trailing: Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
          onTap: onTap,
        );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          const SizedBox(height: 8),
          PageTitle(tr('More')),
          Panel(
            child: Column(children: [
              for (final a in shown)
                row(a.icon, a.label, () => context.go('/more/${a.id}'),
                    sub: a.tabs.length < 2 ? null : a.tabs.where((t) => access.can(t.section)).map((t) => tr(t.label)).join(' · ')),
              row(LucideIcons.settings, 'Settings', () => context.go('/more/settings'), sub: access.canAdmin() ? tr('Connections, sites, team') : tr('My account')),
              row(LucideIcons.bellRing, 'Notifications on this phone', () => context.push('/settings/notifications'), sub: tr('What reaches this phone')),
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), child: Text(tr('Your choices'), style: Theme.of(context).textTheme.titleMedium)),
          Panel(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Look'), style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: ThemeMode.system, label: Text(tr('Automatic'))),
                    ButtonSegment(value: ThemeMode.light, label: Text(tr('Light'))),
                    ButtonSegment(value: ThemeMode.dark, label: Text(tr('Dark'))),
                  ],
                  selected: {theme},
                  onSelectionChanged: (s) => ref.read(themeProvider.notifier).set(s.first),
                ),
              ),
              const SizedBox(height: 16),
              Text(tr('Language'), style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'fr', label: Text('Français'))],
                  selected: {lang},
                  onSelectionChanged: (s) => ref.read(langProvider.notifier).set(s.first),
                ),
              ),
            ]),
          ),
          Panel(
            child: Column(children: [
              ListTile(
                leading: const Icon(LucideIcons.circleUser),
                title: Text(user?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(user?.email ?? '', style: TextStyle(color: c.text2)),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(LucideIcons.keyRound),
                title: Text(tr('Change password')),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen(forced: false))),
              ),
              const Divider(),
              ListTile(
                leading: Icon(LucideIcons.logOut, color: c.down),
                title: Text(tr('Sign out everywhere'), style: TextStyle(color: c.down, fontWeight: FontWeight.w600)),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(tr('Sign out everywhere?')),
                      content: Text(tr('This ends your sessions on every phone and computer.')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Sign out'))),
                      ],
                    ),
                  );
                  if (ok == true) await ref.read(sessionProvider.notifier).signOut();
                },
              ),
            ]),
          ),
          if (Server.canChange)
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text(trf('Connected to {host}', {'host': Server.host}), style: TextStyle(color: c.muted, fontSize: 12))),
        ]),
      ),
    );
  }
}
