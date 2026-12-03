// lib/features/administracion/planilla_exportar.dart
// Planilla por región a .xlsx (paquete excel) y a PDF (paquete pdf, mismo
// estilo que "Faltas del período"). Las filas salen de
// planilla_detalle_service.dart, así Excel, PDF y pantalla coinciden.
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/fecha_honduras.dart';
import '../faltas/faltas_pdf.dart' show soloLatin1;
import '../faltas/faltas_service.dart' show textoPeriodo;
import '../rrhh/planilla_service.dart' show formatoLempiras;
import 'planilla_detalle_service.dart';

// ---------- Excel ----------

xl.CellValue? _celda(Object? v) => switch (v) {
  null => null,
  int n => xl.IntCellValue(n),
  double d => xl.DoubleCellValue(double.parse(d.toStringAsFixed(2))),
  _ => xl.TextCellValue('$v'),
};

xl.CellStyle? _estilo(TipoFilaExcel t) => switch (t) {
  TipoFilaExcel.encabezado => xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.white,
    backgroundColorHex: xl.ExcelColor.fromHexString('#FF1E4FA3'),
  ),
  TipoFilaExcel.puesto => xl.CellStyle(bold: true),
  TipoFilaExcel.guardiaBaja => xl.CellStyle(
    backgroundColorHex: xl.ExcelColor.amber100,
  ),
  TipoFilaExcel.subtotal => xl.CellStyle(
    bold: true,
    backgroundColorHex: xl.ExcelColor.grey200,
  ),
  TipoFilaExcel.total => xl.CellStyle(
    bold: true,
    backgroundColorHex: xl.ExcelColor.blue100,
  ),
  TipoFilaExcel.guardia => null,
};

void _escribirHoja(xl.Sheet hoja, List<FilaExcel> filas) {
  for (var r = 0; r < filas.length; r++) {
    final f = filas[r];
    final estilo = _estilo(f.tipo);
    for (var c = 0; c < f.celdas.length; c++) {
      final celda = hoja.cell(
        xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r),
      );
      celda.value = _celda(f.celdas[c]);
      if (estilo != null) celda.cellStyle = estilo;
    }
  }
  final columnas = filas.isEmpty ? 0 : filas.first.celdas.length;
  for (var c = 0; c < columnas; c++) {
    hoja.setColumnWidth(c, c == 1 || c == 2 ? 34 : 16);
  }
}

/// .xlsx con hoja "Resumen" y una hoja por región.
Uint8List excelPlanilla(PlanillaAgrupada p) {
  final libro = xl.Excel.createExcel();
  final inicial = libro.getDefaultSheet() ?? 'Sheet1';
  libro.rename(inicial, 'Resumen');
  _escribirHoja(libro['Resumen'], filasHojaResumen(p));
  final usados = <String>{};
  for (final r in p.regiones) {
    final nombre = nombreHojaExcel(r.nombre, usados);
    _escribirHoja(libro[nombre], filasHojaRegion(r));
  }
  libro.setDefaultSheet('Resumen');
  final bytes = libro.encode();
  if (bytes == null) throw StateError('No se pudo generar el Excel.');
  return Uint8List.fromList(bytes);
}

// ---------- PDF ----------

String _textoCelda(Object? v) => switch (v) {
  null => '',
  double d => formatoLempiras(d),
  _ => soloLatin1('$v'),
};

Future<Uint8List> pdfPlanilla({
  required String desde,
  required String hasta,
  required String region,
  required PlanillaAgrupada p,
  DateTime? generado,
}) {
  final ahora = generado ?? DateTime.now();
  final doc = pw.Document(title: 'Planilla por región', author: 'SGS 360');
  const azul = PdfColor.fromInt(0xFF1E4FA3);

  pw.Widget tabla(List<FilaExcel> filas) {
    final encabezado = filas.first;
    final resto = filas.skip(1).toList();
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: {
        for (var i = 0; i < encabezado.celdas.length; i++)
          i: i == 1 || i == 2 || i == 11
              ? const pw.FlexColumnWidth(3)
              : const pw.FlexColumnWidth(1.2),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: azul),
          children: [
            for (final c in encabezado.celdas)
              pw.Padding(
                padding: const pw.EdgeInsets.all(3),
                child: pw.Text(
                  _textoCelda(c),
                  style: pw.TextStyle(
                    fontSize: 7,
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        for (final f in resto)
          pw.TableRow(
            decoration: switch (f.tipo) {
              TipoFilaExcel.guardiaBaja => const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFFFF3CD),
              ),
              TipoFilaExcel.subtotal => const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFEEEEEE),
              ),
              TipoFilaExcel.total => const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFDDE6F5),
              ),
              _ => null,
            },
            children: [
              for (var i = 0; i < encabezado.celdas.length; i++)
                pw.Padding(
                  padding: const pw.EdgeInsets.all(3),
                  child: pw.Text(
                    _textoCelda(i < f.celdas.length ? f.celdas[i] : null),
                    textAlign: i >= 3 && i <= 10
                        ? pw.TextAlign.right
                        : pw.TextAlign.left,
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: f.celdas.length > i && f.celdas[i] == 'Sin salario'
                          ? PdfColors.red700
                          : PdfColors.black,
                      fontWeight:
                          f.tipo == TipoFilaExcel.guardia ||
                              f.tipo == TipoFilaExcel.guardiaBaja
                          ? pw.FontWeight.normal
                          : pw.FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter.landscape,
      margin: const pw.EdgeInsets.all(24),
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            soloLatin1('SGS 360 - Planilla por región'),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            soloLatin1(
              'Período: ${textoPeriodo(desde, hasta)} · Región: $region',
            ),
          ),
          pw.Text(
            soloLatin1(
              'Generado: ${fechaCorta(hoyHonduras(ahora))} '
              '${horaHonduras(ahora)} (hora de Honduras)',
            ),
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
        if (p.vacia)
          pw.Text(soloLatin1('No hay guardias en este período.'))
        else ...[
          pw.Text(
            'Resumen',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          tabla(filasHojaResumen(p)),
          for (final r in p.regiones) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              soloLatin1(r.nombre),
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            tabla(filasHojaRegion(r)),
          ],
        ],
      ],
    ),
  );
  return doc.save();
}
