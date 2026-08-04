import 'package:flutter/material.dart';
import 'package:nexus/app/nexus_app.dart';
import 'package:nexus/app/theme_controller.dart';
import 'package:nexus/core/config/supabase_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SupabaseConfig.validate();

  // Initialize the Supabase connection
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  final themeController = await ThemeController.load();
  runApp(NexusApp(themeController: themeController));
}
