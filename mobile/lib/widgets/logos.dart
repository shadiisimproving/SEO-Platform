import 'dart:typed_data';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../theme/theme.dart';

/// Real brand logos beside brand names (owner's rule): the app ships the same 37 files as the web (design/mockups/logos).
const _brandFiles = {
  'google': 'google.svg', 'bing': 'bing.svg', 'duckduckgo': 'duckduckgo.png', 'yandex': 'yandex.png', 'semscraper': 'semscraper.png',
  'bright data': 'brightdata.png', 'brightdata': 'brightdata.png', 'serpapi': 'serpapi.png', 'hasdata': 'hasdata.png', 'searlo': 'searlo.png',
  'searxng': 'searxng.svg', 'search console': 'searchconsole.png', 'google analytics': 'analytics.svg', 'ga4': 'analytics.svg', 'clarity': 'clarity.png',
  'moz': 'moz.png', 'firecrawl': 'firecrawl.png', 'pagespeed': 'pagespeed.png', 'lighthouse': 'lighthouse.svg', 'ahrefs': 'ahrefs.png', 'semrush': 'semrush.png',
  'ubersuggest': 'ubersuggest.svg', 'openrouter': 'openrouter.png', 'anthropic': 'anthropic.png', 'cloudflare': 'cloudflare.png', 'common crawl': 'commoncrawl.jpg',
  'openpagerank': 'openpagerank.png', 'indexnow': 'indexnow.png', 'linkedin': 'linkedin.svg', 'x': 'x.svg', 'tiktok': 'tiktok.svg', 'instagram': 'instagram.svg',
  'facebook': 'facebook.svg', 'apple': 'apple.svg', 'trustpilot': 'trustpilot.svg', 'excel': 'excel.svg', 'google sheets': 'googlesheets.png', 'google ads': 'googleads.svg',
  'google cloud': 'googlecloud.svg', 'chrome': 'google.svg',
};

bool hasBrandLogo(String name) => _brandFiles.containsKey(name.toLowerCase().trim());

class BrandLogo extends StatelessWidget {
  const BrandLogo(this.name, {super.key, this.size = 18});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final file = _brandFiles[name.toLowerCase().trim()];
    if (file == null) return SizedBox(width: size, height: size);
    final c = C.of(context);
    final img = file.endsWith('.svg')
        ? SvgPicture.asset('assets/logos/$file', width: size, height: size)
        : Image.asset('assets/logos/$file', width: size, height: size, fit: BoxFit.contain);
    return Semantics(
      label: name,
      image: true,
      child: Container(
        width: size + 2, height: size + 2, padding: const EdgeInsets.all(1),
        decoration: BoxDecoration(color: c.logoBg, borderRadius: BorderRadius.circular(4)),
        child: img,
      ),
    );
  }
}

final Map<String, Future<Uint8List?>> _domainCache = {};

/// The domains the server holds a logo for (GET /api/logos), asked once, as the web's window.LOGOS_KNOWN: a domain not
/// in it is never asked for, so sites without a logo cost no 404 (the server's 404 is its "no logo" answer).
Future<Set<String>>? _known;
Future<Set<String>> _knownLogos() => _known ??= () async {
      try {
        final d = await Api.instance.get('logos');
        final list = d is Map ? d['domains'] : null;
        return {for (final x in list is List ? list : const []) '$x'.toLowerCase().replaceFirst(RegExp(r'^www\.'), '')};
      } catch (_) {
        _known = null; // ask again next time (signed out, offline)
        return <String>{};
      }
    }();

/// A website's own logo (the server fetches and keeps it a day: `/api/logos/<domain>`), or its first letter until it loads.
/// [them] colours the letter purple (a competitor), else blue (you).
class DomainLogo extends StatelessWidget {
  const DomainLogo(this.domain, {super.key, this.size = 20, this.them = true});
  final String domain;
  final double size;
  final bool them;

  static String bare(String d) => d.replaceFirst(RegExp(r'^https?://'), '').replaceFirst('www.', '').split('/').first;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final host = bare(domain);
    final letter = Container(
      width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: them ? c.themPale : c.bluePale, borderRadius: BorderRadius.circular(size * .25)),
      child: Text(host.isEmpty ? '?' : host[0].toUpperCase(), style: TextStyle(fontSize: size * .5, fontWeight: FontWeight.w700, color: them ? c.themText : c.blueText)),
    );
    if (host.isEmpty) return letter;
    final future = _domainCache.putIfAbsent(host, () async {
      try {
        // A subdomain with no logo of its own uses its parent's (m.facebook.com is Facebook), as the web's siteLogo.
        final known = await _knownLogos();
        final parts = host.toLowerCase().split('.');
        final name = [for (var i = 0; i < parts.length - 1; i++) parts.sublist(i).join('.')].where(known.contains).firstOrNull;
        if (name == null) return null; // no logo: the letter, and no request (a miss is kept, never asked again)
        final b = await Api.instance.bytes('logos/$name');
        return b.length > 60 ? Uint8List.fromList(b) : null;
      } catch (_) {
        return null;
      }
    });
    return ExcludeSemantics(
      child: FutureBuilder<Uint8List?>(
        future: future,
        builder: (context, snap) {
          final data = snap.data;
          if (data == null) return letter;
          return Container(
            width: size, height: size, padding: const EdgeInsets.all(1),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * .25)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(size * .2),
              child: _isSvg(data) ? SvgPicture.memory(data, width: size, height: size) : Image.memory(data, width: size, height: size, fit: BoxFit.contain, errorBuilder: (_, _, _) => letter),
            ),
          );
        },
      ),
    );
  }

  static bool _isSvg(Uint8List b) {
    final head = String.fromCharCodes(b.take(200)).toLowerCase();
    return head.contains('<svg') || head.contains('<?xml');
  }
}

/// A country's flag from its 2-letter code (the web does the same: UI.flag), with its name for screen readers.
class Flag extends StatelessWidget {
  const Flag(this.code, {super.key, this.size = 13});
  final String? code;
  final double size;
  static String emoji(String code) => code.toUpperCase().codeUnits.map((u) => String.fromCharCode(0x1F1E6 + u - 65)).join();
  @override
  Widget build(BuildContext context) {
    final cc = (code ?? '').trim();
    if (cc.length != 2 || !RegExp(r'^[a-zA-Z]{2}$').hasMatch(cc)) return const SizedBox.shrink();
    return Semantics(label: cc.toUpperCase(), child: ExcludeSemantics(child: Text(emoji(cc), style: TextStyle(fontSize: size))));
  }
}
