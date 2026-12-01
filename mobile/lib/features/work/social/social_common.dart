import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/logos.dart';

/// Shared bits of the Social tab (design/mockups/social-view.js and social-transcripts.js).

const xLimit = 280;
const linkedinLimit = 3000;

/// X counts most characters, Arabic included, as one, emoji and some others as two, and any link as 23 (social-view.js xLength).
int xLength(String words) {
  final text = words.replaceAll(RegExp(r'https?://\S+'), 'x' * 23);
  var n = 0;
  for (final c in text.runes) {
    n += (c <= 4351 || (c >= 8192 && c <= 8205) || (c >= 8208 && c <= 8223) || (c >= 8242 && c <= 8247)) ? 1 : 2;
  }
  return n;
}

int charCount(String platform, String words) => platform == 'x' ? xLength(words) : words.runes.length;
int limitOf(String platform) => platform == 'x' ? xLimit : linkedinLimit;

final _rtlChar = RegExp(r'[֐-ࣿיִ-﷿ﹰ-﻿]');
final _strongChar = RegExp(r'[A-Za-zÀ-ɏ֐-ࣿיִ-﷿ﹰ-﻿]');

/// The web's dir="auto": the first strong letter decides (Arabic, Hebrew, Persian, Urdu read right to left).
TextDirection dirOf(String? words, {String? lang}) {
  if (lang != null && const {'ar', 'fa', 'ur', 'he'}.contains(lang)) return TextDirection.rtl;
  final m = _strongChar.firstMatch(words ?? '');
  return m != null && _rtlChar.hasMatch(m.group(0)!) ? TextDirection.rtl : TextDirection.ltr;
}

/// "just now", "3 hours ago", "2 days ago", as the web's Social says it.
String agoWords(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final t = DateTime.tryParse(iso);
  if (t == null) return '';
  final hours = (DateTime.now().difference(t.toLocal()).inMinutes / 60).round().clamp(0, 1 << 30);
  if (hours < 1) return tr('just now');
  if (hours < 24) return trf(hours == 1 ? '1 hour ago' : '{n} hours ago', {'n': hours});
  final days = (hours / 24).round();
  return trf(days == 1 ? '1 day ago' : '{n} days ago', {'n': days});
}

/// "29 Nov, 14:05" from a server stamp.
String stampWords(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final t = DateTime.tryParse(iso);
  if (t == null) return iso;
  final l = t.toLocal();
  return '${Fmt.dayShort(Day.iso(l))}, ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

Future<bool> copyText(String words) async {
  try {
    await Clipboard.setData(ClipboardData(text: words));
    return true;
  } catch (_) {
    return false;
  }
}

/// A brand's logo and its name (LinkedIn, X, TikTok, Instagram).
class PlatformTag extends StatelessWidget {
  const PlatformTag(this.platform, {super.key});
  final String platform;
  static String nameOf(String p) => switch (p) { 'x' => 'X', 'linkedin' => 'LinkedIn', 'tiktok' => 'TikTok', 'instagram' => 'Instagram', _ => p };
  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      BrandLogo(platform, size: 16),
      const SizedBox(width: 6),
      Text(nameOf(platform), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.of(context).text)),
    ]);
  }
}

/// A small status pill: good (green), warn (amber), bad (red) or quiet (grey), always with an icon and a word.
class Pill extends StatelessWidget {
  const Pill(this.words, {super.key, this.icon, this.tone = 'quiet'});
  final String words;
  final IconData? icon;
  final String tone;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg) = switch (tone) {
      'good' => (c.up, c.upPale),
      'warn' => (c.warn, c.warnPale),
      'bad' => (c.down, c.downPale),
      'blue' => (c.blueText, c.bluePale),
      _ => (c.text2, c.track),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 2, 9, 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(icon, size: 12, color: fg)),
        Flexible(child: Text(words, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg))),
      ]),
    );
  }
}

/// A quoted block (the post being answered, a video's caption).
class Quote extends StatelessWidget {
  const Quote(this.words, {super.key, this.maxLines});
  final String words;
  final int? maxLines;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final dir = dirOf(words);
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 10, 8),
      decoration: BoxDecoration(
        color: c.sunk,
        border: BorderDirectional(start: BorderSide(color: c.line2, width: 3)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(words, textDirection: dir, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.text2, height: 1.45)),
    );
  }
}

/// A head inside a card with a quiet line under it.
class CardHead extends StatelessWidget {
  const CardHead(this.title, {super.key, this.sub, this.trailing});
  final String title;
  final String? sub;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub!, style: TextStyle(fontSize: 12.5, color: c.muted))),
          ]),
        ),
        ?trailing,
      ]),
    );
  }
}

/// A small error line in red with an icon.
class ErrorLine extends StatelessWidget {
  const ErrorLine(this.words, {super.key});
  final String words;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      liveRegion: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(LucideIcons.octagonAlert, size: 14, color: c.down)),
        const SizedBox(width: 6),
        Expanded(child: Text(words, textDirection: dirOf(words), style: TextStyle(fontSize: 13, color: c.down))),
      ]),
    );
  }
}

/// The Json helpers (core/load.dart) as functions: an extension never applies to a `dynamic` value, and server answers are dynamic.
Map<String, Object?> jMap(Object? x) => x.map;
List<Object?> jList(Object? x) => x.list;
String? jStr(Object? x) => x.str;
int? jInt(Object? x) => x.integer;
bool jYes(Object? x) => x.yes;
