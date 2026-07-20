// Paquete externo (plugin) que da acceso al GPS nativo del dispositivo:
// pedir permisos, leer la posición actual, escuchar cambios de posición,
// y calcular distancias entre coordenadas.
import 'package:geolocator/geolocator.dart';

/// Encapsula el acceso al GPS del dispositivo.
// Servicio: no guarda estado observable por la interfaz, solo envuelve
// llamadas al plugin geolocator para que el resto de la app no dependa
// directamente de ese paquete externo.
class LocationService {
  /// Verifica y solicita permisos de ubicación. Lanza una excepción
  /// si el usuario los niega permanentemente.
  Future<bool> ensurePermission() async {
    // Pregunta si el GPS del teléfono está encendido a nivel de sistema
    // (independientemente de si esta app tiene permiso o no).
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('El servicio de ubicación está desactivado.');
    }

    // "LocationPermission" es un enum (tipo con opciones fijas) del
    // plugin geolocator: denied (denegado), deniedForever (denegado para
    // siempre), whileInUse (solo mientras se usa la app), always
    // (siempre, incluso en segundo plano). Primero se consulta cuál es el
    // estado actual sin mostrar ningún diálogo todavía.
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      // Si está denegado (pero no "para siempre"), se puede volver a
      // preguntar: esto SÍ dispara el diálogo nativo del sistema
      // operativo pidiendo el permiso.
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        // El usuario lo rechazó en el diálogo que se acaba de mostrar.
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      // En este estado, Android/iOS ya no vuelven a mostrar el diálogo de
      // permiso automáticamente (el usuario marcó "no volver a
      // preguntar"); la única salida es que el usuario lo habilite a mano
      // desde los Ajustes del sistema (ver openAppSettings más abajo).
      throw Exception(
          'Los permisos de ubicación fueron denegados permanentemente.');
    }

    // Ya tenemos permiso "mientras se usa" como mínimo. Intentamos
    // además el permiso "Siempre" (LocationPermission.always) para
    // que el rastreo siga funcionando con la app en segundo plano
    // (junto con BackgroundLocationService). En Android 11+ el
    // sistema suele requerir que el usuario lo habilite a mano desde
    // Ajustes — si no lo concede aquí, la app sigue funcionando
    // normalmente en primer plano.
    if (permission != LocationPermission.always) {
      await Geolocator.requestPermission();
    }

    return true;
  }

  /// Abre la pantalla de ajustes de la app, útil para que el usuario
  /// habilite manualmente "Permitir siempre" si el diálogo del
  /// sistema no lo ofreció directamente.
  // Función de una sola línea escrita con la sintaxis "flecha" (=>): es
  // equivalente a escribir "{ return Geolocator.openAppSettings(); }",
  // pero más corta. Abre, con un intent nativo, la pantalla de Ajustes >
  // Apps > LifeTrack > Permisos del sistema operativo.
  Future<void> openAppSettings() => Geolocator.openAppSettings();

  // Pide una única lectura de la posición GPS actual (no un flujo
  // continuo).
  Future<Position> getCurrentPosition() async {
    return await Geolocator.getCurrentPosition(
      // "LocationSettings" configura cómo se pide la posición;
      // "LocationAccuracy.high" pide la mayor precisión posible (a costa
      // de un poco más de batería), apropiado para una app de
      // localización en tiempo real.
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  /// Stream de posición en tiempo casi real (se actualiza cada
  /// [distanceFilterMeters] metros de desplazamiento).
  // A diferencia de getCurrentPosition (una sola lectura), este método
  // devuelve un Stream<Position>: un flujo que sigue emitiendo nuevas
  // posiciones automáticamente cada vez que el GPS detecta que el
  // dispositivo se movió lo suficiente.
  Stream<Position> watchPosition({int distanceFilterMeters = 10}) {
    return Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.high,
        // "distanceFilter" le dice al sistema operativo "no me avises de
        // una nueva posición a menos que el dispositivo se haya movido al
        // menos esta cantidad de metros" — es una forma de ahorrar
        // batería, evitando recalcular constantemente si la persona está
        // parada en el mismo sitio. Por eso LocationProvider necesita
        // además un temporizador de respaldo (ver seccion de errores del
        // documento técnico): si nadie se mueve, este stream nunca emite
        // nada nuevo por su cuenta.
        distanceFilter: distanceFilterMeters,
      ),
    );
  }

  /// Distancia en metros entre dos coordenadas (usada por el geofencing).
  // Función matemática (fórmula de distancia entre dos puntos sobre la
  // superficie de la Tierra, teniendo en cuenta su curvatura) ya
  // implementada dentro del plugin geolocator; aquí solo se expone con un
  // nombre propio para no depender directamente de Geolocator en
  // GeofenceService.
  double distanceBetween(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    return Geolocator.distanceBetween(lat1, lon1, lat2, lon2);
  }
}
