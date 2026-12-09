import 'package:cloudcli_mobile/core/theme.dart';
import 'package:cloudcli_mobile/screens/login_screen.dart';
import 'package:cloudcli_mobile/screens/projects_screen.dart';
import 'package:cloudcli_mobile/screens/splash_screen.dart';
import 'package:cloudcli_mobile/state/auth_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class CloudCliApp extends StatelessWidget {
  const CloudCliApp({super.key});

  @override
  Widget build(BuildContext context) {
    final phase = context.select<AuthController, AuthPhase>(
      (auth) => auth.phase,
    );

    return MaterialApp(
      title: 'CloudCLI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: switch (phase) {
        AuthPhase.booting => const SplashScreen(),
        AuthPhase.loggedOut => const LoginScreen(),
        AuthPhase.loggedIn => const ProjectsScreen(),
      },
    );
  }
}
