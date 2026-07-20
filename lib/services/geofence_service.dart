import '../models/place_model.dart';
import 'location_service.dart';

/// Determina el estado de un usuario respecto a una lista de lugares
/// (llegó, está en tránsito, o salió) comparando su posición actual
/// contra el radio de cada geocerca.
// Este servicio NO habla con Firebase ni con el GPS directamente: recibe
// datos ya calculados (la posición actual y la lista de lugares) y solo
// aplica la lógica matemática/de negocio de "¿entré o salí de algún
// lugar?". Separarlo así facilita probar esa lógica sola, sin depender de
// un GPS real.
class GeofenceService {
  // Recibe una instancia de LocationService para poder usar su función
  // distanceBetween (en vez de repetir esa fórmula matemática aquí).
  final LocationService _locationService;
  // "Map<String, PlaceStatus>" es un diccionario: para cada lugar
  // (identificado por su id, un String), recuerda cuál fue el último
  // estado calculado (arrived o left). Se usa para detectar CAMBIOS de
  // estado (por ejemplo, pasar de "left" a "arrived" es el momento exacto
  // en que alguien "llega" a un lugar), en vez de repetir el mismo evento
  // en cada lectura de GPS aunque el usuario siga quieto dentro del
  // radio.
  final Map<String, PlaceStatus> _lastStatus = {};

  // Constructor "posicional": recibe un LocationService y lo guarda en
  // _locationService. "GeofenceService(this._locationService)" es una
  // forma abreviada de escribir un constructor que asigna directamente el
  // parámetro recibido al campo de la clase.
  GeofenceService(this._locationService);

  /// Devuelve solo los lugares cuyo estado cambió desde la última
  /// evaluación, junto con su nuevo estado. Útil para disparar
  /// notificaciones sin repetirlas en cada actualización de GPS.
  // "MapEntry<PlaceModel, PlaceStatus>" es un par (lugar, su nuevo
  // estado) — Dart usa esta clase para representar un par clave-valor
  // suelto, sin necesidad de crear una clase propia solo para esto.
  List<MapEntry<PlaceModel, PlaceStatus>> evaluate({
    required double currentLat,
    required double currentLng,
    required List<PlaceModel> places,
  }) {
    // Lista vacía donde se van acumulando los cambios detectados en esta
    // evaluación. "<MapEntry<PlaceModel, PlaceStatus>>[]" es la forma de
    // crear una lista vacía indicando explícitamente qué tipo de datos va
    // a contener.
    final changes = <MapEntry<PlaceModel, PlaceStatus>>[];

    // "for (final place in places)" recorre cada lugar de la lista
    // recibida, uno por uno (equivalente a un "for each" de otros
    // lenguajes).
    for (final place in places) {
      // Calcula qué tan lejos está la posición actual del centro de este
      // lugar, en metros.
      final distance = _locationService.distanceBetween(
        currentLat,
        currentLng,
        place.location.latitude,
        place.location.longitude,
      );

      // Operador ternario: si la distancia es menor o igual al radio de
      // la geocerca, el nuevo estado es "arrived" (llegó); si no,
      // "left" (fuera del lugar).
      final newStatus =
          distance <= place.radiusMeters ? PlaceStatus.arrived : PlaceStatus.left;

      // Busca cuál era el último estado conocido para este lugar
      // (podría no existir todavía la primera vez, en cuyo caso "previous"
      // es null).
      final previous = _lastStatus[place.id];
      // Solo si el estado es DISTINTO al anterior, se considera un evento
      // real (evita repetir "llegaste" en cada lectura de GPS mientras la
      // persona sigue parada dentro del mismo lugar).
      if (previous != newStatus) {
        _lastStatus[place.id] = newStatus; // actualiza la "memoria" para
                                            // la próxima comparación.
        changes.add(MapEntry(place, newStatus));
      }
    }

    return changes;
  }
}
