import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/exsy_palette.dart';
import 'data/app_providers.dart';
import 'router.dart';

class ExsyApp extends ConsumerWidget {
  const ExsyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final mode = ref.watch(themeModeProvider).value ?? ThemeMode.light;

    return MaterialApp.router(
      title: 'exsy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      routerConfig: router,
      // Older code names its colours without a context, so tell it which
      // mode is on screen, and rebuild everything when that changes.
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        ExsyPalette.use(brightness);
        return KeyedSubtree(
          key: ValueKey(brightness),
          child: child ?? const SizedBox(),
        );
      },
    );
  }
}
