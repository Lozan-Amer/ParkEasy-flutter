import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../home/home_screen.dart';
import 'login_screen.dart';

/// Decides which screen to show: logged in → HomeScreen (S-2),
/// logged out → LoginScreen (S-1).
///
/// It listens to Supabase's auth stream, so after Lozan's login or logout
/// code runs, this widget switches screens by itself. Her screens do not
/// need to navigate to the map or back (NFR-3: no data without login).
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.config});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;

    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        // currentSession is up to date even before the first stream event.
        final session = auth.currentSession;
        if (session == null) {
          return LoginScreen(config: config);
        }
        return HomeScreen(config: config);
      },
    );
  }
}
