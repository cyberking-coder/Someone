import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../shared/widgets/widgets.dart';
import 'router.dart';

class SomeoneApp extends ConsumerWidget {
  const SomeoneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'someone.',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => EnvironmentBanner(child: child ?? const SizedBox.shrink()),
    );
  }
}
