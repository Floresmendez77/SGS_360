// lib/core/pdf_tabla.dart
// PDF genérico de una tabla (Paso 17b): título, subtítulo, fecha de
// generación (hora de Honduras) y la tabla con encabezado azul que se repite
// en cada página. Lo usan los modales con tabla para "Exportar PDF" de lo
// que se ve. Fuente estándar Helvetica (sin internet): solo Latin-1.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'fecha_honduras.dart';

/// Reemplaza lo que Helvetica no puede dibujar (fuera de Latin-1).
String soloLatin1(String s) => String.fromCharCodes(
  s.runes.map(
    (c) => c == 0x2013 || c == 0x2014
        ? 0x2D
        : c == 0x2026
        ? 0x2E
        : (c > 0xFF ? 0x3F : c),
  ),
);

Future<Uint8List> pdfTabla({
  required String titulo,
  String? subtitulo,
  required List<String> encabezados,
  required List<List<String>> filas,
  Set<int> numericas = const {},
  DateTime? generado,
}) {
  final ahora = generado ?? DateTime.now();
  final doc = pw.Document(title: soloLatin1(titulo), author: 'SGS 360');
  const azul = PdfColor.fromInt(0xFF1E4FA3);
  final muchas = encabezados.length > 8;
  final tamano = muchas ? 7.0 : 8.5;
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter.landscape,
      margin: const pw.EdgeInsets.all(24),
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            soloLatin1('SGS 360 - $titulo'),
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
          if (subtitulo != null && subtitulo.isNotEmpty)
            pw.Text(soloLatin1(subtitulo)),
          pw.Text(
            soloLatin1(
              'Generado: ${fechaCorta(hoyHonduras(ahora))} '
              '${horaHonduras(ahora)} (hora de Honduras) · '
              '${filas.length} filas',
            ),
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.SizedBox(height: 8),
        ],
      ),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          soloLatin1('Página ${ctx.pageNumber} de ${ctx.pagesCount}'),
          style: const pw.TextStyle(fontSize: 9),
        ),
      ),
      build: (_) => [
        if (filas.isEmpty)
          pw.Text(soloLatin1('No hay filas para mostrar.'))
        else
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            columnWidths: {
              for (var i = 0; i < encabezados.length; i++)
                i: numericas.contains(i)
                    ? const pw.FlexColumnWidth(1)
                    : const pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                repeat: true,
                decoration: const pw.BoxDecoration(color: azul),
                children: [
                  for (final e in encabezados)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(3),
                      child: pw.Text(
                        soloLatin1(e),
                        style: pw.TextStyle(
                          fontSize: tamano,
                          color: PdfColors.white,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              for (var r = 0; r < filas.length; r++)
                pw.TableRow(
                  decoration: r.isOdd
                      ? const pw.BoxDecoration(
                          color: PdfColor.fromInt(0xFFF3F5F9),
                        )
                      : null,
                  children: [
                    for (var i = 0; i < encabezados.length; i++)
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(3),
                        child: pw.Text(
                          soloLatin1(i < filas[r].length ? filas[r][i] : ''),
                          textAlign: numericas.contains(i)
                              ? pw.TextAlign.right
                              : pw.TextAlign.left,
                          style: pw.TextStyle(fontSize: tamano),
                        ),
                      ),
                  ],
                ),
            ],
          ),
      ],
    ),
  );
  return doc.save();
}
