import 'package:material_ui/material_ui.dart';

import 'screens/admin.dart';
import 'screens/customer_home.dart';
import 'screens/servicer.dart';
import 'screens/sign_in.dart';
import 'state.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  session.restore();
  runApp(const ELaundryApp());
}

class ELaundryApp extends StatelessWidget {
  const ELaundryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => MaterialApp(
        // A new key per account drops every open page when someone signs in or out.
        key: ValueKey(session.account == null ? null : '${session.account!.email} ${session.account!.phone}'),
        title: 'eLaundrySewa',
        debugShowCheckedModeBanner: false,
        theme: appTheme(),
        home: _home(),
      ),
    );
  }

  Widget _home() {
    if (session.loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (session.startupError != null) {
      return Scaffold(body: ErrorNote(message: session.startupError!, onRetry: session.restore));
    }
    return switch (session.account?.role) {
      null => const SignInScreen(),
      'admin' => const AdminHome(),
      'servicer' => const ServicerHome(),
      _ => const CustomerHome(),
    };
  }
}
