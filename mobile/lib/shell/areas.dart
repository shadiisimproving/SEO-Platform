import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The app's areas and their tabs, the same map as the web's new menu (design/mockups/new-menu.js), laid out for a phone:
/// four areas sit in the bottom bar, the others under More.
class Area {
  const Area(this.id, this.label, this.icon, this.tabs);
  final String id, label;
  final IconData icon;
  final List<AreaTab> tabs;
}

class AreaTab {
  /// [section] is the access key that opens it (seo/accounts/access.py).
  const AreaTab(this.id, this.label, this.section);
  final String id, label, section;
}

const areas = <Area>[
  Area('today', 'Today', LucideIcons.layoutDashboard, [AreaTab('today', 'Today', 'today')]),
  Area('keywords', 'Keywords', LucideIcons.keyRound, [
    AreaTab('positions', 'Positions', 'keywords'),
    AreaTab('check', 'Check any keyword', 'competitors'),
    AreaTab('ai-watch', 'AI Overview watch', 'competitors'),
  ]),
  Area('competitors', 'Competitors', LucideIcons.crosshair, [AreaTab('competitors', 'Competitors', 'competitors')]),
  Area('work', 'Work', LucideIcons.squareCheckBig, [
    AreaTab('tasks', 'Tasks', 'tasks'),
    AreaTab('notes', 'Notes', 'notes'),
    AreaTab('resources', 'Resources', 'resources'),
    AreaTab('social', 'Social', 'social'),
  ]),
  // Under More
  Area('traffic', 'Traffic', LucideIcons.activity, [AreaTab('channels', 'Channels', 'channels'), AreaTab('leads', 'Leads', 'conversions')]),
  Area('search', 'Search', LucideIcons.search, [AreaTab('overview', 'Overview', 'overview'), AreaTab('insights', 'Insights', 'insights')]),
  Area('pages', 'Pages', LucideIcons.layers, [
    AreaTab('pages', 'Pages', 'pages'),
    AreaTab('content', 'Content', 'content'),
    AreaTab('map', 'Site map', 'map'),
    AreaTab('health', 'Site health', 'health'),
  ]),
  Area('links', 'Links', LucideIcons.link2, [AreaTab('backlinks', 'Backlinks', 'backlinks'), AreaTab('gaps', 'Link gaps', 'competitors')]),
  Area('ai', 'AI search', LucideIcons.sparkles, [AreaTab('ai', 'AI search', 'ai')]),
];

Area areaById(String id) => areas.firstWhere((a) => a.id == id);
const moreAreas = ['traffic', 'search', 'pages', 'links', 'ai'];
