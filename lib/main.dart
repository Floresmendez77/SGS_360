// lib/main.dart
// Punto de entrada: conecta a Supabase y abre la aplicación.
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/supabase.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await iniciarSupabase();
  runApp(const SgsApp());
}
