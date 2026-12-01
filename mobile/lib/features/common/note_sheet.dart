import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/sheets.dart';

/// What a note is about (POST /api/notes, seo/web/competitors_api.py): scope is one of page, section, keyword, competitor,
/// domain, day, task, screen, site, all — with the matching field filled.
class NoteAbout {
  const NoteAbout(this.scope, {this.label, this.siteId, this.pageUrl, this.keyword, this.competitorId, this.domain, this.day, this.screen, this.taskId});
  final String scope;
  final String? label; // shown at the top of the sheet: "/tarifs", "“visa dubai”"
  final int? siteId, competitorId, taskId;
  final String? pageUrl, keyword, domain, day, screen;

  Map<String, Object?> body(String text) => {
        'scope': scope,
        'body': text,
        if (siteId != null) 'site_id': siteId,
        if (pageUrl != null) 'page_url': pageUrl,
        if (keyword != null) 'keyword': keyword,
        if (competitorId != null) 'competitor_id': competitorId,
        if (domain != null) 'domain': domain,
        if (day != null) 'day': day,
        if (screen != null) 'screen': screen,
        if (taskId != null) 'task_id': taskId,
      };
}

/// "Add a note", everywhere: one text box about what's on screen. Returns true when it was saved.
Future<bool> showAddNote(BuildContext context, WidgetRef ref, NoteAbout about) async {
  final field = TextEditingController();
  final saved = await openSheet<bool>(context, title: tr('Add a note'), builder: (ctx) {
    final c = C.of(ctx);
    var busy = false;
    String? error;
    return StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (about.label != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('${tr('About')}: ${about.label}', style: TextStyle(color: c.text2, fontSize: 13))),
          TextField(controller: field, autofocus: true, minLines: 4, maxLines: 10, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tr('Write the note'))),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: TextStyle(color: c.down))),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (field.text.trim().isEmpty) return;
                    set(() => busy = true);
                    try {
                      final site = about.siteId ?? ref.read(siteProvider);
                      final body = NoteAbout(about.scope, siteId: site, pageUrl: about.pageUrl, keyword: about.keyword, competitorId: about.competitorId, domain: about.domain, day: about.day, screen: about.screen, taskId: about.taskId).body(field.text.trim());
                      await Api.instance.post('notes', body);
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } on ApiError catch (e) {
                      set(() {
                        busy = false;
                        error = e.message;
                      });
                    }
                  },
            child: Text(tr('Save note')),
          ),
        ]));
  });
  if (saved == true && context.mounted) toast(context, tr('Note saved'));
  return saved == true;
}
