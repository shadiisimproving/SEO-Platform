import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/words.dart';
import '../../widgets/common.dart';
import 'common.dart';
import 'health_test.dart';
import 'links_checker.dart';
import 'site_audit.dart';
import 'uptime.dart';

/// Pages → Site health: Health test, Links checker, Uptime, Site audit (mockup.js healthPage), one part at a time.
class SiteHealthScreen extends ConsumerStatefulWidget {
  const SiteHealthScreen({super.key});
  @override
  ConsumerState<SiteHealthScreen> createState() => _SiteHealthScreenState();
}

class _SiteHealthScreenState extends ConsumerState<SiteHealthScreen> {
  String _part = 'test';
  int _round = 0; // pull-to-refresh draws the part again, which asks the server again

  @override
  Widget build(BuildContext context) {
    final key = ValueKey('$_part$_round');
    return RefreshIndicator(
      onRefresh: () async => setState(() => _round++),
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        SubTabs(
          tabs: [ChipItem('test', tr('Health test')), ChipItem('links', tr('Links checker')), ChipItem('uptime', tr('Uptime')), ChipItem('audit', tr('Site audit'))],
          selected: _part,
          onSelect: (v) => setState(() => _part = v),
        ),
        switch (_part) {
          'links' => LinksCheckerView(key: key),
          'uptime' => UptimeView(key: key),
          'audit' => SiteAuditView(key: key),
          _ => HealthTestView(key: key),
        },
      ]),
    );
  }
}
