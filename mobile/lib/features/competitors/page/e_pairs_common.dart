import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../comp_common.dart';

/// Page vs page: the rules the web's comp-pairs.js uses, shared by the list, the comparison and the forms.

/// GET page-pairs?site_id&competitor_id: this competitor's pairs only (the server filters).
Req pairsReq(CompRef c) => Req('page-pairs', {'site_id': c.siteId, 'competitor_id': c.id});

bool isRead(J side) => side['state'] == 'read';
bool isWaiting(String? state) => state == 'not_read' || state == 'not_modified';

const _leadsElsewhere = ('Leads elsewhere', "Redirects to another website, so it wasn't followed.");
const _readWords = <String, (String, String)>{
  'robots': ('Not allowed', 'robots.txt forbids reading this page. The app respects that.'),
  'blocked': ('Blocked', "The site blocked the app, e.g. with a bot check. The app won't bypass it."),
  'gone': ('Page gone', 'The site says this page no longer exists.'),
  'network_error': ("Couldn't reach it", "The site couldn't be reached. Try Refresh later."),
  'server_error': ('Site error', 'The site had its own error. Try Refresh later.'),
  'http_error': ('Site error', 'The site answered with an error: nothing to read.'),
  'rate_limited': ('Too many requests', 'The site asked to slow down. Try Refresh later.'),
  'not_html': ('Not a web page', 'Not a normal web page: no text to read.'),
  'too_large': ('Too large', 'This page is too large to read.'),
  'too_many_redirects': ('Too many redirects', 'This address redirects too many times, so the app stopped.'),
  'left_scope': _leadsElsewhere,
  'redirect': _leadsElsewhere,
  'refused': ('Not opened', "The app doesn't open this kind of address."),
};
const _otherWords = ("Couldn't read it", "Couldn't read this page. Try Refresh later.");
(String, String) readWords(String? state) => _readWords[state] ?? _otherWords;

/// "/cafe-grains" from "https://site-one.example/cafe-grains".
String pathOf(String? url) {
  final u = Uri.tryParse(url ?? '');
  if (u == null || u.host.isEmpty) return shortUrl(url);
  final p = '${u.path.isEmpty ? '/' : u.path}${u.hasQuery ? '?${u.query}' : ''}';
  return p;
}

String shortUrl(String? url) {
  final s = (url ?? '').replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');
  return s.isEmpty ? '/' : s;
}

/// A position: "#5", or ">10" when it isn't in the results checked.
String posWords(num? p, num? depth) => p == null ? '>${depth ?? 10}' : '#${Fmt.pos(p)}';

String places(num n) => '${Fmt.n(n)} ${tr(n == 1 ? 'place' : 'places')}';

/// Who ranks higher on a pair: behind / ahead / level / none, and the words.
class Verdict {
  const Verdict(this.kind, this.text);
  final String kind;
  final String text;
}

Verdict verdictOf(J p) {
  final r = p['ranking'].o;
  if (p['ranking'] == null) return const Verdict('none', '');
  final shared = r['shared'].integer ?? 0;
  final onlyTheirs = r['only_theirs'].integer ?? 0, onlyMine = r['only_mine'].integer ?? 0, notKnown = r['not_known'].integer ?? 0;
  if (shared == 0) {
    if (notKnown > 0 && onlyTheirs == 0 && onlyMine == 0) return Verdict('none', tr("Not known: Google didn't give every address"));
    if (onlyTheirs > 0 && onlyMine == 0) return Verdict('behind', tr('Only they rank'));
    if (onlyMine > 0 && onlyTheirs == 0) return Verdict('ahead', tr('Only you rank'));
    if (onlyMine > 0 && onlyTheirs > 0) return Verdict('level', tr('Different keywords'));
    return Verdict('none', tr('No shared keyword'));
  }
  final theyAhead = r['they_ahead'].integer ?? 0, iAhead = r['i_ahead'].integer ?? 0;
  final gap = (r['gap'].number ?? 0).abs();
  String ofAll(String word, int n) => trf(word, {'a': Fmt.n(n), 'b': Fmt.n(shared)});
  if (theyAhead > iAhead) {
    return Verdict('behind', shared == 1 ? trf("They're {n} ahead", {'n': places(gap)}) : ofAll("They're ahead on {a} of {b} keywords", theyAhead));
  }
  if (iAhead > theyAhead) {
    return Verdict('ahead', shared == 1 ? trf("You're {n} ahead", {'n': places(gap)}) : ofAll("You're ahead on {a} of {b} keywords", iAhead));
  }
  return Verdict('level', shared == 1 ? tr('Same position') : trf('Even across {b} keywords', {'b': Fmt.n(shared)}));
}

/// The furthest behind first (the web's pressure()).
double pressure(J p) {
  if (p['ranking'] == null) return -1e6;
  final r = p['ranking'].o;
  final kind = verdictOf(p).kind;
  final gap = (r['gap'].number ?? 0).abs().toDouble();
  return (kind == 'behind' ? 1e5 : (kind == 'ahead' ? -1e5 : 0)) + gap * (kind == 'ahead' ? -100 : 100) + ((r['only_theirs'].integer ?? 0) - (r['only_mine'].integer ?? 0)) * 10;
}

