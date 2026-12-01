// lib/features/supervisor/novedades_service.dart
// Novedades de una visita: lectura y registro (rpc registrar_novedad).
// El servidor valida rol, visita en curso, largo del texto y la foto; si la
// novedad es grave, el servidor crea la alerta.
import 'dart:typed_data';

import '../../core/supabase.dart';
import 'lista_service.dart';

const minLetrasNovedad = 5;
const maxLetrasNovedad = 2000;

/// Validación de ayuda en el formulario (el servidor vuelve a validar).
/// Devuelve el mensaje de error, o null si el texto sirve.
String? validarTextoNovedad(String texto) {
  final largo = texto.trim().length;
  if (largo < minLetrasNovedad) {
    return 'Escribe al menos $minLetrasNovedad letras.';
  }
  if (largo > maxLetrasNovedad) {
    return 'Máximo $maxLetrasNovedad letras (llevas $largo).';
  }
  return null;
}

/// Columnas de fecha posibles en `novedades`, en orden de preferencia.
const _columnasFecha = [
  'creado_en',
  'creada_en',
  'registrado_en',
  'registrada_en',
  'created_at',
  'fecha_hora',
];

/// Instante (UTC) de la novedad según la primera columna de fecha que
/// exista en la fila, o null si no hay ninguna.
DateTime? momentoDeFila(Map<String, dynamic> fila) {
  for (final c in _columnasFecha) {
    final v = fila[c];
    if (v is String) {
      final t = DateTime.tryParse(v);
      if (t != null) return t.toUtc();
    }
  }
  return null;
}

class Novedad {
  final String texto;
  final bool grave;
  final bool conFoto;
  final DateTime? momento; // UTC

  const Novedad({
    required this.texto,
    required this.grave,
    required this.conFoto,
    required this.momento,
  });
}

class NovedadesService {
  const NovedadesService();

  final _lista = const ListaService();

  /// Novedades de la visita, de la más reciente a la más antigua.
  Future<List<Novedad>> listar(String visitaId) async {
    final filas = await supabase
        .from('novedades')
        .select()
        .eq('visita_id', visitaId);
    final novedades = [
      for (final f in filas)
        Novedad(
          texto: '${f['texto'] ?? ''}',
          grave: f['grave'] == true,
          conFoto: '${f['foto_ruta'] ?? ''}'.isNotEmpty,
          momento: momentoDeFila(f),
        ),
    ];
    novedades.sort((a, b) {
      final ma = a.momento, mb = b.momento;
      if (ma == null || mb == null) return 0;
      return mb.compareTo(ma);
    });
    return novedades;
  }

  /// Sube la foto (si hay) justo antes de llamar al servidor.
  Future<void> registrar({
    required String visitaId,
    required String texto,
    required bool grave,
    Uint8List? foto,
  }) async {
    String? fotoRuta;
    if (foto != null) {
      fotoRuta = await _lista.subirFotoEvidencia(
        base: '${visitaId}_novedad',
        bytes: foto,
      );
    }
    await supabase.rpc(
      'registrar_novedad',
      params: {
        'p_visita_id': visitaId,
        'p_texto': texto.trim(),
        'p_grave': grave,
        'p_foto_ruta': fotoRuta,
      },
    );
  }
}
