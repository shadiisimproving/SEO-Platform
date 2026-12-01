import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../widgets/common.dart';
import 'today_words.dart';

/// "Refresh data", the web's screens-live.js: `POST sites/<id>/collect` for the site picked (or every site), then follow the
/// reads with GET collect-jobs?ids= until they are over, and draw again.
class ReadingState {
  const ReadingState(this.done, this.total);
  final int done, total;
}

final readingProvider = NotifierProvider<_Reading, ReadingState?>(_Reading.new);

class _Reading extends Notifier<ReadingState?> {
  @override
  ReadingState? build() => null;
  void set(ReadingState? s) => state = s;
}

const _sourceNames = {'gsc': 'Search Console', 'ga4': 'Google Analytics', 'bing': 'Bing Webmaster', 'yandex': 'Yandex Webmaster', 'clarity': 'Microsoft Clarity', 'pagespeed': 'PageSpeed Insights'};
const _pagesNote = 'Your pages are being read too, 3 seconds apart.';
const _ddgNote = 'DuckDuckGo positions are being checked too, on free searches. They show on Keywords when it finishes.';
const _over = {'done', 'dead', 'waiting'};

Future<void> refreshData(BuildContext context, WidgetRef ref, {required Future<void> Function() redraw}) async {
  if (ref.read(readingProvider) != null) return;
  final site = ref.read(siteProvider);
  final ids = site != null ? [site] : [for (final s in ref.read(bootProvider)?.sites ?? const []) s.id];
  final reading = ref.read(readingProvider.notifier);
  void say(String words, {String? action, VoidCallback? onAction}) {
    if (context.mounted) toast(context, words, action: action, onAction: onAction);
  }

  reading.set(const ReadingState(0, 0));
  try {
    final answers = await Future.wait(ids.map((id) => Api.instance.post('sites/$id/collect', {})));
    final entries = [for (final a in answers) ...asList(asMap(a)['jobs']).map(asMap)];
    final jobIds = {for (final e in entries) if (asInt(e['job_id']) != null) asInt(e['job_id'])!}.toList();
    final clarityLater = entries.any((e) => e['skipped'] == 'clarity_daily');
    final pagesNote = (answers.any((a) => asMap(a)['pages'] == true) ? ' ${tr(_pagesNote)}' : '') + (answers.any((a) => asMap(a)['rankings'] == true) ? ' ${tr(_ddgNote)}' : '');
    final laterNote = (clarityLater ? ' ${tr('Clarity already read today. Next read after midnight UTC.')}' : '') + pagesNote;
    if (jobIds.isEmpty) {
      say(pagesNote.isNotEmpty ? laterNote.trim() : tr("Nothing to read: connect a data source, or it's already running.") + laterNote);
      return;
    }
    say(tr('Reading the latest data…') + pagesNote);
    reading.set(ReadingState(0, jobIds.length));
    var states = <Map<String, dynamic>>[];
    var finished = false;
    try {
      await for (final answer in poll('collect-jobs',
          query: {'ids': jobIds.join(',')},
          first: const Duration(seconds: 3),
          slowest: const Duration(seconds: 6),
          most: const Duration(minutes: 3),
          done: (a) => asList(a['jobs']).every((s) => _over.contains(asMap(s)['status'])))) {
        states = [for (final s in asList(answer['jobs'])) asMap(s)];
        final open = states.where((s) => !_over.contains(s['status'])).length;
        reading.set(ReadingState(jobIds.length - open, jobIds.length));
        finished = open == 0;
      }
    } on ApiError {
      finished = false;
    }
    await redraw();
    if (!finished) {
      say(tr('Still reading in the background. Press Refresh data again in a few minutes.') + laterNote);
      return;
    }
    final failed = states.where((s) => s['error'] != null).toList();
    if (failed.isNotEmpty) {
      final why = {for (final s in failed) '${tr(_sourceNames[s['source']] ?? '${s['source']}')}: ${tr('${s['error']}')}'};
      say('${trf('{ok} of {total} read.', {'ok': jobIds.length - failed.length, 'total': jobIds.length})} ${why.join(' ')}$laterNote');
      return;
    }
    final read = {for (final e in entries) if (e['job_id'] != null) tr(_sourceNames[e['source']] ?? '${e['source']}')};
    say((read.isNotEmpty ? trf('Updated: {names}.', {'names': read.join(', ')}) : tr('Up to date.')) + laterNote);
  } on ApiError catch (e) {
    say(e.message);
  } finally {
    reading.set(null);
  }
}

/// The button: "Refresh data", then "Reading 1 of 3…" while the reads run.
class RefreshDataButton extends ConsumerWidget {
  const RefreshDataButton({super.key, required this.redraw, this.main = false});
  final Future<void> Function() redraw;
  final bool main;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(readingProvider);
    final words = r == null ? tr('Refresh data') : (r.total == 0 ? tr('Starting…') : trf('Reading {done} of {total}…', {'done': r.done, 'total': r.total}));
    final icon = r == null ? const Icon(LucideIcons.refreshCw, size: 16) : const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2));
    final onTap = r == null ? () => refreshData(context, ref, redraw: redraw) : null;
    return main
        ? FilledButton.icon(onPressed: onTap, icon: icon, label: Text(words))
        : OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: onTap, icon: icon, label: Text(words));
  }
}
