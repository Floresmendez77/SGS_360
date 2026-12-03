// lib/features/expedientes/expediente_page.dart
// Expediente de un guardia en 3 pasos con barra de progreso:
//   1) Datos generales, 2) Pagos y reemplazo, 3) Documentos.
// Guardar el paso 1 o 2 llama a guardar_expediente con TODOS los datos
// (el servidor reemplaza lo anterior). Administración lo abre en solo
// lectura: cuentas y DNI enmascarados con opción de mostrarlos, y puede ver
// los archivos.
// Paso 17b: banco BAC / Ficohsa / Ambos / Sin cuenta (solo se piden las
// cuentas del banco elegido) y "Tipo de puesto" como desplegable.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../guardias/guardias_logica.dart' show dniConGuiones, normalizarDni;
import '../guardias/guardias_service.dart';
import '../guardias/guardias_tab.dart' show coincideGuardia;
import '../monitoreo/comunes.dart';
import 'documento_sheet.dart';
import 'expedientes_modelos.dart';
import 'expedientes_service.dart';
import 'expedientes_widgets.dart';

const _pasos = ['Datos generales', 'Pagos y reemplazo', 'Documentos'];

class ExpedientePage extends StatefulWidget {
  final String guardiaId;
  final String nombre;
  final bool soloLectura;

  const ExpedientePage({
    super.key,
    required this.guardiaId,
    required this.nombre,
    this.soloLectura = false,
  });

  @override
  State<ExpedientePage> createState() => _ExpedientePageState();
}

class _ExpedientePageState extends State<ExpedientePage> {
  final _servicio = const ExpedientesService();
  final _paginas = PageController();
  final _form1 = GlobalKey<FormState>();
  final _form2 = GlobalKey<FormState>();

  final _tipoPuesto = TextEditingController();
  final _proyecto = TextEditingController();
  final _plazaJefe = TextEditingController();
  final _bac = TextEditingController();
  final _ficohsa = TextEditingController();
  final _reemplazoNombre = TextEditingController();
  final _reemplazoDni = TextEditingController();
  final _motivoRenuncia = TextEditingController();
  String? _genero;
  BancoPago _banco = BancoPago.sinCuenta;
  String? _nacimiento;
  String? _ingreso;

