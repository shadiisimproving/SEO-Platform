import 'dart:convert';

import 'package:flutter/services.dart';

/// The app's words, the same way the web does it (design/mockups/mockup.js t()): the English sentence is the key, and
/// French comes from the web's own window.FR dictionaries, exported to assets/i18n/fr.json by tool/export_fr.cjs.
/// So every phrase reads the same in the app and on the web, in both languages.
class Words {
  static String lang = 'en';
  static Map<String, String> _fr = const {};

  static Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('assets/i18n/fr.json');
      _fr = (jsonDecode(raw) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      _fr = const {};
    }
  }

  static String t(String english) {
    if (lang != 'fr') return english;
    final f = _fr[english];
    return (f == null || f.isEmpty) ? english : f;
  }
}

/// Short form used everywhere: tr('Today').
String tr(String english) => Words.t(english);

/// tr() then fills {name} holes: trf('{n} days ago', {'n': 3}).
String trf(String english, Map<String, Object?> values) {
  var s = Words.t(english);
  values.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
  return s;
}
