import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import 'find_words.dart';

/// A suggestion's evidence (comp-list.js evidenceTable): the keywords it ranks on, their position and yours, and when and
/// with what each was checked. The web's table becomes rows; their page opens in the browser.
class EvidencePage extends StatelessWidget {
  const EvidencePage({super.key, required this.item, required this.host});
  final Map<String, dynamic> item;
  final String host;

  /// "#4", or ">10" when it wasn't in the results checked (COMP.pos).
  static String pos(num? n, num? depth) => n == null ? '>${Fmt.n(depth ?? 10)}' : '#${Fmt.pos(n)}';

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final domain = J(item['domain']).str ?? '';
    final rows = J(item['evidence']).list.map((e) => J(e).map).toList();
    final total = J(item['keywords']).integer ?? 0;
    String stamp(Map<String, dynamic> e) => '${e['engine'] ?? ''}|${e['tool'] ?? ''}|${Fmt.ago(J(e['checked_at']).str)}';
    final once = rows.length > 1 && rows.map(stamp).toSet().length == 1;
    String toolWords(Map<String, dynamic> e) => [J(e['tool']).str, J(e['engine']).str].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return DetailPage(
      title: J(item['display']).str ?? domain,
      sub: Row(
        children: [
          DomainLogo(domain, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text('${tr('Evidence')} · ${many(rows.length, '{n} keyword', '{n} keywords')}')),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Wrap(spacing: 14, children: [Who(tr('Their position')), Who(tr('Your position'), you: true)]),
        ),
        GrowingList<Map<String, dynamic>>(
          items: rows,
          row: (context, e, _) {
            final url = J(e['url']).str;
            final mine = J(e['my_position']).number;
            return RowTile(
              title: Row(
                children: [
                  Flexible(child: Text(J(e['keyword']).str ?? '')),
                  if ((J(e['location']).str ?? '').length == 2) Padding(padding: const EdgeInsets.only(left: 6), child: Flag(J(e['location']).str)),
                ],
              ),
              sub: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (url != null)
                    Text(
                      url.replaceFirst(RegExp(r'^https?://(www\.)?'), ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.blueText),
                    ),
                  if (!once && J(e['checked_at']).str != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          if (J(e['tool']).str != null) Padding(padding: const EdgeInsets.only(right: 5), child: BrandLogo(J(e['tool']).str!, size: 13)),
                          Text('${toolWords(e)} · ${Fmt.ago(J(e['checked_at']).str)}', style: TextStyle(color: c.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Pos(pos(J(e['position']).number, J(e['my_depth']).number), them: true, muted: e['position'] == null),
                  const SizedBox(width: 10),
                  _Pos(pos(mine, J(e['my_depth']).number), them: false, muted: mine == null),
                ],
              ),
              onTap: url == null ? null : () => openLink(url),
            );
          },
        ),
        if (total > rows.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(trf('First {n} shown.', {'n': Fmt.n(rows.length)}), style: TextStyle(color: c.muted, fontSize: 12.5)),
          ),
        if (once)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                if (J(rows.first['tool']).str != null) Padding(padding: const EdgeInsets.only(right: 6), child: BrandLogo(J(rows.first['tool']).str!, size: 14)),
                Expanded(
                  child: Text(
                    trf('All checked with {tool}, {when}.', {'tool': toolWords(rows.first), 'when': Fmt.ago(J(rows.first['checked_at']).str)}),
                    style: TextStyle(color: c.muted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
        if (rows.isEmpty) const Empty('—', icon: LucideIcons.inbox),
      ],
    );
  }
}

/// A position in its side's colour: purple for them, blue for you; grey when it wasn't found.
class _Pos extends StatelessWidget {
  const _Pos(this.text, {required this.them, this.muted = false});
  final String text;
  final bool them, muted;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      label: '${tr(them ? 'Their position' : 'Your position')}: $text',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: muted ? c.track : (them ? c.themPale : c.bluePale), borderRadius: BorderRadius.circular(8)),
        alignment: Alignment.center,
        child: Text(
          text,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: muted ? c.muted : (them ? c.themText : c.blueText), fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ),
    );
  }
}
