import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import 'ai_common.dart';

/// What AI search reads, and the web's rules for it (design/mockups/ai-search-view.js, ocean-ai-work.js, ga4-words.js), in Dart.

/// GET /api/metrics/ai for the chosen site and period (Google Analytics days: UI.range.days()).
Req aiReq(WidgetRef ref) => Req('metrics/ai', {...ref.watch(periodProvider).days(ref.watch(lastDayProvider)), ...siteQ(ref)});

/// GET /api/search/ai-report (Google's AI report, uploaded from Search Console).
Req reportReq(WidgetRef ref) => Req('search/ai-report', siteQ(ref));

const notOn = ['not_connected', 'not_used', 'no_sites'];

/// "Leads" → "Key events" while no lead events are picked (GA4W.word).
String leadWord(String english, Map<String, Object?> d) {
  const keyEvents = {
    'Leads': 'Key events', 'leads': 'key events', 'Lead rate': 'Key event rate, at most', 'No leads in this period': 'No key events in this period',
  };
  const mixed = {'Lead rate': 'Lead rate, at most', 'Leads': 'Leads and key events', 'leads': 'leads and key events', 'No leads in this period': 'No leads or key events in this period'};
  final kind = d['lead_kind'] ?? d['kind'];
  if (kind == 'mixed') return mixed[english] ?? english;
  if (kind == 'key_events') return keyEvents[english] ?? english;
  return english;
}

bool keyEventsKind(Map<String, Object?> d) => (d['lead_kind'] ?? d['kind']) == 'key_events';

/// One source's state (ga4, clarity_live, clarity_download, serp).
Map<String, Object?> stateOf(Map<String, Object?> d, String id) {
  for (final s in d['source_states'].list) {
    if (s.map['id'] == id) return s.map;
  }
  return {'id': id, 'state': 'no_sites', 'sites': const []};
}

/// Connected but nothing read yet: its zeros aren't real zeros.
bool notReady(Map<String, Object?> src) {
  final st = src['state'];
  if (st == 'waiting') return true;
  if (st == 'reading' || st == 'retrying') {
    return !src['sites'].list.any((x) => x.map['through'] != null || x.map['last_ok_at'] != null);
  }
  return false;
}

const _srcNames = {'ga4': 'Google Analytics', 'clarity_live': 'Clarity live', 'clarity_download': 'Clarity download'};
String srcName(Map<String, Object?> src) => src['id'] == 'serp' ? '${src['name'] ?? 'SerpApi'}' : tr(_srcNames[src['id']] ?? '${src['id']}');

/// Which connection page fixes a source.
const connectFor = {'ga4': 'google', 'clarity_live': 'clarity', 'clarity_download': 'clarity', 'serp': 'serpapi'};

Map<String, Object?> _worst(Map<String, Object?> src) {
  final sites = src['sites'].list.map((e) => e.map).toList();
  return sites.firstWhere((s) => s['state'] == src['state'], orElse: () => sites.isEmpty ? <String, Object?>{} : sites.first);
}

/// The words of a source's chip, the web's chipWords().
String chipWords(Map<String, Object?> src, {bool short = false, bool bare = false}) {
  final s = _worst(src);
  final name = srcName(src);
  final sites = src['sites'].list.map((e) => e.map).toList();
  final st = src['state'];
  final many = sites.length > 1 && sites.any((x) => x['state'] != st);
  final of = many ? ' · ${trf('{n} of {m} sites', {'n': sites.where((x) => x['state'] == st).length, 'm': sites.length})}' : '';
  String w;
  if (st == 'not_connected') {
    w = tr('not connected');
  } else if (st == 'not_used') {
    w = tr('not used');
  } else if (st == 'not_set_up') {
    w = src['id'] == 'serp' ? tr('no keywords checked') : tr('nothing uploaded');
  } else if (st == 'waiting') {
    w = tr('waiting for data');
  } else if (st == 'retrying') {
    w = tr('retrying');
  } else if (st == 'reading') {
    w = tr('reading…');
  } else if (st == 'failing') {
    w = short ? '${tr('not updating')} · ${tr('last good')} ${shortDayOf(s['last_ok_at'])}' : '${tr('stopped working')}$of · ${tr('last good')} ${shortDayOf(s['last_ok_at'])} · ${tr('tried')} ${stampOf(s['last_attempt_at'])}';
  } else if (src['id'] == 'ga4') {
    w = st == 'old' ? '${trf('{n} days behind', {'n': s['behind_days']})}$of' : '${tr('through')} ${shortDayOf(s['through'])}';
  } else if (src['id'] == 'clarity_live') {
    w = st == 'old' ? '${tr('read')} ${stampOf(s['last_ok_at'])} · ${trf('data lost in {n} h', {'n': s['lost_in_hours']})}$of' : '${tr('read')} ${stampOf(s['last_ok_at'])}';
  } else if (src['id'] == 'clarity_download') {
    w = '${shortDayOf(s['period_start'])} – ${shortDayOf(s['period_end'])} · ${st == 'old' ? tr('old') : '${tr('uploaded')} ${shortDayOf(s['uploaded_at'])}'}$of';
  } else if (src['id'] == 'serp') {
    w = '${tr('checked')} ${shortDayOf(src['checked_at'])}${st == 'old' ? ' · ${tr('old')}' : ''}';
  } else {
    return name;
  }
  return bare ? w : '$name · $w';
}

