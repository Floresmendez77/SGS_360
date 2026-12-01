// lib/core/supabase.dart
// Conexión a Supabase. Solo se usa la publishable key (pública).
// Las reglas de acceso las aplica el servidor (RLS y funciones).
import 'package:supabase_flutter/supabase_flutter.dart';

const _supabaseUrl = 'https://juwfvriafvvuimdtsfvm.supabase.co';
const _publishableKey = 'sb_publishable_TjHhVMptnGLoNM-rtDU_0A_Fh1a166C';

Future<void> iniciarSupabase() {
  return Supabase.initialize(
    url: _supabaseUrl,
    publishableKey: _publishableKey,
  );
}

SupabaseClient get supabase => Supabase.instance.client;
