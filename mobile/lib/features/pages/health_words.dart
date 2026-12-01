/// The health test's plain words, the same as design/mockups/health.js (and seo/health/audit.py).
const checkWords = {
  'broken_pages': 'Error pages', 'broken_links': 'Broken links', 'server_errors': 'Server errors',
  'noindex': 'Hidden from search engines', 'canonical_elsewhere': 'Canonical points elsewhere', 'no_title': 'No title',
  'duplicate_title': 'Duplicate titles', 'no_h1': 'No main heading (H1)', 'many_h1': 'Several main headings',
  'no_meta': 'No meta description', 'duplicate_meta': 'Duplicate meta descriptions', 'images_no_alt': 'Images missing alt text',
  'almost_no_text': 'Almost no text', 'redirect_chains': 'More than 2 redirects', 'slow_pages': 'Slower than 5 seconds', 'robots_blocked': 'Blocked by robots.txt',
  'sitemap_missing': 'No sitemap found', 'sitemap_unreachable': "Sitemap can't be reached", 'sitemap_invalid': "Sitemap isn't valid XML",
  'sitemap_too_big': 'Sitemap over 50,000 pages or 50 MB', 'sitemap_not_in_robots': 'Sitemap not named in robots.txt',
  'listed_broken': 'Listed pages that give an error', 'listed_redirect': 'Listed pages that redirect', 'listed_noindex': 'Listed pages hidden from search engines',
  'listed_blocked': 'Listed pages blocked by robots.txt', 'listed_canonical': 'Listed pages whose canonical points elsewhere',
  'sitemap_missing_pages': 'Important pages missing from the sitemap', 'lastmod_future': 'Dates in the future', 'lastmod_same': 'Every page has the same date',
};

const siteWords = {
  'start_page_down': "Start page didn't load", 'start_page_noindex': 'Start page hidden from search engines', 'ssl_expired': 'Certificate expired',
  'ssl_expiring': 'Certificate expires within 14 days', 'ssl_error': "Certificate couldn't be verified",
};

const severityWords = {'crit': 'Critical', 'warn': 'Warning', 'info': 'Info'};

/// What to do about each finding, in a line.
const fixWords = {
  'broken_pages': 'Restore them, or redirect to the closest page.',
  'broken_links': 'Fix or remove each link.',
  'server_errors': 'Have the server error log checked.',
  'noindex': 'Remove noindex if they should be found.',
  'canonical_elsewhere': 'Unless intended, point each page to itself.',
  'no_title': 'Write a title for each page.',
  'duplicate_title': 'Give each page its own title.',
  'no_h1': 'Add one main heading to each page.',
  'many_h1': 'Keep one main heading; make the rest subheadings.',
  'no_meta': 'Write a meta description for each page.',
  'duplicate_meta': 'Give each page its own meta description.',
  'images_no_alt': 'Describe each image in its alt text.',
  'almost_no_text': 'Add useful text, or noindex these pages.',
  'redirect_chains': 'Link straight to the final address.',
  'slow_pages': 'Check images and scripts, then hosting.',
  'robots_blocked': "Search engines can't read these. If one should be found, remove its Disallow line in robots.txt. Not scored.",
  'start_page_down': 'Check the hosting first.',
  'start_page_noindex': 'Remove its noindex, unless the site should stay hidden.',
  'robots_down': 'Have robots.txt fixed.',
  'ssl_expired': 'Renew the certificate now.',
  'ssl_expiring': 'Renew it, or check auto-renewal is on.',
  'ssl_error': 'Have the host check the certificate.',
  'sitemap_missing': 'Create a sitemap, then name it in robots.txt.',
  'sitemap_unreachable': 'Make the sitemap address answer, or fix it in robots.txt.',
  'sitemap_invalid': 'Have the sitemap rebuilt by the site or its SEO plugin.',
  'sitemap_too_big': 'Split it into smaller sitemaps under one index file.',
  'sitemap_not_in_robots': 'Add a Sitemap: line to robots.txt. Not scored.',
  'listed_broken': 'Take them out of the sitemap, or bring the pages back.',
  'listed_redirect': 'List the address each one goes to instead.',
  'listed_noindex': 'Take them out of the sitemap, or remove noindex.',
  'listed_blocked': 'Take them out of the sitemap, or allow them in robots.txt.',
  'listed_canonical': 'List the canonical address instead.',
  'sitemap_missing_pages': 'Add these pages to the sitemap.',
  'lastmod_future': 'Each date should be when its page last changed. Not scored.',
  'lastmod_same': 'Give each page the date it last changed. Not scored.',
};

/// The who and the why behind a fix (the web's hover tips).
const fixTips = {
  'server_errors': 'Ask whoever runs the server. These pages can vanish from search while the errors last.',
  'start_page_down': 'Nothing else on the site can be read while the start page is down.',
  'robots_down': 'Ask whoever runs the server. Search engines stay away until robots.txt answers.',
  'ssl_expired': 'Browsers are warning visitors away.',
};

const smFileCodes = {'sitemap_missing', 'sitemap_unreachable', 'sitemap_invalid', 'sitemap_too_big', 'sitemap_not_in_robots'};

const smWhy = {
  'gone': 'Not found', 'server_error': 'Server error', 'network_error': 'No answer', 'robots': 'Blocked by robots.txt', 'blocked': 'Refused us',
  'http_error': 'Error answer', 'too_many_redirects': 'Too many redirects', 'left_scope': 'Goes to another site', 'refused': 'Not allowed', 'redirect': 'Redirects', 'not_modified': 'No content',
};

const wholeSiteWords = 'Reads every page, about 3 seconds each: 1,000 pages take about an hour.';
const budgetPauseWords = "Paused: today's request budget is used up. Resumes tomorrow.";

/// An alert's title: the server writes it in English; French is built from what the alert says (health.js frenchTitle).
String alertTitle(Map<String, Object?> a, String lang, String Function(String) tr) {
  final title = '${a['title'] ?? ''}';
  if (lang != 'fr') return title;
  final d = a['detail'] is Map ? (a['detail'] as Map).cast<String, Object?>() : const <String, Object?>{};
  final host = a['host'] ?? '';
  final site = d['site'] is List && (d['site'] as List).isNotEmpty ? '${(d['site'] as List).first}' : null;
  switch (a['kind']) {
    case 'health_drop':
      return '$host : la santé est passée de ${d['before']} à ${d['after']}';
    case 'health_low':
      return '$host : la santé est basse, à ${d['after']}';
    case 'health_site':
      if (site != null) {
        final w = tr(siteWords[site] ?? site);
        return '$host : ${w.isEmpty ? w : w[0].toLowerCase() + w.substring(1)}';
      }
    case 'health_failed':
      return "$host : le test de santé n'a pas pu se terminer";
    case 'uptime_down':
      return d['state'] == 'back' ? '$host a été hors ligne ${d['minutes']} min et répond de nouveau' : '$host est hors ligne';
    case 'ssl_expiry':
      return d['state'] == 'expired' ? '$host : le certificat de sécurité a expiré' : '$host : le certificat de sécurité expire le ${d['expires']}';
    case 'domain_expiry':
      return d['state'] == 'expired' ? '$host : le nom de domaine a expiré' : '$host : le nom de domaine expire le ${d['expires']}';
  }
  return title;
}
