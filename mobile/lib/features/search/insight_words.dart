import '../../core/format.dart';
import '../../core/load.dart';
import '../../i18n/words.dart';
import 'search_common.dart';

/// The words of Search → Insights (the web's insights-view.js): each finding's name, title, the line of numbers behind it
/// and what to do. Everything here is plain code: nothing is written by AI.

const insightTabs = [('first', 'To do first'), ('mix', 'Rank and clicks'), ('changed', 'What changed'), ('decline', 'Slow decline'), ('wins', 'Quick wins'), ('leads', 'Leads'), ('technical', 'Technical'), ('impact', 'Did it work')];
const insightStatuses = [('open', 'Still open'), ('dismissed', 'Not useful'), ('gone', 'Went away'), ('done', 'Done')];

const insightKinds = <String, (String name, String title)>{
  'page_down': ('Losing clicks', '{path} lost {percent}% of its clicks'),
  'page_up': ('Gaining clicks', '{path} gained {percent}% clicks'),
  'dropped_out': ('Dropped out of Google', '{path} dropped out of Google'),
  'odd_day': ('Odd day', '{day}: {clicks} clicks, usually {usual}'),
  'decay': ('Slowly losing clicks', '{path} is slowly losing clicks'),
  'almost': ('Almost on page 1', '{query}'),
  'top3': ('Close to the top 3', '{query}'),
  'low_ctr': ('Low click rate', '{query}'),
  'no_click': ('Seen, never clicked', '{query}'),
  'compete': ('Two pages compete', '{query}'),
  'query_down': ('Query losing places', '{query}'),
  'ctr_drop': ('Fewer clicks at the same position', '{query}'),
  'segment': ('One device or country', '{segment}: {sign}{percent}% clicks'),
  'unstable': ('Unstable ranking', '{query}'),
  'brand_split': ('Brand hides a loss', 'Non-brand clicks fell {percent}%'),
  'slide': ('Slowly losing places', '{query}'),
  'page_near': ('Near page 1 on many searches', '{path}'),
  'no_page': ('No page of its own', '{query}'),
  'questions': ('Question searches', '{path}'),
  'topic': ('Topic without a strong page', 'Searches with “{word}”'),
  'track': ('Worth tracking', '{query}'),
  'lead_page': ('Page that brings leads', '{path} brings leads and is losing clicks'),
  'no_leads': ('Clicks but no leads', '{path}'),
  'duplicate': ('One page, several addresses', '{path}'),
  'shown_broken': ('Shown but broken', '{path}'),
  'data_gaps': ('Data gaps', 'Search Console data has gaps'),
  'task_result': ('Task result', '{title}'),
  'note_result': ('Note result', '{title}'),
  'rank_drop': ('Just dropped', '{query}'),
  'rank_rise': ('Just climbed', '{query}'),
  'rival_passed': ('Rival passed you', '{query}'),
  'rival_gap': ('Rivals lead, people search it', '{query}'),
  'striking': ('Almost there, both agree', '{query}'),
  'rank_no_click': ('Ranked, not clicked', '{query}'),
  'page_switch': ('Another page shown', '{query}'),
  'no_demand': ('Tracked, no searches', '{query}'),
};

const mixKinds = {'rank_drop', 'rank_rise', 'rival_passed', 'rival_gap', 'striking', 'rank_no_click', 'page_switch', 'no_demand'};
const mixChips = [
  ('all', 'All', <String>[]), ('moved', 'Just moved', ['rank_drop', 'rank_rise']), ('rivals', 'Rivals ahead', ['rival_passed', 'rival_gap']), ('almost', 'Almost there', ['striking']),
  ('clicks', 'Ranked, not clicked', ['rank_no_click']), ('page', 'Wrong page', ['page_switch']), ('tracking', 'Tracking', ['no_demand', 'track']),
];
const parts = {
  'demand': ('More searches', 'Fewer searches'), 'ranking': ('Ranking higher', 'Ranking lower'), 'appeal': ('More clicks at the same position', 'Fewer clicks at the same position'),
  'new': ('New queries', 'New queries'), 'lost': ('Lost queries', 'Lost queries'), 'hidden': ('Hidden searches', 'Hidden searches'),
};
const pagePanelKinds = {'page_down', 'page_up', 'dropped_out'};
const pageIsSubject = {'dropped_out', 'page_down', 'page_up', 'decay', 'lead_page', 'no_leads', 'duplicate', 'shown_broken', 'questions', 'page_near', 'task_result'};
const lossKinds = {'page_down', 'dropped_out', 'query_down', 'ctr_drop', 'segment', 'brand_split', 'odd_day'};