Tone chipTone(Object? state) => switch (state) {
      'ok' => Tone.good,
      'old' => Tone.warn,
      'failing' => Tone.crit,
      'retrying' || 'reading' || 'waiting' => Tone.info,
      _ => Tone.sec,
    };

/// The sources chip under the answer: all well in one phrase, or what needs the owner.
(String word, Tone tone) headSources(Map<String, Object?> d) {
  final all = d['source_states'].list.map((e) => e.map).toList();
  final bad = all.where((s) => s['state'] == 'failing' || s['state'] == 'old').toList();
  final used = all.where((s) => s['state'] == 'ok').length;
  final waiting = all.where(notReady).toList();
  if (bad.isEmpty && waiting.isNotEmpty) {
    return (waiting.length == 1 ? chipWords(waiting.first, short: true) : trf('{n} sources waiting for data', {'n': waiting.length}), Tone.info);
  }
  if (bad.isEmpty) return (used == 1 ? tr('Source up to date') : trf('{n} sources up to date', {'n': used}), Tone.good);
  final one = bad.length == 1 ? bad.first : null;
  final word = one == null ? trf('{n} sources need you', {'n': bad.length}) : one['state'] == 'failing' ? '${srcName(one)} ${tr('stopped working')}' : chipWords(one, short: true);
  return (word, bad.any((s) => s['state'] == 'failing') ? Tone.crit : Tone.warn);
}

/// Weeks of this period beside the same week of the period before (ocean-ai-work.js pairWeeks).
List<({String start, String end, num? now, num? was, num mark, int days})> pairWeeks(List<Object?> weeks, String from) {
  final now = weeks.map((e) => e.map).where((w) => '${w['start']}'.compareTo(from) >= 0).toList();
  final before = weeks.map((e) => e.map).where((w) => '${w['start']}'.compareTo(from) < 0).toList();
  final lead = before.length - now.length;
  return [
    for (var i = 0; i < now.length; i++)
      (
        start: '${now[i]['start']}',
        end: '${now[i]['end']}',
        now: now[i]['sessions'].number,
        was: (i + lead >= 0 && i + lead < before.length) ? before[i + lead]['sessions'].number : null,
        mark: (now[i]['leads'].number ?? 0) > 0 ? now[i]['leads'].number! : 0,
        days: now[i]['days'].integer ?? 0,
      ),
  ];
}

/// The answer's first line (the web's answer()).
String answerLine(Map<String, Object?> d) {
  final ga4 = stateOf(d, 'ga4');
  if (notOn.contains(ga4['state'])) return tr('Connect Google Analytics to see AI visits and leads.');
  if (notReady(ga4)) return '${tr('Connected. Waiting for data')}.';
  final sessions = d['sessions'].number ?? 0;
  if (sessions == 0) return tr('No AI visits in this period.');
  final top = d['sources'].list.isEmpty ? null : d['sources'].list.first.map['source'];
  final ch = d['change'].number;
  final unit = Words.lang == 'fr' ? '\u00a0%' : '%';
  final change = ch == null ? '' : ' (${ch > 0 ? '+' : ch < 0 ? '−' : '±'}${ch.abs().round()}$unit)';
  final v = plural(sessions, '{n} visit', '{n} visits');
  final said = d['key_events_set_up'] == true
      ? trf('AI assistants sent {v}{c} and {l}, most from', {'v': v, 'c': change, 'l': keyEventsKind(d) ? plural(d['leads'].number, '{n} key event', '{n} key events') : plural(d['leads'].number, '{n} lead', '{n} leads')})
      : trf('AI assistants sent {v}{c}, most from', {'v': v, 'c': change});
  return top == null ? '$said.' : '$said $top.';
}

/// The answer's second line: Copilot, else AI Overviews.
String? secondLine(Map<String, Object?> d) {
  final c = d['copilot'].map;
  final cit = c['citations'].number;
  if (cit != null) {
    final share = c['share'].number;
    final n = plural(cit, '{n} time', '{n} times');
    if (share != null) {
      return trf(share < 50 ? 'Copilot cited you {n}, but others win most of its answers ({s} share).' : 'Copilot cited you {n}, with a {s} share of its answers.', {'n': n, 's': shareOf(share)});
    }
    return trf('Copilot cited your sites {n}.', {'n': n});
  }
  final o = d['ai_overviews'].map;
  if ((o['with_overview'].number ?? 0) > 0) return aioSaid(o);
  return null;
}

String aioSaid(Map<String, Object?> o) {
  final tools = o['tools'].list.map((e) => '$e').toList();
  final v = {'o': o['with_overview'], 'c': o['captured'], 'm': o['cited_me'], 'tool': tools.join(', ')};
  return tools.isNotEmpty
      ? trf("AI Overviews on {o} of {c} keywords checked with {tool}; you're cited in {m}.", v)
      : trf("AI Overviews on {o} of {c} keywords checked; you're cited in {m}.", v);
}

/// The donut's colour slots: an assistant keeps its colour whatever its rank (ai-search-view.js donutParts).
const knownSlot = {'chatgpt.com': 0, 'gemini.google.com': 1, 'perplexity.ai': 2, 'claude.ai': 3, 'copilot.microsoft.com': 4};
