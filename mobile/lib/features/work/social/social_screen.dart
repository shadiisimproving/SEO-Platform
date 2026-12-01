import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import 'social_guide.dart';
import 'social_today.dart';
import 'social_transcripts.dart';

/// Social's own full pages: none, everything sits in the tab (sheets for the forms).
final List<RouteBase> socialRoutes = [];

/// Work → Social (design/mockups/social-view.js + social-transcripts.js): the morning's LinkedIn and X drafts, the
/// Writing guide Claude follows, and Video transcripts. Nothing is ever posted by the app: each draft opens the post or
/// the share box with the words ready, and the person presses Post.
class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});
  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen> {
  String _part = 'today';

  /// Social belongs to one website: the picked one, or the first of theirs when All sites is picked (as on the web).
  Site? _site() {
    final sites = ref.watch(bootProvider)?.sites ?? const <Site>[];
    final picked = ref.watch(siteProvider);
    for (final s in sites) {
      if (s.id == picked) return s;
    }
    if (sites.isEmpty) return null;
    final sorted = [...sites]..sort((a, b) => a.id.compareTo(b.id));
    return sorted.first;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final site = _site();
    if (site == null) {
      return ListView(children: [Empty(tr('Add a website first'), detail: tr('Social belongs to one of your websites.'), icon: LucideIcons.globe)]);
    }
    final parts = [('today', 'Today'), ('guide', 'Writing guide'), ('transcripts', 'Video transcripts')];
    final head = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Text(trf('LinkedIn and X for {host}', {'host': site.host}), style: TextStyle(fontSize: 12.5, color: c.muted)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: c.ink,
              selectedForegroundColor: c.onInk,
              foregroundColor: c.text,
              backgroundColor: c.card,
              side: BorderSide(color: c.line2),
              minimumSize: const Size(0, 44),
              textStyle: const TextStyle(fontFamily: font, fontSize: 12.5, fontWeight: FontWeight.w600),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            segments: [for (final p in parts) ButtonSegment(value: p.$1, label: Text(tr(p.$2), maxLines: 2, textAlign: TextAlign.center))],
            selected: {_part},
            onSelectionChanged: (s) => setState(() => _part = s.first),
          ),
        ),
      ),
    ]);
    final body = switch (_part) {
      'guide' => SocialGuide(key: ValueKey('guide-${site.id}'), site: site, head: head),
      'transcripts' => VideoTranscripts(key: ValueKey('vt-${site.id}'), site: site, head: head),
      _ => SocialToday(key: ValueKey('today-${site.id}'), site: site, head: head, onOpenGuide: () => setState(() => _part = 'guide')),
    };
    return body;
  }
}
