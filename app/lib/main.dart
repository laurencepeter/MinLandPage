import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'src/api.dart';
import 'src/config.dart';
import 'src/controller.dart';
import 'src/prefs.dart';
import 'src/screens/home.dart';
import 'src/screens/login.dart';
import 'src/theme.dart';
import 'src/widgets/splash.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web: build the accessibility tree up front so screen readers work without extra activation.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();

  final prefs = await Prefs.load();
  final controller = HubController(api: HubApi(AppConfig.hubBase), prefs: prefs);
  runApp(HubApp(controller: controller));
  controller.start();
}

class HubApp extends StatelessWidget {
  const HubApp({super.key, required this.controller});
  final HubController controller;

  @override
  Widget build(BuildContext context) {
    final prefs = controller.prefs;
    return AppScope(
      controller: controller,
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, prefs]),
        builder: (context, _) => MaterialApp(
          title: controller.branding.ministryName.isEmpty ? 'RDLG Apps' : 'RDLG Apps · ${controller.branding.ministryName}',
          debugShowCheckedModeBanner: false,
          themeMode: prefs.themeMode,
          theme: buildTheme(Brightness.light, prefs),
          darkTheme: buildTheme(Brightness.dark, prefs),
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final systemScale = mq.textScaler.scale(1);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear((systemScale * prefs.textScale).clamp(1.0, 3.0)),
                disableAnimations: prefs.reduceMotion || mq.disableAnimations,
              ),
              child: SplashGate(
                ready: controller.phase != Phase.loading,
                reduceMotion: prefs.reduceMotion,
                subtitle: controller.branding.ministryName.isEmpty ? 'Single sign-on' : controller.branding.ministryName,
                child: child!,
              ),
            );
          },
          home: switch (controller.phase) {
            Phase.loading => const SizedBox.shrink(), // covered by SplashGate
            Phase.signedOut => const LoginScreen(),
            Phase.signedIn => const HomeShell(),
          },
        ),
      ),
    );
  }
}