/// Who's ahead on one keyword of a pair.
Verdict keywordResult(J r) {
  final mine = r['my_position'].number, theirs = r['their_position'].number;
  if (mine != null && theirs != null) {
    final gap = mine - theirs;
    if (gap == 0) return Verdict('level', tr('Same position'));
    return gap > 0 ? Verdict('behind', trf('{n} behind', {'n': places(gap)})) : Verdict('ahead', trf('{n} ahead', {'n': places(-gap)}));
  }
  if ((mine == null && r['my_unknown'].yes) || (theirs == null && r['their_unknown'].yes)) return Verdict('none', tr("Not known: Google didn't give every address"));
  if (theirs != null) return Verdict(r['my_other'] != null ? 'level' : 'behind', tr('Only their page ranks'));
  if (mine != null) return Verdict(r['their_other'] != null ? 'level' : 'ahead', tr('Only your page ranks'));
  return const Verdict('none', '');
}

/// The same order as the list: the furthest behind first, the biggest leads last.
num keywordOrder(J r) {
  final mine = r['my_position'].number, theirs = r['their_position'].number;
  if (mine != null && theirs != null) return mine == theirs ? 0 : (mine > theirs ? 1000 : -1000) + mine - theirs;
  if ((mine == null && r['my_unknown'].yes) || (theirs == null && r['their_unknown'].yes)) return -1500;
  return theirs != null ? 500 : (mine != null ? -500 : -2000);
}

/// The one keyword a list row shows: the one that best explains who's ahead.
({J keyword, int rest})? leadKeyword(J p) {
  final r = p['ranking'].o;
  final all = [for (final k in r['keywords'].l) k.o];
  if (all.isEmpty) return null;
  final both = all.where((k) => k['my_position'] != null && k['their_position'] != null).toList();
  final list = both.isNotEmpty ? both : all;
  final worstFirst = verdictOf(p).kind != 'ahead';
  final sorted = [...list]..sort((a, b) => worstFirst ? keywordOrder(b).compareTo(keywordOrder(a)) : keywordOrder(a).compareTo(keywordOrder(b)));
  final rest = (both.isNotEmpty ? (r['shared'].integer ?? both.length) : (r['keywords_total'].integer ?? all.length)) - 1;
  return (keyword: sorted.first, rest: rest);
}

/// The verdict as a badge: an arrow and the words, green/red only with the arrow.
class VerdictBadge extends StatelessWidget {
  const VerdictBadge(this.v, {super.key});
  final Verdict v;
  @override
  Widget build(BuildContext context) {
    if (v.text.isEmpty) return const SizedBox.shrink();
    final c = C.of(context);
    final (fg, bg, icon) = switch (v.kind) {
      'behind' => (c.down, c.downPale, LucideIcons.arrowDown),
      'ahead' => (c.up, c.upPale, LucideIcons.arrowUp),
      'level' => (c.text2, c.track, LucideIcons.minus),
      _ => (c.muted, c.track, LucideIcons.minus),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: fg),
        const SizedBox(width: 3),
        Flexible(child: Text(v.text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg))),
      ]),
    );
  }
}

/// A small grey tag ("Your choice", "Both pages", a schema type).
class SmallTag extends StatelessWidget {
  const SmallTag(this.text, {super.key, this.you = false});
  final String text;
  final bool you;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: you ? c.bluePale : c.track, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: you ? c.blueText : c.text2)),
    );
  }
}

/// A reading state, as words with an icon (Read / Reading… / Waiting / why it couldn't be read).
class StateBadge extends StatelessWidget {
  const StateBadge(this.state, {super.key, this.expired = false});
  final String? state;
  final bool expired;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (IconData icon, String words, Color col) = state == 'read'
        ? (LucideIcons.circleCheck, tr('Read'), c.up)
        : isWaiting(state)
            ? (expired ? LucideIcons.clock : LucideIcons.refreshCw, tr(expired ? 'Waiting' : 'Reading…'), c.text2)
            : (LucideIcons.triangleAlert, tr(readWords(state).$1), c.warn);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: col),
      const SizedBox(width: 4),
      Text(words, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: col)),
    ]);
  }
}

/// "You" / "Them" side marker + an address or value, in that side's colour.
class SideValue extends StatelessWidget {
  const SideValue({super.key, required this.you, required this.child});
  final bool you;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Container(width: 8, height: 8, decoration: BoxDecoration(color: you ? c.blue : c.them, shape: BoxShape.circle)),
      ),
      const SizedBox(width: 6),
      SizedBox(width: 44, child: Text(tr(you ? 'You' : 'Them'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: you ? c.blueText : c.themText))),
      Expanded(child: child),
    ]);
  }
}

/// Server answers as typed maps and lists, so the Json helpers (.str, .number…) apply: Dart never applies an
/// extension to a `dynamic` value, so `someMap['x'].str` on a `Map<String, dynamic>` would fail when it runs.
typedef J = Map<String, Object?>;

/// A server answer (typed `dynamic`) as a map.
J jo(Object? x) => x.o;

extension JsonO on Object? {
  J get o => this is Map ? (this as Map).cast<String, Object?>() : const {};
  List<Object?> get l => this is List ? (this as List).cast<Object?>() : const [];
}