  Expediente? _expediente;
  int _paso = 0;
  bool _cargando = true;
  bool _guardando = false;
  bool _mostrarSensibles = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _paginas.dispose();
    for (final c in [
      _tipoPuesto,
      _proyecto,
      _plazaJefe,
      _bac,
      _ficohsa,
      _reemplazoNombre,
      _reemplazoDni,
      _motivoRenuncia,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar({bool soloDocumentos = false}) async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final e = await _servicio.obtener(widget.guardiaId);
      if (!mounted) return;
      setState(() {
        _expediente = e;
        if (!soloDocumentos) _llenar(e.datos);
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _llenar(DatosExpediente? d) {
    _genero = d?.genero;
    _banco = bancoDe(d?.cuentaBac, d?.cuentaFicohsa);
    _nacimiento = d?.fechaNacimiento;
    _ingreso = d?.fechaIngreso;
    _tipoPuesto.text = d?.tipoPuesto ?? '';
    _proyecto.text = d?.proyecto ?? '';
    _plazaJefe.text = d?.plazaJefe ?? '';
    _bac.text = d?.cuentaBac ?? '';
    _ficohsa.text = d?.cuentaFicohsa ?? '';
    _reemplazoNombre.text = d?.reemplazoNombre ?? '';
    _reemplazoDni.text = d?.reemplazoDni ?? '';
    _motivoRenuncia.text = d?.motivoRenuncia ?? '';
  }

  DatosExpediente get _datos => DatosExpediente(
    genero: _genero,
    fechaNacimiento: _nacimiento,
    fechaIngreso: _ingreso,
    tipoPuesto: _tipoPuesto.text,
    proyecto: _proyecto.text,
    plazaJefe: _plazaJefe.text,
    reemplazoNombre: _reemplazoNombre.text,
    reemplazoDni: _reemplazoDni.text,
    // Solo se guardan las cuentas del banco elegido.
    cuentaBac: pideCuentaBac(_banco) ? _bac.text : null,
    cuentaFicohsa: pideCuentaFicohsa(_banco) ? _ficohsa.text : null,
    motivoRenuncia: _motivoRenuncia.text,
  );

  void _ir(int paso) {
    setState(() => _paso = paso);
    _paginas.animateToPage(
      paso,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  /// Valida el paso actual y guarda todo el expediente.
  Future<void> _guardarYSeguir() async {
    final form = _paso == 0 ? _form1 : _form2;
    if (!(form.currentState?.validate() ?? false)) return;
    final errFechas = validarFechasGenerales(
      nacimiento: _nacimiento,
      ingreso: _ingreso,
      hoy: hoyHonduras(),
    );
    if (errFechas != null) {
      _aviso(errFechas);
      if (_paso != 0) _ir(0);
      return;
    }
    final errReemplazo = validarReemplazo(
      _reemplazoNombre.text,
      _reemplazoDni.text,
    );
    if (_paso == 1 && errReemplazo.isNotEmpty) return; // ya lo muestra el form
    setState(() => _guardando = true);
    try {
      await _servicio.guardar(widget.guardiaId, _datos);
      if (!mounted) return;
      _aviso(_paso == 0 ? 'Datos generales guardados.' : 'Datos guardados.');
      _ir(_paso + 1);
    } catch (e) {
      if (mounted) _aviso(mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _aviso(String texto) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _elegirFecha({required bool nacimiento}) async {
    final hoy = DateTime.parse(hoyHonduras());
    final actual = nacimiento ? _nacimiento : _ingreso;
    final d = await showDatePicker(
      context: context,
      initialDate: actual != null
          ? DateTime.parse(actual)
          : (nacimiento ? DateTime(hoy.year - 25) : hoy),
      firstDate: DateTime(1940),
      lastDate: nacimiento ? hoy : DateTime(hoy.year + 1, 12, 31),
      helpText: nacimiento ? 'Fecha de nacimiento' : 'Fecha de ingreso',
    );
    if (d == null || !mounted) return;
    setState(() {
      if (nacimiento) {
        _nacimiento = textoDeFecha(d);
      } else {
        _ingreso = textoDeFecha(d);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = _expediente;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(e?.nombre ?? widget.nombre),
            Text(
              [
                'Expediente',
                if (e != null && e.codigoCarnet.isNotEmpty) e.codigoCarnet,
                if (e != null && !e.activo) 'inactivo',
                if (widget.soloLectura) 'solo lectura',
              ].join(' · '),
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: _Progreso(paso: _paso, alTocar: _guardando ? null : _ir),
        ),
      ),
      body: AnchoFormulario(
        child: _cargando && e == null
            ? const Center(child: CircularProgressIndicator())
            : e == null
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  CajaError(_error ?? 'Sin datos.', alReintentar: _cargar),
                ],
              )
            : Column(
                children: [
                  if (_cargando || _guardando) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: CajaError(_error!, alReintentar: _cargar),
                    ),
                  Expanded(
                    // Ctrl+Enter guarda el paso 1 o 2.
                    child: AtajosFormulario(
                      alGuardar: widget.soloLectura || _guardando || _paso == 2
                          ? null
                          : _guardarYSeguir,
                      child: PageView(
                        controller: _paginas,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          _paso1(),
                          _paso2(),
                          _PasoDocumentos(
                            expediente: e,
                            soloLectura: widget.soloLectura,
                            alCambiar: () => _cargar(soloDocumentos: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
      bottomNavigationBar: e == null
          ? null
          : AnchoFormulario(child: _barraInferior()),
    );
  }

  Widget _barraInferior() {
    final ultimo = _paso == _pasos.length - 1;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Row(
          children: [
            if (_paso > 0)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _guardando ? null : () => _ir(_paso - 1),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Anterior'),
                ),
              ),
            if (_paso > 0 && !ultimo) const SizedBox(width: 12),
            if (!ultimo)
              Expanded(
                child: widget.soloLectura
                    ? FilledButton.icon(
                        onPressed: () => _ir(_paso + 1),
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Siguiente'),
                      )
                    : FilledButton.icon(
                        onPressed: _guardando ? null : _guardarYSeguir,
                        icon: const Icon(Icons.save),
                        label: const Text('Guardar y seguir'),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- Paso 1 ----------

  Widget _paso1() {
    final lectura = widget.soloLectura;
    return Form(
      key: _form1,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Titulo('Datos generales', Icons.badge_outlined),
          Text('Género', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            emptySelectionAllowed: true,
            segments: const [
              ButtonSegment(
                value: 'masculino',
                icon: Icon(Icons.male),
                label: Text('Masculino'),
              ),
              ButtonSegment(
                value: 'femenino',
                icon: Icon(Icons.female),
                label: Text('Femenino'),
              ),
            ],
            selected: {?_genero},
            onSelectionChanged: lectura
                ? null
                : (s) => setState(() => _genero = s.isEmpty ? null : s.first),
          ),
          const SizedBox(height: 16),
          _CampoFecha(
            etiqueta: 'Fecha de nacimiento',
            fecha: _nacimiento,
            icono: Icons.cake_outlined,
            alTocar: lectura ? null : () => _elegirFecha(nacimiento: true),
            alBorrar: lectura ? null : () => setState(() => _nacimiento = null),
          ),
          const SizedBox(height: 12),
          _CampoFecha(
            etiqueta: 'Fecha de ingreso',
            fecha: _ingreso,
            icono: Icons.login,
            alTocar: lectura ? null : () => _elegirFecha(nacimiento: false),
            alBorrar: lectura ? null : () => setState(() => _ingreso = null),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: ValueKey('tipo-${_tipoPuesto.text}'),
            initialValue: _tipoPuesto.text.trim().isEmpty
                ? null
                : _tipoPuesto.text.trim(),
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Tipo de puesto',
              prefixIcon: Icon(Icons.work_outline),
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('Sin dato')),
              for (final t in opcionesTipoPuesto(_tipoPuesto.text))
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: lectura
                ? null
                : (v) => setState(() => _tipoPuesto.text = v ?? ''),
          ),
          const SizedBox(height: 12),
          _texto(_proyecto, 'Proyecto', Icons.business_outlined),
          const SizedBox(height: 12),
          _texto(
            _plazaJefe,
            'Plaza del jefe',
            Icons.supervisor_account_outlined,
          ),
        ],
      ),
    );
  }

  Widget _texto(
    TextEditingController c,
    String etiqueta,
    IconData icono, {
    int lineas = 1,
  }) => TextFormField(
    controller: c,
    readOnly: widget.soloLectura,
    maxLines: lineas,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(
      labelText: etiqueta,
      prefixIcon: Icon(icono),
      hintText: widget.soloLectura ? 'Sin dato' : null,
    ),
  );

  // ---------- Paso 2 ----------

  Widget _paso2() {
    final lectura = widget.soloLectura;
    // En solo lectura (Administración) se enmascaran hasta que se pidan.
    final ocultar = lectura && !_mostrarSensibles;
    return Form(
      key: _form2,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Expanded(
                child: _Titulo('Cuentas para pago', Icons.account_balance),
              ),
              if (lectura)
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _mostrarSensibles = !_mostrarSensibles),
                  icon: Icon(
                    _mostrarSensibles ? Icons.visibility_off : Icons.visibility,
                  ),
                  label: Text(_mostrarSensibles ? 'Ocultar' : 'Mostrar'),
                ),
            ],
          ),
          Text('Banco', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          SegmentedButton<BancoPago>(
            segments: [
              for (final b in BancoPago.values)
                ButtonSegment(value: b, label: Text(nombreBanco(b))),
            ],
            selected: {_banco},
            onSelectionChanged: lectura
                ? null
                : (s) => setState(() => _banco = s.first),
          ),
          const SizedBox(height: 12),
          if (ocultar) ...[
            if (pideCuentaBac(_banco))
              _Sensible('Cuenta BAC', enmascarar(_bac.text)),
            if (pideCuentaFicohsa(_banco))
              _Sensible('Cuenta Ficohsa', enmascarar(_ficohsa.text)),
          ] else ...[
            if (pideCuentaBac(_banco)) ...[
              _cuenta(_bac, 'Cuenta BAC', 'bac'),
              const SizedBox(height: 12),
            ],
            if (pideCuentaFicohsa(_banco))
              _cuenta(_ficohsa, 'Cuenta Ficohsa', 'ficohsa'),
          ],
          if (_banco == BancoPago.sinCuenta)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline),
              title: Text('Sin cuenta bancaria: se le paga por otro medio.'),
            ),
          const SizedBox(height: 20),
          const _Titulo('Reemplazo de', Icons.swap_horiz),
          if (ocultar) ...[
            _Sensible(
              'Nombre',
              _reemplazoNombre.text.isEmpty ? '' : _reemplazoNombre.text,
            ),
            _Sensible('DNI', enmascarar(_reemplazoDni.text)),
          ] else ...[
            TextFormField(
              controller: _reemplazoNombre,
              readOnly: lectura,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre de la persona reemplazada',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (_) => validarReemplazo(
                _reemplazoNombre.text,
                _reemplazoDni.text,
              )['nombre'],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reemplazoDni,
              readOnly: lectura,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d-]')),
                LengthLimitingTextInputFormatter(15),
              ],
              decoration: InputDecoration(
                labelText: 'DNI (13 dígitos)',
                prefixIcon: const Icon(Icons.pin_outlined),
                helperText: lectura
                    ? null
                    : normalizarDni(_reemplazoDni.text).length == 13
                    ? dniConGuiones(normalizarDni(_reemplazoDni.text))
                    : null,
              ),
              onChanged: (_) => setState(() {}),
              validator: (_) => validarReemplazo(
                _reemplazoNombre.text,
                _reemplazoDni.text,
              )['dni'],
            ),
          ],
          const SizedBox(height: 20),
          const _Titulo('Renuncia', Icons.logout),
          _texto(
            _motivoRenuncia,
            'Motivo de renuncia (opcional)',
            Icons.notes,
            lineas: 3,
          ),
        ],
      ),
    );
  }

  Widget _cuenta(TextEditingController c, String etiqueta, String clave) =>
      TextFormField(
        controller: c,
        readOnly: widget.soloLectura,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(30),
        ],
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixIcon: const Icon(Icons.credit_card),
          helperText: widget.soloLectura ? null : 'Solo números',
        ),
        validator: (_) =>
            validarCuentasBanco(_banco, _bac.text, _ficohsa.text)[clave],
      );
}

// ---------- Paso 3: documentos ----------

class _PasoDocumentos extends StatelessWidget {
  final Expediente expediente;
  final bool soloLectura;
  final VoidCallback alCambiar;

  const _PasoDocumentos({
    required this.expediente,
    required this.soloLectura,
    required this.alCambiar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = expediente;
    final oblig = e.docsObligatorios;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
      children: [
        const _Titulo('Documentos', Icons.folder_open),
        if (oblig > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: e.docsAlDia / oblig,
                      minHeight: 8,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${e.docsAlDia} de $oblig obligatorios al día',
                  style: tema.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        if (e.documentos.isEmpty)
          const MensajeVacio(
            icono: Icons.folder_off_outlined,
            texto: 'No hay tipos de documento configurados.',
          ),
        for (final d in e.documentos)
          _TarjetaDocumento(
            documento: d,
            guardiaId: e.guardiaId,
            soloLectura: soloLectura,
            alCambiar: alCambiar,
          ),
      ],
    );
  }
}

class _TarjetaDocumento extends StatelessWidget {
  final DocumentoExpediente documento;
  final String guardiaId;
  final bool soloLectura;
  final VoidCallback alCambiar;

  const _TarjetaDocumento({
    required this.documento,
    required this.guardiaId,
    required this.soloLectura,
    required this.alCambiar,
  });

  Future<void> _registrar(BuildContext context) async {
    final ok = await mostrarRegistrarDocumento(
      context,
      guardiaId: guardiaId,
      documento: documento,
    );
    if (ok == true) alCambiar();
  }

  Future<void> _quitar(BuildContext context) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: Text('¿Quitar ${documento.nombre}?'),
        content: const Text(
          'El documento quedará como no entregado en el expediente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (si != true || !context.mounted) return;
    try {
      await const ExpedientesService().quitarDocumento(
        guardiaId,
        documento.tipoId,
      );
      alCambiar();
    } catch (e) {
      if (context.mounted) _snack(context, mensajeDeError(e));
    }
  }

  Future<void> _ver(BuildContext context) async {
    try {
      await const ExpedientesService().abrirArchivo(documento.archivoRuta!);
    } catch (e) {
      if (context.mounted) _snack(context, mensajeDeError(e));
    }
  }

  void _snack(BuildContext context, String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = documento;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.nombre, style: tema.textTheme.titleMedium),
                      Text(
                        [
                          textoVigencia(d.vigenciaMeses),
                          d.obligatorio ? 'obligatorio' : 'opcional',
                        ].join(' · '),
                        style: tema.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ChipEstado(d.estado),
              ],
            ),
            const SizedBox(height: 6),
            Text(detalleEstado(d), style: tema.textTheme.bodyMedium),
            if (d.fechaEmision != null)
              Text(
                'Emitido el ${fechaCorta(d.fechaEmision!)}'
                '${d.fechaVencimiento != null ? ' · vence el ${fechaCorta(d.fechaVencimiento!)}' : ''}',
                style: tema.textTheme.bodySmall,
              ),
            Wrap(
              spacing: 4,
              children: [
                if (d.tieneArchivo)
                  TextButton.icon(
                    onPressed: () => _ver(context),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Ver archivo'),
                  ),
                if (!soloLectura && !d.entregado)
                  TextButton.icon(
                    onPressed: () => _registrar(context),
                    icon: const Icon(Icons.add_task, size: 18),
                    label: const Text('Registrar'),
                  ),
                if (!soloLectura && d.entregado) ...[
                  TextButton.icon(
                    onPressed: () => _registrar(context),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Reemplazar'),
                  ),
                  TextButton.icon(
                    onPressed: () => _quitar(context),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Quitar'),
                    style: TextButton.styleFrom(
                      foregroundColor: tema.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Piezas ----------

class _Progreso extends StatelessWidget {
  final int paso;
  final ValueChanged<int>? alTocar;

  const _Progreso({required this.paso, this.alTocar});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).appBarTheme.foregroundColor ?? Colors.white;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < _pasos.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: alTocar == null ? null : () => alTocar!(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        '${i + 1}. ${_pasos[i]}',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: i == paso
                              ? color
                              : color.withValues(alpha: 0.65),
                          fontWeight: i == paso
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (paso + 1) / _pasos.length),
              duration: const Duration(milliseconds: 250),
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 6,
                color: color,
                backgroundColor: color.withValues(alpha: 0.25),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  final IconData icono;

  const _Titulo(this.texto, this.icono);

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icono, color: tema.colorScheme.primary),
          const SizedBox(width: 8),
          Text(texto, style: tema.textTheme.titleLarge),
        ],
      ),
    );
  }
}

class _CampoFecha extends StatelessWidget {
  final String etiqueta;
  final String? fecha;
  final IconData icono;
  final VoidCallback? alTocar;
  final VoidCallback? alBorrar;

  const _CampoFecha({
    required this.etiqueta,
    required this.fecha,
    required this.icono,
    this.alTocar,
    this.alBorrar,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: alTocar,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixIcon: Icon(icono),
          suffixIcon: fecha != null && alBorrar != null
              ? IconButton(
                  tooltip: 'Borrar fecha',
                  icon: const Icon(Icons.close),
                  onPressed: alBorrar,
                )
              : (alTocar != null ? const Icon(Icons.calendar_month) : null),
        ),
        child: Text(fecha == null ? 'Sin dato' : fechaCorta(fecha!)),
      ),
    );
  }
}

/// Dato sensible enmascarado (solo lectura).
class _Sensible extends StatelessWidget {
  final String etiqueta;
  final String valor;

