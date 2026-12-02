// lib/features/auth/auth_service.dart
// Inicio y cierre de sesión, y lectura del perfil propio en `usuarios`.
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errores.dart';
import '../../core/supabase.dart';

class Perfil {
  final String nombreCompleto;
  final String rol;
  final String? regionId;
  final bool activo;

  const Perfil({
    required this.nombreCompleto,
    required this.rol,
    required this.regionId,
    required this.activo,
  });

  factory Perfil.desdeFila(Map<String, dynamic> f) => Perfil(
    nombreCompleto: '${f['nombre_completo'] ?? ''}',
    rol: '${f['rol'] ?? ''}',
    regionId: f['region_id']?.toString(),
    activo: f['activo'] == true,
  );

  static const _nombresRol = {
    'supervisor': 'Supervisor',
    'jefe_regional': 'Jefe regional',
    'monitoreo': 'Monitoreo',
    'jefe_operaciones': 'Jefe de operaciones',
    'gerencia': 'Gerencia',
    'rrhh': 'RRHH',
    'administracion': 'Administración',
  };

  String get rolLegible => _nombresRol[rol] ?? rol;
}

class AuthService {
  AuthService._();
  static final instancia = AuthService._();

  /// Mensaje para mostrar en la pantalla de login después de un cierre de
  /// sesión forzado (por ejemplo, usuario inactivo).
  final avisoLogin = ValueNotifier<String?>(null);

  /// Correo sintético: código en minúsculas + "@sgs.local".
  static String correoDeCodigo(String codigo) =>
      '${codigo.trim().toLowerCase()}@sgs.local';

  Future<void> entrar({
    required String codigo,
    required String contrasena,
  }) async {
    if (codigo.trim().isEmpty || contrasena.isEmpty) {
      throw const AvisoUsuario('Escribe tu código y tu contraseña.');
    }
    try {
      await supabase.auth.signInWithPassword(
        email: correoDeCodigo(codigo),
        password: contrasena,
      );
    } on AuthRetryableFetchException {
      throw const AvisoUsuario(
        'No se pudo conectar. Revisa tu internet e intenta de nuevo.',
      );
    } on AuthException catch (e) {
      // No se registran credenciales ni tokens; solo se traduce el error.
      if (e.code == 'invalid_credentials' ||
          e.message == 'Invalid login credentials') {
        throw const AvisoUsuario('Código o contraseña incorrectos.');
      }
      throw AvisoUsuario('No se pudo iniciar sesión: ${e.message}');
    }
  }

  /// Lee la fila propia de `usuarios`. Devuelve null si no existe.
  Future<Perfil?> cargarPerfil() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return null;
    final fila = await supabase
        .from('usuarios')
        .select('nombre_completo, rol, region_id, activo')
        .eq('id', uid)
        .maybeSingle();
    return fila == null ? null : Perfil.desdeFila(fila);
  }

  Future<void> salir({String? aviso}) async {
    avisoLogin.value = aviso;
    await supabase.auth.signOut();
  }
}
