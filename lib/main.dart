import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/time/server_clock.dart';

/// Entry point: read the configuration, connect to Supabase, start the app.
Future<void> main() async {
  // Needed before using plugins (Supabase stores the session on the device).
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();

  if (config.isValid) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseKey,
      // Every Supabase response gives the server's time to ServerClock,
      // so expiry never depends on the phone's clock (NFR-11).
      httpClient: ServerTimeHttpClient(ServerClock.instance),
    );
  }

  runApp(ParkEasyApp(config: config));
}