const _family = {
  'loss': ['page_down', 'dropped_out', 'decay', 'query_down', 'ctr_drop', 'brand_split', 'slide', 'lead_page', 'rank_drop', 'rival_passed'],
  'gain': ['page_up', 'rank_rise', 'task_result', 'note_result'],
  'tech': ['duplicate', 'shown_broken', 'data_gaps', 'compete', 'page_switch'],
  'info': ['no_demand'],
};

String _day(Object? iso, {bool long = false}) => Day.valid(iso.str?.substring(0, iso.str!.length >= 10 ? 10 : 0)) ? (long ? Fmt.day(iso.str!.substring(0, 10)) : Fmt.dayShort(iso.str!.substring(0, 10))) : '';

/// loss, gain, tech, info or chance: one colour per family on the kind's tag.
String kindFamily(J f) {
  final e = f['evidence'].map;
  if (f['kind'] == 'segment') return e['down'] == true ? 'loss' : 'gain';
  if (f['kind'] == 'odd_day') return e['low'] == true ? 'loss' : 'gain';
  for (final x in _family.entries) {
    if (x.value.contains(f['kind'])) return x.key;
  }
  return 'chance';
}

bool _fellOnly(J f) {
  final p = f['evidence'].map['passed'].list;
  return f['kind'] == 'rival_passed' && p.isNotEmpty && p.every((r) => r.map['you_fell'] == true);
}

String kindName(J f) {
  if (_fellOnly(f)) return tr('You fell below a rival');
  if (f['kind'] == 'no_click' && (f['evidence'].map['clicks'].number ?? 0) > 0) return tr('Seen, rarely clicked');
  return tr(insightKinds[f['kind']]?.$1 ?? '${f['kind']}');
}

String segmentName(J e) {
  final s = e['segment'].str;
  if (s == null || s.isEmpty) return '';
  if (e['dim'] == 'device') return deviceName(s);
  return countryName(s);
}

String titleOf(J f) {
  final e = f['evidence'].map;
  final k = insightKinds[f['kind']] ?? ('', '{path}');
  final fresh = f['kind'] == 'page_up' && e['percent'] == null;
  return trf(fresh ? '{path} is new on Google' : k.$2, {
    'path': e['path'].str ?? pathOf(f['page'].str), 'percent': Fmt.n((e['percent'].number ?? 0).abs()), 'query': f['query'].str ?? '', 'day': _day(e['day'], long: true),
    'clicks': Fmt.n(e['clicks'].number ?? 0), 'usual': Fmt.n((e['usual'].number ?? 0).round()), 'segment': segmentName(e), 'sign': e['down'] == true ? '−' : '+',
    'word': e['label'].str ?? e['word'].str ?? '', 'title': e['title'].str ?? '',
  });
}

String causeWord(Object? code) => tr(const {
      'noindex': 'set to noindex', 'broken_pages': 'answers with an error', 'server_errors': 'server error', 'canonical_elsewhere': 'points to another page',
      'almost_no_text': 'almost no text', 'link_broken': 'broken link to it', 'link_redirect': 'redirects', 'not_indexed': 'not on Google',
    }[code] ?? '$code');

String marketWords(J e) {
  final cs = e['countries'].list;
  if (cs.isEmpty || e['world_position'] == null) return '';
  return trf('in {c}; worldwide {p}', {'c': cs.map((c) => countryName(c.str)).join(', '), 'p': dec1(e['world_position'].number)});
}

