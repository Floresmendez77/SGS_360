// lib/core/excel_simple.dart
// Excel de una sola hoja con encabezado azul (mismo estilo que la
// planilla). Se usa para exportar Bajas y Documentos pendientes (Paso 17).
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;

xl.CellValue? _celda(Object? v) => switch (v) {
  null => null,
  int n => xl.IntCellValue(n),
  double d => xl.DoubleCellValue(double.parse(d.toStringAsFixed(2))),
  _ => xl.TextCellValue('$v'),
};

/// Genera un .xlsx con `encabezados` y `filas` en la hoja `hoja`.
Uint8List excelSimple({
  required String hoja,
  required List<String> encabezados,
  required List<List<Object?>> filas,
}) {
  final libro = xl.Excel.createExcel();
  final inicial = libro.getDefaultSheet() ?? 'Sheet1';
  libro.rename(inicial, hoja);
  final h = libro[hoja];
  final estilo = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.white,
    backgroundColorHex: xl.ExcelColor.fromHexString('#FF1E4FA3'),
  );
  for (var c = 0; c < encabezados.length; c++) {
    h.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
      ..value = xl.TextCellValue(encabezados[c])
      ..cellStyle = estilo;
    h.setColumnWidth(c, c == 0 ? 32 : 20);
  }
  for (var r = 0; r < filas.length; r++) {
    for (var c = 0; c < filas[r].length; c++) {
      h
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1))
          .value = _celda(
        filas[r][c],
      );
    }
  }
  libro.setDefaultSheet(hoja);
  final bytes = libro.encode();
  if (bytes == null) throw StateError('No se pudo generar el Excel.');
  return Uint8List.fromList(bytes);
}
