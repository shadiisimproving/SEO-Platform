import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/state.dart';
import '../../widgets/common.dart';
import 'today_words.dart';

/// Where the web's links land in the app (the web's #hash routes → the phone's go_router paths).
String? phoneRoute(String? webLink, {String? page}) {
  if (page != null && page.isNotEmpty) return pageRoute(page);
  final link = webLink ?? '';
  if (link.isEmpty || link == '#today') return null;
  final path = link.startsWith('#') ? link.substring(1).split('?').first : link;
  final head = path.split('/').first;
  switch (head) {
    case 'conversions':
      return '/more/traffic?tab=leads';
    case 'channels':
      return '/more/traffic?tab=channels';
    case 'overview':
      return '/more/search?tab=overview';
    case 'insights':
      final id = path.split('/').length > 1 ? path.split('/')[1] : '';
      return '/more/search?tab=insights${id.isEmpty ? '' : '&finding=$id'}';
    case 'settings':
      return '/more/settings';
    case 'backlinks':
      return '/more/links?tab=backlinks';
    case 'health':
      return '/more/pages?tab=health';
    case 'content':
    case 'pages':
      return '/more/pages?tab=pages';
    case 'keywords':
      return '/keywords';
    case 'competitors':
      return path == 'competitors/ai' ? '/keywords?tab=ai-watch' : '/competitors';
    case 'tasks':
      return '/work?tab=tasks';
    case 'social':
      return '/work?tab=social';
    default:
      return null;
  }
}

String pageRoute(String url) => '/pages/page?url=${Uri.encodeQueryComponent(url)}';

/// Picks the row's site first when All sites is picked (the web's links carry ?site=host), then opens the route.
void openFor(BuildContext context, WidgetRef ref, String route, {String? host, int? siteId}) {
  if (ref.read(siteProvider) == null) {
    final sites = ref.read(bootProvider)?.sites ?? const [];
    for (final s in sites) {
      if ((siteId != null && s.id == siteId) || (host != null && s.host == host)) {
        ref.read(siteProvider.notifier).set(s.id);
        break;
      }
    }
  }
  context.push(route);
}

/// A competitor's page in the app is by its id: a rival change carries its host, so the site's competitor list names it.
Future<void> openCompetitor(BuildContext context, WidgetRef ref, {required String host, int? siteId, int? competitorId}) async {
  var id = competitorId;
  if (id == null) {
    try {
      final data = await Api.instance.get('competitors', query: {'site_id': ?siteId});
      for (final c in asList(asMap(data)['competitors'])) {
        if (asMap(c)['host'] == host) id = asInt(asMap(c)['id']);
      }
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
      return;
    }
  }
  if (!context.mounted) return;
  if (id == null) {
    openFor(context, ref, '/competitors', siteId: siteId);
    return;
  }
  openFor(context, ref, '/competitors/$id', siteId: siteId);
}