/// The numbers that make it a finding, in one line.
String reasonOf(J f) {
  final e = f['evidence'].map;
  String n(String k) => Fmt.n(e[k].number);
  String p(String k) => dec1(e[k].number);
  String r(String k) => Fmt.n(e[k].number ?? 0, decimals: 1);
  switch (f['kind']) {
    case 'page_down':
    case 'page_up':
      final up = f['kind'] == 'page_up';
      final why = up
          ? {'ranking': trf('Moved up: {a} → {b}', {'a': p('position_before'), 'b': p('position')}), 'demand': trf('More searches: {a} → {b} impressions', {'a': n('impressions_before'), 'b': n('impressions')}), 'appeal': tr('More clicks at the same position')}[e['why']]
          : {'ranking': trf('Lost places: {a} → {b}', {'a': p('position_before'), 'b': p('position')}), 'demand': trf('Fewer searches: {a} → {b} impressions', {'a': n('impressions_before'), 'b': n('impressions')}), 'appeal': tr('Fewer clicks at the same position'), 'not_indexed': tr('Not indexed by Google')}[e['why']];
      return '${n('clicks_before')} → ${n('clicks')} ${tr('clicks')}${why == null ? '' : ' · $why'}';
    case 'dropped_out':
      return '${trf('No impressions for {n} days, after {c} clicks in 4 weeks', {'n': n('days'), 'c': n('clicks_before')})}${e['causes'].list.isNotEmpty ? ' · ${e['causes'].list.map(causeWord).join(', ')}' : ''}';
    case 'odd_day':
      return e['low'] == true ? '${trf('Usually about {u} on a {d}', {'u': Fmt.n((e['usual'].number ?? 0).round()), 'd': _weekday(e['day'].str)})}${e['in_a_row'] == true ? ' · ${tr('two days in a row')}' : ''}' : tr('A spike');
    case 'decay':
      return trf('{p}% under its best 4 weeks: {a} → {b} clicks a week', {'p': n('below_peak'), 'a': p('peak'), 'b': p('last')});
    case 'almost':
    case 'top3':
      final m = marketWords(e);
      return '${trf('Position {p} · {i} impressions · {c} clicks', {'p': p('position'), 'i': n('impressions'), 'c': n('clicks')})}${m.isEmpty ? '' : ' · $m'}';
    case 'low_ctr':
      return trf('{r}% click rate at position {p}; usual {u}%', {'r': r('click_rate'), 'p': p('position'), 'u': r('expected_rate')});
    case 'no_click':
      return (e['clicks'].number ?? 0) > 0
          ? trf('{i} impressions at position {p}, {c} clicks; usual {u}%', {'i': n('impressions'), 'p': p('position'), 'c': n('clicks'), 'u': r('expected_rate')})
          : trf('{i} impressions at position {p}, 0 clicks', {'i': n('impressions'), 'p': p('position')});
    case 'ctr_drop':
      return trf('Click rate {a}% → {b}% at position {p}', {'a': r('click_rate_before'), 'b': r('click_rate'), 'p': p('position')});
    case 'compete':
      return e['pages'].list.take(2).map((x) => '${pathOf(x.map['page'].str)} ${Fmt.n(x.map['share'].number)}% (${tr('pos.')} ${dec1(x.map['position'].number)})').join(' · ');
    case 'query_down':
      return trf('Position {a} → {b} · {i} impressions', {'a': p('position_before'), 'b': p('position'), 'i': n('impressions')});
    case 'segment':
      return trf('{a} → {b} clicks; rest of site {c}', {'a': n('clicks_before'), 'b': n('clicks'), 'c': signed(e['others_change'].number ?? 0)});
    case 'unstable':
      return trf('Half its days between position {a} and {b}, usually {p}', {'a': p('better'), 'b': p('worse'), 'p': p('position')});
    case 'brand_split':
      final o = e['other'].map, b = e['brand'].map;
      return trf('Non-brand {a} → {b} clicks; brand {c} → {d}', {'a': Fmt.n(o['clicks_before'].number), 'b': Fmt.n(o['clicks'].number), 'c': Fmt.n(b['clicks_before'].number), 'd': Fmt.n(b['clicks'].number)});
    case 'slide':
      return trf('Position {a} → {b}, slipping weekly for 8 weeks', {'a': p('position_before'), 'b': p('position')});
    case 'page_near':
      return trf('{n} searches at positions 11–30 · {i} impressions', {'n': n('queries_count'), 'i': n('impressions')});
    case 'no_page':
      return e['home'] == true
          ? trf('Only the home page ranks, at position {p} · {i} impressions', {'p': p('position'), 'i': n('impressions')})
          : trf('Ranks via {page}, an off-topic page, at position {p}', {'page': pathOf(e['page'].str), 'p': p('position')});
    case 'questions':
      return trf('{n} questions · {i} impressions', {'n': n('queries_count'), 'i': n('impressions')});
  }
  // The other kinds: the numbers they have.
  return [
    if (e['clicks'] != null) '${n('clicks')} ${tr('clicks')}',
    if (e['impressions'] != null) '${n('impressions')} ${tr('impressions')}',
    if (e['position'] != null) '${tr('Position')} ${p('position')}',
  ].join(' · ');
}

