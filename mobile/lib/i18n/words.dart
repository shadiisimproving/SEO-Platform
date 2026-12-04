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

/// "Done" as finished / close-this (Terminé). The web's shared dictionary gives "Done" the Backlinks section's French
/// ("Réalisés"), so buttons and task states that mean finished use this instead (as tasks.js columnWord does).
String doneWord() => Words.lang == 'fr' ? 'Terminé' : 'Done';

/// A Google update's name as Google's status page gives it (always English: "March 2025 core update", "Spam update").
/// In French: the dictionary first, else Google's own French pattern ("Mise à jour principale de mars 2025").
String googleUpdateName(String name) {
  if (Words.lang != 'fr' || name.isEmpty) return name;
  final known = Words.t(name);
  if (known != name) return known;
  const months = ['january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december'];
  const mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
  const kinds = {
    'core': 'Mise à jour principale',
    'spam': 'Mise à jour contre le spam',
    'helpful content': 'Mise à jour du contenu utile',
    'reviews': 'Mise à jour des avis',
    'review': 'Mise à jour des avis',
    'link spam': 'Mise à jour contre le spam de liens',
  };
  final m = RegExp(r'^(?:(\w+)\s+)?(\d{4})?\s*(link spam|helpful content|core|spam|reviews?)\s+update$', caseSensitive: false).firstMatch(name.trim());
  if (m == null) return name;
  final kind = kinds[m.group(3)!.toLowerCase()]!;
  final month = months.indexOf((m.group(1) ?? '').toLowerCase());
  final year = m.group(2);
  if (month >= 0) return '$kind de ${mois[month]}${year == null ? '' : ' $year'}';
  if (year != null) return '$kind $year';
  return m.group(1) == null ? kind : name;
}

/// "Label: value" with French spacing ("Site : site-one.example").
String labelled(String label, String value) => Words.lang == 'fr' ? '$label : $value' : '$label: $value';
