import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/state.dart';
import '../../features/auth/change_password_screen.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/sheets.dart';
import '../../widgets/lists.dart';
import 'settings_team.dart';

/// My account (settings-live.js accountPage): name, email, what this person can open, change password, sign out everywhere.
/// "My notifications" comes later, with push notifications.
class AccountTab extends ConsumerWidget {
  const AccountTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final boot = ref.watch(bootProvider);
    final u = boot?.user;
    final access = ref.watch(accessProvider);
    return ListView(padding: const EdgeInsets.only(top: 12, bottom: 28), children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('My account')),
          FactRow(tr('Name'), Text(u?.name ?? '')),
          FactRow(tr('Username or email'), Text(u?.email ?? '', style: const TextStyle(fontFamily: 'monospace'), textDirection: TextDirection.ltr)),
          if (u?.access != null || u?.isAdmin == true)
            FactRow(tr('Access'), Text(accessSummary(u!.raw, boot!.sites, limited: access.limited, everySite: boot.everySite))),
          const SizedBox(height: 6),
        ]),
      ),
      if (access.limited)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('What you can open')),
            GrowingList<(String, String, String, String)>(
              items: [for (final s in sections) if (access.can(s.$1)) s],
              row: (ctx, s, _) => RowTile(
                title: Text(tr(s.$2)),
                sub: s.$3.isEmpty || s.$3 == s.$2 ? null : Text(tr(s.$3)),
                trailing: Text(tr(access.canEdit(s.$1) ? 'Edit' : 'View'), style: TextStyle(color: c.text2, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ),
      Panel(
        child: Column(children: [
          ListTile(
            leading: const Icon(LucideIcons.keyRound),
            title: Text(tr('Change password')),
            subtitle: Text(tr('At least 10 characters. Your other sessions are signed out.')),
            trailing: Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen(forced: false))),
          ),
          const Divider(),
          ListTile(
            leading: Icon(LucideIcons.logOut, color: c.down),
            title: Text(tr('Sign out everywhere'), style: TextStyle(color: c.down, fontWeight: FontWeight.w600)),
            subtitle: Text(tr('Signs you out on every device')),
            onTap: () async {
              final ok = await confirmAction(context, title: tr('Sign out everywhere?'), detail: tr('This ends your sessions on every phone and computer.'), confirm: tr('Sign out'), danger: true);
              if (ok) await ref.read(sessionProvider.notifier).signOut();
            },
          ),
        ]),
      ),
    ]);
  }
}