String _weekday(String? iso) {
  if (!Day.valid(iso)) return '';
  const en = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  const fr = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  final i = Day.parse(iso!).weekday - 1;
  return Words.lang == 'fr' ? fr[i] : en[i];
}

/// The line under a row's name: only what its numbers don't say.
String factOf(J f) {
  final e = f['evidence'].map;
  switch (f['kind']) {
    case 'page_down':
      return tr(const {'ranking': 'Lost places', 'demand': 'Fewer searches', 'appeal': 'Fewer clicks at the same position', 'not_indexed': 'Not indexed by Google'}[e['why']] ?? '');
    case 'page_up':
      return tr(const {'ranking': 'Moved up', 'demand': 'More searches', 'appeal': 'More clicks at the same position'}[e['why']] ?? '');
    case 'ctr_drop':
    case 'no_click':
    case 'query_down':
    case 'decay':
    case 'track':
      return '';
    case 'almost':
    case 'top3':
      return marketWords(e);
    case 'no_page':
      return e['home'] == true ? tr('Only the home page ranks') : trf('Ranks via {page}, an off-topic page', {'page': pathOf(e['page'].str)});
    case 'page_near':
      return trf('{n} searches at positions 11–30', {'n': Fmt.n(e['queries_count'].number)});
    case 'questions':
      return trf('{n} questions', {'n': Fmt.n(e['queries_count'].number)});
    case 'topic':
      return trf('{n} searches', {'n': Fmt.n(e['queries_count'].number)});
    case 'duplicate':
      return trf('{n} addresses', {'n': Fmt.n(e['count'].number)});
    case 'shown_broken':
      return '${tr('This week')} · ${e['causes'].list.map(causeWord).join(', ')}';
    case 'segment':
      return trf('Rest of site: {c}', {'c': signed(e['others_change'].number ?? 0)});
    case 'slide':
      return tr('Over 8 weeks');
    case 'task_result':
    case 'note_result':
      return e['ready'] == true ? '' : reasonOf(f);
  }
  return mixKinds.contains(f['kind']) ? '' : reasonOf(f);
}

/// The row's name: what it's about.
String subjectOf(J f) {
  final e = f['evidence'].map;
  if (f['kind'] == 'odd_day') return _day(e['day'], long: true);
  if (f['kind'] == 'segment') return segmentName(e);
  if (f['kind'] == 'brand_split') return tr('Non-brand searches');
  if (const ['topic', 'data_gaps', 'task_result', 'note_result'].contains(f['kind'])) return titleOf(f);
  if (f['query'] != null) return '${f['query']}';
  return f['page'] != null ? (e['path'].str ?? pathOf(f['page'].str)) : titleOf(f);
}

