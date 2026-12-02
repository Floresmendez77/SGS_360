// lib/features/faltas/faltas_pdf.dart
// PDF de "Faltas del período" (paquete pdf): título, período, fecha de
// generación (hora de Honduras) y la misma tabla que la pantalla.
// Se usa la fuente estándar Helvetica (sin internet); por eso el texto se
// limita a caracteres latinos (Latin-1).
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/fecha_honduras.dart';
import 'faltas_service.dart';

/// Reemplaza lo que Helvetica no puede dibujar (fuera de Latin-1).
String soloLatin1(String s) => String.fromCharCodes(
  s.runes.map((c) => c == 0x2013 || c == 0x2014 ? 0x2D : (c > 0xFF ? 0x3F : c)),
);

Future<Uint8List> pdfFaltasPeriodo({
  required String desde,
  required String hasta,
  required List<FaltaPeriodo> lista,
  DateTime? generado,
}) {
  final ahora = generado ?? DateTime.now();
  final doc = pw.Document(title: 'Faltas del período', author: 'SGS 360');
  const encabezados = [
    'Guardia',
    'Carnet',
    'Puesto',
    'Días prog.',
    'Ausencias',
    'Salidas antic.',
    'Tardanzas no comp.',
    'Días desc.',
  ];
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            soloLatin1('SGS 360 - Faltas del período'),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(soloLatin1('Período: ${textoPeriodo(desde, hasta)}')),
          pw.Text(
            soloLatin1(
              'Generado: ${fechaCorta(hoyHonduras(ahora))} '
              '${horaHonduras(ahora)} (hora de Honduras)',
            ),
          ),
          pw.SizedBox(height: 10),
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
        if (lista.isEmpty)
          pw.Text(soloLatin1('Ningún guardia tiene días de descuento.'))
        else
          pw.TableHelper.fromTextArray(
            headers: [for (final e in encabezados) soloLatin1(e)],
            data: [
              for (final f in lista)
                [
                  soloLatin1(f.nombre),
                  soloLatin1(f.codigoCarnet),
                  soloLatin1(f.puestoNombre),
                  '${f.diasProgramados}',
                  '${f.ausencias}',
                  '${f.salidasAnticipadas}',
                  '${f.tardanzasNoCompensadas}',
                  f.textoDescuento,
                ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF1E4FA3),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            oddRowDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF0F3F8),
            ),
            cellAlignments: {
              for (var i = 3; i < encabezados.length; i++)
                i: pw.Alignment.centerRight,
            },
          ),
        pw.SizedBox(height: 8),
        pw.Text(soloLatin1('Total: ${lista.length} guardia(s)')),
      ],
    ),
  );
  return doc.save();
}
