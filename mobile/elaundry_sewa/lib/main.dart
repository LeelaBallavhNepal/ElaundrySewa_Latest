import 'package:material_ui/material_ui.dart';

import 'screens/admin.dart';
import 'screens/customer_home.dart';
import 'screens/landing.dart';
import 'screens/servicer.dart';
import 'splash.dart';
import 'state.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  listenForNativeSplash();
  session.restore();
  runApp(const ELaundryApp());
}

class ELaundryApp extends StatelessWidget {
  const ELaundryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      // The splash lies over the app while it starts, and fades once the account is loaded.
      builder: (context, _) => SplashGate(
        ready: !session.loading,
        child: MaterialApp(
          // A new key per account drops every open page when someone signs in or out.
          key: ValueKey(session.account == null ? null : '${session.account!.email} ${session.account!.phone}'),
          title: 'eLaundrySewa',
          debugShowCheckedModeBanner: false,
          theme: appTheme(),
          home: _home(),
        ),
      ),
    );
  }

  Widget _home() {
    if (session.loading) return const BrandLoader();
    if (session.startupError != null) return StartupProblem(message: session.startupError!, onRetry: session.restore);
    return switch (session.account?.role) {
      null => const LandingScreen(),
      'admin' => const AdminHome(),
      'servicer' => const ServicerHome(),
      _ => const CustomerHome(),
    };
  }
}