/// The figures a row shows: impressions, clicks, position (and before), change. Unknown stays blank ("—").
({num? impressions, num? clicks, num? position, num? before, String change}) figures(J f) {
  final e = f['evidence'].map;
  num? imp = e['impressions'].number, clicks = e['clicks'].number, pos = e['position'].number, before = e['position_before'].number;
  var change = '';
  String pct(num? v) => v == null ? '' : '${v > 0 ? '+' : v < 0 ? '−' : ''}${Fmt.n(v.abs())}%';
  switch (f['kind']) {
    case 'page_down':
    case 'page_up':
      change = e['percent'] == null ? tr('new') : pct(e['percent'].number);
    case 'segment':
    case 'lead_page':
      change = pct(e['percent'].number);
    case 'brand_split':
      clicks = e['other'].map['clicks'].number;
      change = pct(e['percent'].number);
    case 'decay':
      clicks = e['last'].number == null ? null : (e['last'].number! * 4).round();
      change = '−${Fmt.n(e['below_peak'].number)}%';
    case 'odd_day':
      final u = e['usual'].number;
      change = u == null || u == 0 ? '' : pct((((e['clicks'].number ?? 0) - u) / u * 100).round());
    case 'dropped_out':
      clicks = null;
      change = tr('gone');
    case 'task_result':
    case 'note_result':
      if (e['ready'] == true) {
        clicks = e['after'].map['clicks'].number;
        imp = e['after'].map['impressions'].number;
        pos = e['after'].map['position'].number;
        before = e['before'].map['position'].number;
        change = tr(const {'better': 'Better', 'worse': 'Worse', 'same': 'About the same'}[e['verdict']] ?? '${e['verdict']}');
      }
  }
  return (impressions: imp, clicks: clicks, position: pos, before: before, change: change);
}

const _do = {
  'page_down': 'Check the page works and hasn\'t changed, then see which searches lost places.',
  'dropped_out': "Check it loads and isn't noindex, then request indexing in Search Console.",
  'decay': "Update the page: new facts, this year's numbers, a fuller answer to its main search.",
  'odd_day': 'Check the site was up and unchanged that day. A one-off needs nothing.',
  'almost': 'Put the search in the title and H1, and cover what the pages above cover.',
  'top3': 'Rewrite the title and description to win clicks, and cover what the top 3 cover.',
  'low_ctr': 'Rewrite the title and description to answer this search plainly.',
  'no_click': 'Rewrite the title and description to match what searchers want.',
  'compete': 'Pick one page for this search, improve it, and link the other to it, or merge them.',
  'query_down': 'Compare with the pages that passed yours, and add what they cover.',
  'ctr_drop': 'Look at its results page for an AI Overview or new boxes, then give the title and description a reason to click.',
  'segment': 'Open that country or device in Overview to see which pages fell.',
  'unstable': 'Make one page the clear answer: search in its title and H1, links from related pages.',
  'brand_split': 'Check non-brand searches in Overview: brand traffic hides a loss.',
  'slide': 'Refresh the page and link to it from your other pages.',
  'page_near': 'Improve this one page: it lifts all these searches at once.',
  'no_page': 'Write a page for it, or a clear section on the page that ranks.',
  'questions': 'Answer these questions on the page, in a short FAQ or headings.',
  'topic': 'Write one strong page on this topic and link to it from the others.',
  'track': 'Add it to Keywords to follow its rank.',
  'lead_page': 'Fix this page first, it brings leads: see what changed and which searches it lost.',
  'no_leads': 'Make the next step clear: a form, a phone number, one plain call to action.',
  'duplicate': 'Point the other addresses to one with a redirect or a canonical tag.',
  'shown_broken': 'Fix the page: Google keeps showing it, so visitors land on an error.',
  'data_gaps': 'Read those days again from Overview, with Matches Search Console.',
  'rank_drop': 'Check the page works and what changed, then see who is above it now.',
  'rank_rise': 'See what changed here, and repeat it on similar pages.',
  'rival_passed': "Compare that rival's page: what it covers that yours doesn't, and when it changed.",
  'rival_gap': 'Build or strengthen a page for it, with theirs as the bar.',
  'striking': 'Improve this page and link to it from your strongest pages.',
  'page_switch': 'Pick the page that should win. Link to it from the other, and match its title.',
  'no_demand': "If it doesn't matter, stop checking it to save search credits.",
};
const _noClickDo = {
  'overview': 'The AI Overview takes these clicks. Answer plainly on the page so it cites you.',
  'cited': 'The AI Overview cites you but takes most clicks. Give the title a reason to click.',
  'none': 'No AI Overview, so the title is the likely problem. Rewrite it and the description.',
  'not-captured': "Cause unknown: this check can't read AI Overviews. Look by hand, or check with SerpApi.",
};
const _causeDo = {
  'ranking': 'Compare with the pages now above yours on its main searches, and add what they cover.',
  'appeal': 'Same place, fewer clicks: look for an AI Overview on its searches, then rewrite the title and description.',
  'demand': 'Fewer people search this. Check the same weeks last year, then cover the searches that still grow.',
  'not_indexed': 'Google took it out of its index. Fix what Search Console says, then request indexing.',
};

