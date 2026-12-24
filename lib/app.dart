import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/router/app_router.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';

class PlugAiApp extends ConsumerWidget {
  const PlugAiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final router = ref.watch(appRouterProvider);

    final (themeMode, darkTheme) = switch (settings.themeOption) {
      AppThemeOption.light => (ThemeMode.light, AppTheme.dark()),
      AppThemeOption.dark => (ThemeMode.dark, AppTheme.dark()),
      AppThemeOption.amoled => (ThemeMode.dark, AppTheme.amoled()),
      AppThemeOption.system => (ThemeMode.system, AppTheme.dark()),
    };

    return MaterialApp.router(
      title: 'PlugAI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
