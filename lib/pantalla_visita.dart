// lib/pantalla_visita.dart
// A3: visita en curso. Lista los guardias asignados hoy, permite marcar
// AUSENTE (presente requiere cámara: próximo bloque) y terminar la visita.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Fecha de hoy en Honduras (UTC-6, sin horario de verano), formato yyyy-MM-dd.
String hoyHonduras() {
  final t = DateTime.now().toUtc().subtract(const Duration(hours: 6));
  final m = t.month.toString().padLeft(2, '0');
  final d = t.day.toString().padLeft(2, '0');
  return '${t.year}-$m-$d';
}

class PantallaVisita extends StatefulWidget {
  final String visitaId;
  final String puestoId;
  final String puestoNombre;

  const PantallaVisita({
    super.key,
    required this.visitaId,
    required this.puestoId,
    required this.puestoNombre,
  });

  @override
  State<PantallaVisita> createState() => _PantallaVisitaState();
}

class _PantallaVisitaState extends State<PantallaVisita> {
  final _db = Supabase.instance.client;

  List<Map<String, dynamic>> _filas = [];
  bool _cargando = true;
  bool _ocupado = false;
  String? _errorCarga;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  String _hora(dynamic h) {
    final s = '${h ?? ''}';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  String _etiqueta(String? estado) {
    switch (estado) {
      case 'asistio':
        return 'Presente';
      case 'tardo':
        return 'Presente (tarde)';
      case 'no_asistio':
        return 'Ausente';
      default:
        return 'Sin marcar';
    }
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final hoy = hoyHonduras();

      // Asignaciones vigentes hoy en este puesto.
      final asign = await _db
          .from('asignaciones_guardia')
          .select('id, guardia_id, hora_entrada, hora_salida')
          .eq('puesto_id', widget.puestoId)
          .lte('fecha_inicio', hoy)
          .or('fecha_fin.is.null,fecha_fin.gte.$hoy')
          .order('hora_entrada', ascending: true);

      final filas = <Map<String, dynamic>>[];
      if (asign.isNotEmpty) {
        final guardiaIds = asign.map((a) => a['guardia_id'] as String).toList();
        final asignIds = asign.map((a) => a['id'] as String).toList();

        final guardias = await _db
            .from('guardias')
            .select('id, nombre_completo, activo')
            .inFilter('id', guardiaIds);

        // Asistencias de HOY por asignación (igual que cuenta la base al terminar).
        final asist = await _db
            .from('asistencias')
            .select('asignacion_id, estado')
            .inFilter('asignacion_id', asignIds)
            .eq('fecha', hoy);

        final porGuardia = {for (final g in guardias) g['id'] as String: g};
        final estadoPorAsign = {
          for (final a in asist) a['asignacion_id'] as String: a['estado'] as String
        };

        for (final a in asign) {
          final g = porGuardia[a['guardia_id']];
          filas.add({
            'asignacion_id': a['id'],
            'nombre': g?['nombre_completo'] ?? '(guardia no visible)',
            'activo': g?['activo'] ?? true,
            'entrada': _hora(a['hora_entrada']),
            'salida': _hora(a['hora_salida']),
            'estado': estadoPorAsign[a['id']],
          });
        }
      }
      _filas = filas;
    } on PostgrestException catch (e) {
      _errorCarga = e.message;
    } catch (e) {
      _errorCarga = 'No se pudo cargar la visita: $e';
    }
    if (mounted) setState(() => _cargando = false);
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<bool> _confirmar(String titulo, String texto) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    return r ?? false;
  }

  Future<void> _marcarAusente(Map<String, dynamic> fila) async {
    final ok = await _confirmar(
      'Marcar ausente',
      '¿Marcar a ${fila['nombre']} como AUSENTE?\n\n'
          'Por ahora no se puede deshacer desde la app.',
    );
    if (!ok || !mounted) return;

    setState(() => _ocupado = true);
    try {
      await _db.rpc('registrar_asistencia', params: {
        'p_visita_id': widget.visitaId,
        'p_asignacion_id': fila['asignacion_id'],
        'p_presente': false,
      });
      if (mounted) _aviso('Ausente registrado.');
    } on PostgrestException catch (e) {
      if (mounted) _aviso(e.message);
    } catch (e) {
      if (mounted) _aviso('Error: $e');
    }
    if (mounted) setState(() => _ocupado = false);
    await _cargar();
  }

  Future<void> _terminar() async {
    setState(() => _ocupado = true);
    try {
      await _db.rpc('terminar_visita', params: {'p_visita_id': widget.visitaId});

      final v = await _db
          .from('visitas')
          .select('estado, minutos_permanencia')
          .eq('id', widget.visitaId)
          .single();

      if (!mounted) return;
      final estado = v['estado'] == 'completa' ? 'COMPLETA' : 'INCOMPLETA';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Visita terminada'),
          content: Text(
              'Quedó $estado.\nPermanencia: ${v['minutos_permanencia']} min.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Aceptar'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
      return;
    } on PostgrestException catch (e) {
      if (mounted) _aviso(e.message); // ej. "Faltan 1 guardia(s) por marcar..."
    } catch (e) {
      if (mounted) _aviso('Error: $e');
    }
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.puestoNombre)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: (_ocupado || _cargando) ? null : _terminar,
            child: _ocupado
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Terminar visita'),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : _errorCarga != null
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [Text(_errorCarga!)],
                  )
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(
                          'Guardias asignados hoy. Marcar presente requiere '
                          'cámara (próximo bloque).',
                        ),
                      ),
                      if (_filas.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(4),
                          child: Text('No hay guardias asignados hoy en este puesto.'),
                        ),
                      for (final f in _filas) _tarjetaGuardia(f),
                    ],
                  ),
      ),
    );
  }

  Widget _tarjetaGuardia(Map<String, dynamic> f) {
    final activo = f['activo'] == true;
    final estado = f['estado'] as String?;
    final sinMarcar = estado == null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${f['nombre']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text('Turno ${f['entrada']} a ${f['salida']}'),
            Text(activo ? _etiqueta(estado) : 'Inactivo (no cuenta para terminar)'),
            if (activo && sinMarcar) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Expanded(
                    child: OutlinedButton(
                      onPressed: null, // requiere cámara
                      child: Text('Presente'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: _ocupado ? null : () => _marcarAusente(f),
                      child: const Text('Ausente'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}