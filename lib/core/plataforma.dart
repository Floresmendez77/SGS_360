// lib/core/plataforma.dart
// Reglas de la versión web (Paso 17). La web es para el personal de
// oficina; el supervisor y el jefe regional trabajan solo en el celular
// porque necesitan GPS, cámara y QR.
import 'package:flutter/foundation.dart' show kIsWeb;

/// Roles que pueden usar la versión web.
const rolesWeb = {
  'rrhh',
  'administracion',
  'gerencia',
  'monitoreo',
  'jefe_operaciones',
};

/// Roles que solo trabajan desde la app del celular.
const rolesSoloCelular = {'supervisor', 'jefe_regional'};

bool rolPermitidoEnWeb(String rol) => rolesWeb.contains(rol);

/// true si el rol debe ver la pantalla "Este rol trabaja desde la app del
/// celular". `web` permite probarlo (por defecto, kIsWeb).
bool rolBloqueadoEnWeb(String rol, {bool? web}) =>
    (web ?? kIsWeb) && !rolPermitidoEnWeb(rol);

/// En web no hay cámara en vivo ni escáner QR ni GPS confiable: se ocultan
/// esos botones o se cambia por "elegir archivo".
bool get hayCamaraEnVivo => !kIsWeb;
bool get hayGps => !kIsWeb;