  const _Sensible(this.etiqueta, this.valor);

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.lock_outline),
    title: Text(etiqueta),
    subtitle: Text(valor.isEmpty ? 'Sin dato' : valor),
  );
}

// ---------- Abrir y "+ Nuevo expediente" (Paso 17b) ----------

/// Abre el expediente de un guardia (RRHH lo llena; Administración lee).
Future<void> abrirExpediente(
  BuildContext context, {
  required String guardiaId,
  required String nombre,
  bool soloLectura = false,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => ExpedientePage(
      guardiaId: guardiaId,
      nombre: nombre,
      soloLectura: soloLectura,
    ),
  ),
);

/// "+ Nuevo expediente": elegir el guardia (activos) y abrir su
/// expediente para llenarlo.
Future<void> nuevoExpediente(BuildContext context) async {
  final g = await mostrarFormulario<GuardiaResumen>(
    context,
    builder: (_) => const _ElegirGuardia(),
  );
  if (g == null || !context.mounted) return;
  await abrirExpediente(context, guardiaId: g.id, nombre: g.nombre);
}

class _ElegirGuardia extends StatefulWidget {
  const _ElegirGuardia();

  @override
  State<_ElegirGuardia> createState() => _ElegirGuardiaState();
}

class _ElegirGuardiaState extends State<_ElegirGuardia> {
  final _buscar = TextEditingController();
  List<GuardiaResumen>? _guardias;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final l = await const GuardiasService().listar();
      if (mounted) {
        setState(() => _guardias = l.where((g) => g.activo).toList());
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final texto = _buscar.text.trim();
    final todos = _guardias ?? const <GuardiaResumen>[];
    final r = texto.isEmpty
        ? todos.take(50).toList()
        : todos.where((g) => coincideGuardia(g, texto)).take(50).toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Nuevo expediente',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              const Text('Elige el guardia para llenar su expediente.'),
              const SizedBox(height: 12),
              TextField(
                controller: _buscar,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (r.isNotEmpty) Navigator.pop(context, r.first);
                },
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Buscar por nombre o carnet',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              if (_guardias == null && _error == null)
                const LinearProgressIndicator(),
              if (_error != null) CajaError(_error!, alReintentar: _cargar),
              Expanded(
                child: _guardias != null && r.isEmpty
                    ? const Center(
                        child: Text('Ningún guardia activo coincide.'),
                      )
                    : ListView(
                        children: [
                          for (final g in r)
                            ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(g.nombre),
                              subtitle: Text(
                                [
                                  if (g.codigoCarnet.isNotEmpty) g.codigoCarnet,
                                  g.puesto ?? 'Sin puesto vigente',
                                ].join(' · '),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.pop(context, g),
                            ),
                        ],
                      ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
