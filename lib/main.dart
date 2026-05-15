import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_screen.dart'; // We will create this next

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize the Supabase connection
  await Supabase.initialize(
    url: 'https://dijfrhfmmxbvzfqpvlvf.supabase.co', // Replace with your URL
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImRpamZyaGZtbXhidnpmcXB2bHZmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzg1OTE5MDgsImV4cCI6MjA5NDE2NzkwOH0.cJ-6WTAYQShYgXuwdaUT4R_UY66UKZKnQI_-Gb66B8I', // Replace with your Anon Key
  );

  runApp(const NexusApp());
}

class NexusApp extends StatelessWidget {
  const NexusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nexus',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const AuthScreen(),
    );
  }
}