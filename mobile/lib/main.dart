import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api.dart';
import 'core/server.dart';
import 'core/state.dart';
import 'i18n/words.dart';
import 'shell/router.dart';
import 'theme/theme.dart';

Future<void> main() async {
  usePathUrlStrategy(); // /app/keywords, not /app/#/keywords: notifications and shared links open the right screen
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await Server.load(prefs);
  await Words.load();
  await initializeDateFormatting('fr_FR');
  await initializeDateFormatting('en_GB');
  await Api.instance.init();
  runApp(ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs)], child: const SeoApp()));
}

class SeoApp extends ConsumerWidget {
  const SeoApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return MaterialApp.router(
      key: ValueKey(lang), // a new language redraws every screen with its words
      title: 'SEO Command Center',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(C.light, Brightness.light),
      darkTheme: buildTheme(C.dark, Brightness.dark),
      themeMode: ref.watch(themeProvider),
      locale: Locale(lang),
      supportedLocales: const [Locale('en'), Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