String doLine(J f) {
  final e = f['evidence'].map;
  if (f['kind'] == 'rank_no_click') return tr(_noClickDo[e['ai']] ?? _noClickDo['not-captured']!);
  if (f['kind'] == 'page_down' && _causeDo[e['why']] != null) return tr(_causeDo[e['why']]!);
  return _do[f['kind']] == null ? '' : tr(_do[f['kind']]!);
}

String onPageLine(J f) {
  final o = f['evidence'].map['on_page'];
  if (o == null) return '';
  final m = o.map;
  if (m['title'] != true && m['h1'] != true) return tr("The search isn't in the title or H1: put it there first.");
  if (m['title'] != true) return tr("The search isn't in the title.");
  if (m['h1'] != true) return tr("The search isn't in the H1.");
  return tr('The search is already in the title and H1.');
}

/// How "clicks a month at stake" is worked out, in words.
String stakeWords(J f) {
  const w = {
    'page_down': 'Clicks lost vs the 28 days before, per month.', 'dropped_out': 'Its clicks in the 4 weeks before it went, per month.', 'odd_day': 'Clicks missing that day vs a usual day.',
    'decay': 'Best 4 weeks minus last 4, per month.', 'almost': 'Impressions × (your usual click rate at position {p} − its own), per month.',
    'top3': 'Impressions × (your usual click rate at position {p} − its own), per month.', 'low_ctr': 'Impressions × (usual click rate at its position − its own), per month.',
    'no_click': 'Impressions × your usual click rate at its position, per month.', 'compete': 'Clicks if the best of these pages took all its impressions, per month.',
    'change': 'Site clicks lost vs the 28 days before, per month.', 'query_down': 'Impressions now × (your usual click rate at the old position − at the new), per month.',
    'ctr_drop': 'Impressions now × (its click rate before − now), per month.', 'segment': 'Clicks lost vs the 28 days before, per month.',
    'unstable': "Clicks if it held its better days' position, per month.", 'brand_split': 'Non-brand clicks lost vs the 28 days before, per month.',
    'slide': 'Weekly impressions × (your usual click rate at its position 8 weeks ago − now), per month.', 'page_near': 'Per search: impressions × your usual click rate at position {p}, minus its clicks, per month.',
    'no_page': 'Impressions × your usual click rate at position {p}, minus its clicks, per month.', 'topic': 'Topic impressions × your usual click rate at position {p}, minus its clicks, per month.',
    'lead_page': "Clicks at stake from the page's drop; leads = those clicks × its lead rate.", 'shown_broken': 'Its clicks in the last 28 days, per month.',
    'rank_drop': 'Impressions × (your usual click rate at its average position − at its last-check place), per month.', 'rival_passed': 'Impressions × (your usual click rate at its old place − at its place now), per month.',
    'rival_gap': 'Impressions × your usual click rate at position {p}, minus its clicks, per month.', 'striking': 'Impressions × your usual click rate at position {p}, minus its clicks, per month.',
    'rank_no_click': 'Impressions × usual click rate at its position, minus its clicks, per month.', 'page_switch': "Last 28 days' clicks to the clicked page, per month.",
  };
  final s = w[f['kind']];
  return s == null ? '' : trf(s, {'p': '${f['evidence'].map['target'] ?? ''}'});
}

String leadsLine(J e) {
  final l = e['leads_at_stake'].number;
  return l != null && l >= .1 ? trf('≈ {n} leads a month', {'n': Fmt.n((l * 10).round() / 10, decimals: 1)}) : '';
}
