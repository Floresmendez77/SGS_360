import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'pantalla_supervisor.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://juwfvriafvvuimdtsfvm.supabase.co',
    publishableKey: 'sb_publishable_TjHhVMptnGLoNM-rtDU_0A_Fh1a166C',
  );
  runApp(const MyApp());
}

SupabaseClient get supabase => Supabase.instance.client;

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SGS Controlador 360',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B3D91)),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}

/// Decide qué pantalla mostrar: login si no hay sesión, inicio si la hay.
/// La sesión se guarda sola en el celular: al reabrir la app sigue iniciada.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? supabase.auth.currentSession;
        if (session == null) {
          return const LoginPage();
        }
        return const HomePage();
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _codigoCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _cargando = false;
  bool _verPass = false;
  String? _error;

  @override
  void dispose() {
    _codigoCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    final codigo = _codigoCtrl.text.trim().toLowerCase();
    final pass = _passCtrl.text;

    if (codigo.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Escribe tu código y tu contraseña');
      return;
    }

    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      await supabase.auth.signInWithPassword(
        email: '$codigo@sgs.local',
        password: pass,
      );
      // Si todo sale bien, AuthGate cambia solo a la pantalla de inicio.
    } on AuthException {
      if (mounted) {
        setState(() => _error = 'Código o contraseña incorrectos');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo conectar. Revisa tu internet');
      }
    } finally {
      if (mounted) {
        setState(() => _cargando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.security, size: 72),
                  const SizedBox(height: 12),
                  Text(
                    'SGS Controlador 360',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _codigoCtrl,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Código (ejemplo: SUP001)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passCtrl,
                    obscureText: !_verPass,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _cargando ? null : _entrar(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _verPass ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () => setState(() => _verPass = !_verPass),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _cargando ? null : _entrar,
                    child: _cargando
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Entrar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<Map<String, dynamic>?> _perfil;

  static const _roles = {
    'supervisor': 'Supervisor',
    'jefe_regional': 'Jefe regional',
    'monitoreo': 'Monitoreo',
    'jefe_operaciones': 'Jefe de operaciones',
    'gerencia': 'Gerencia',
    'rrhh': 'RRHH',
  };

  @override
  void initState() {
    super.initState();
    _perfil = _cargarPerfil();
  }

  Future<Map<String, dynamic>?> _cargarPerfil() async {
    final uid = supabase.auth.currentUser!.id;
    return supabase
        .from('usuarios')
        .select('nombre_completo, codigo_empleado, rol')
        .eq('id', uid)
        .maybeSingle();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SGS Controlador 360'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: Center(
        child: FutureBuilder<Map<String, dynamic>?>(
          future: _perfil,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const CircularProgressIndicator();
            }
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudo leer tu perfil:\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              );
            }
            final perfil = snapshot.data;
            if (perfil == null) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Tu usuario entró, pero no tiene perfil en la tabla usuarios.',
                  textAlign: TextAlign.center,
                ),
              );
            }
            final rol = _roles[perfil['rol']] ?? '${perfil['rol']}';
           if (perfil['rol'] == 'supervisor') {
              return const PantallaSupervisor();
            }
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Hola, ${perfil['nombre_completo']}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text('Código: ${perfil['codigo_empleado']}'),
                  Text('Rol: $rol'),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}