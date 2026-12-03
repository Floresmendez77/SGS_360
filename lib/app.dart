// lib/app.dart
// Aplicación y "puerta de sesión": sin sesión → login; con sesión → se lee el
// perfil propio y se elige la pantalla según el rol.
// La sesión queda guardada en el celular y en el navegador (supabase_flutter
// la persiste; en web usa el almacenamiento local y sobrevive al refrescar).
// En la web, el supervisor y el jefe regional ven "Este rol trabaja desde la
// app del celular" (Paso 17).
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/errores.dart';
import 'core/marca.dart';
import 'core/plataforma.dart';
import 'core/responsivo.dart';
import 'core/supabase.dart';
import 'core/tema.dart';
import 'features/administracion/panel_administracion_page.dart';
import 'features/auth/auth_service.dart';
import 'features/auth/login_page.dart';
import 'features/gerencia/panel_gerencia_page.dart';
import 'features/monitoreo/panel_monitoreo_page.dart';
import 'features/panel/panel_construccion_page.dart';
import 'features/panel/solo_celular_page.dart';
import 'features/rondas/panel_jefe_regional_page.dart';
import 'features/rrhh/panel_rrhh_page.dart';
import 'features/supervisor/ruta_page.dart';

class SgsApp extends StatelessWidget {
  const SgsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SGS Controlador 360',
      debugShowCheckedModeBanner: false,
      theme: temaClaro(),
      darkTheme: temaOscuro(),
      builder: (context, child) => MarcoPagina(child: child!),
      home: const PuertaSesion(),
    );
  }
}

class PuertaSesion extends StatelessWidget {
  const PuertaSesion({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final sesion = snapshot.data?.session ?? supabase.auth.currentSession;
        if (sesion == null) return const LoginPage();
        // La clave por usuario evita reutilizar el perfil de otra sesión.
        return _Inicio(key: ValueKey(sesion.user.id));
      },
    );
  }
}

/// Lee el perfil y decide la pantalla según el rol.
class _Inicio extends StatefulWidget {
  const _Inicio({super.key});

  @override
  State<_Inicio> createState() => _InicioState();
}

class _InicioState extends State<_Inicio> {
  final _auth = AuthService.instancia;
  Perfil? _perfil;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final perfil = await _auth.cargarPerfil();
      if (!mounted) return;
      if (perfil == null) {
        await _auth.salir(
          aviso:
              'Tu usuario no tiene perfil registrado. '
              'Comunícate con tu jefe.',
        );
        return;
      }
      if (!perfil.activo) {
        await _auth.salir(
          aviso: 'Tu usuario está inactivo. Comunícate con tu jefe.',
        );
        return;
      }
      setState(() => _perfil = perfil);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final perfil = _perfil;
    if (perfil != null) {
      if (rolBloqueadoEnWeb(perfil.rol)) return SoloCelularPage(perfil: perfil);
      return switch (perfil.rol) {
        'supervisor' => RutaPage(perfil: perfil),
        'monitoreo' || 'jefe_operaciones' => PanelMonitoreoPage(perfil: perfil),
        'rrhh' => PanelRrhhPage(perfil: perfil),
        'gerencia' => PanelGerenciaPage(perfil: perfil),
        'administracion' => PanelAdministracionPage(perfil: perfil),
        'jefe_regional' => PanelJefeRegionalPage(perfil: perfil),
        _ => PanelConstruccionPage(perfil: perfil),
      };
    }
    return Scaffold(
      body: Center(
        child: _error == null
            ? const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LogoSgs(tamano: 120),
                  SizedBox(height: 24),
                  CircularProgressIndicator(),
                ],
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LogoSgs(tamano: 72),
                    const SizedBox(height: 16),
                    const Text('No se pudo leer tu perfil.'),
                    const SizedBox(height: 8),
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _cargar,
                      child: const Text('Reintentar'),
                    ),
                    TextButton(
                      onPressed: () => _auth.salir(),
                      child: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
