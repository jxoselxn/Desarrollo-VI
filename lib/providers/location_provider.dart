// Da acceso a "Timer" (temporizador) y "StreamSubscription".
import 'dart:async';
// De aquí se usa "GeoPoint", el tipo de coordenada de Firestore.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
// De aquí se usa "Position" (el tipo de dato que entrega el GPS: latitud,
// longitud, altitud, precisión, etc.).
import 'package:geolocator/geolocator.dart';
import '../models/place_model.dart';
import '../services/location_service.dart';
import '../services/geofence_service.dart';
import '../services/firestore_service.dart';
import '../services/background_location_service.dart';

/// Gestiona la posición del usuario actual, la transmite a Firestore
/// y evalúa las geocercas de sus lugares importantes.
// Este es uno de los providers más importantes del proyecto: es el
// responsable de resolver el bug original de "la ubicación se actualiza
// con mucho retraso" (ver bitácora de errores del documento técnico).
class LocationProvider extends ChangeNotifier {
  final LocationService _locationService = LocationService();
  final FirestoreService _firestoreService = FirestoreService();
  // "late final" significa "esta variable es final (no cambia después de
  // asignada), pero no se inicializa aquí mismo, sino más adelante (en el
  // constructor) — antes de ese punto, Dart no deja usarla". Se usa
  // porque GeofenceService necesita recibir _locationService como
  // argumento, y eso solo se puede hacer dentro del cuerpo del
  // constructor, no en la misma línea de declaración.
  late final GeofenceService _geofenceService;

  StreamSubscription<Position>? _positionSubscription; // la suscripción
      // activa al stream de posiciones del GPS (ver LocationService).
  Timer? _fallbackTimer; // el temporizador de respaldo que fuerza una
                          // lectura de posición cada cierto tiempo.
  Position? _currentPosition; // última posición conocida del usuario.
  String? _userId; // uid del usuario cuya ubicación se está rastreando.
  List<PlaceModel> _places = const []; // lugares actuales del círculo
      // activo, usados para el geofencing.
  final List<String> _recentPlaceEvents = []; // historial en memoria de
      // textos como "Llegó a Casa" (no se persiste en Firestore, es solo
      // para mostrar en pantalla mientras la app está abierta).

  // Constructor: como GeofenceService necesita recibir _locationService
  // (que ya debe existir) como argumento, esa construcción se hace aquí
  // adentro en vez de en la misma línea de declaración del campo.
  LocationProvider() {
    _geofenceService = GeofenceService(_locationService);
  }

  Position? get currentPosition => _currentPosition;
  List<String> get recentPlaceEvents => _recentPlaceEvents;

  /// Actualiza la lista de lugares usada para el geofencing sin
  /// reiniciar el tracking. Se llama cada vez que cambian los lugares
  /// del círculo activo (ver [PlacesProvider]).
  // Nótese que este método NO llama a notifyListeners(): solo actualiza
  // el campo interno _places que se usa la próxima vez que llegue una
  // posición nueva (ver _handlePosition más abajo) — no hace falta
  // redibujar nada solo porque cambió la lista de lugares en sí.
  void updatePlaces(List<PlaceModel> places) {
    _places = places;
  }

  /// Inicia el seguimiento en tiempo real. [userId] se usa para
  /// actualizar el documento del usuario en Firestore. [places] son
  /// los lugares del círculo activo, usados para el geofencing (se
  /// pueden actualizar después con [updatePlaces]).
  Future<void> startTracking(String userId, List<PlaceModel> places) async {
    // Pide permiso de ubicación; si el usuario lo niega, no se puede
    // continuar.
    final granted = await _locationService.ensurePermission();
    if (!granted) return;

    _userId = userId;
    _places = places;

    // Ubicación en segundo plano: notificación persistente + permisos
    // (batería/notificaciones). No bloquea el tracking en primer
    // plano si algo de esto falla (ej. usuario niega batería).
    // "try/catch" con un catch vacío ("catch (_) {}") es una forma
    // deliberada de decir "intenta esto, pero si falla, no es grave, el
    // resto de la app debe seguir funcionando igual" — activar el
    // seguimiento en segundo plano es un "extra", no algo sin lo cual la
    // app deba detenerse.
    try {
      await BackgroundLocationService.requestPermissions();
      await BackgroundLocationService.start();
    } catch (_) {
      // El tracking en primer plano sigue funcionando igual.
    }

    // Primer fix inmediato: no esperar al primer evento del stream
    // (que puede tardar si el usuario está quieto), así el mapa
    // arranca centrado en la posición real desde el primer frame.
    // Esta es justamente la corrección del bug de "delay": antes solo se
    // esperaba al stream de abajo, que podía tardar mucho o no disparar
    // nada si el usuario no se movía.
    try {
      final initialPosition = await _locationService.getCurrentPosition();
      await _handlePosition(initialPosition);
    } catch (_) {
      // Se ignora: el stream/timer de respaldo seguirán intentando.
    }

    // Se suscribe al stream continuo de posiciones (se dispara cada vez
    // que el GPS detecta un movimiento de al menos 8 metros).
    // "_handlePosition" (sin paréntesis) se pasa como referencia a la
    // función, no se está llamando aquí mismo — Dart la va a ejecutar
    // automáticamente cada vez que el stream emita una nueva posición.
    _positionSubscription =
        _locationService.watchPosition(distanceFilterMeters: 8).listen(
      _handlePosition,
    );

    // Respaldo por tiempo: si el usuario no se mueve lo suficiente
    // para disparar el stream (distanceFilter), igual refrescamos la
    // posición cada ~12s, similar a la cadencia de Life360.
    // "Timer.periodic(duración, callback)" ejecuta ese callback una y
    // otra vez, cada esa cantidad de tiempo, hasta que se cancele
    // manualmente (ver stopTracking). El "(_)" en el callback es el
    // propio Timer que se recibe como argumento (aquí no se usa, de ahí
    // el guion bajo).
    _fallbackTimer = Timer.periodic(const Duration(seconds: 12), (_) async {
      try {
        final position = await _locationService.getCurrentPosition();
        await _handlePosition(position);
      } catch (_) {
        // Sin señal GPS momentánea: se reintenta en el próximo tick.
      }
    });
  }

  // Método central: se ejecuta cada vez que llega una nueva posición
  // (venga del primer fix, del stream, o del temporizador de respaldo).
  // Guarda la posición, la sube a Firestore, y evalúa el geofencing.
  Future<void> _handlePosition(Position position) async {
    _currentPosition = position;

    if (_userId != null) {
      // Sube la nueva posición al documento del usuario en Firestore —
      // este es el paso que hace que los demás miembros del círculo vean
      // el marcador moverse en tiempo real en sus propios mapas.
      await _firestoreService.updateUserLocation(
        _userId!,
        GeoPoint(position.latitude, position.longitude),
      );
    }

    // Le pregunta a GeofenceService si, comparando esta nueva posición
    // contra los lugares actuales, hubo algún cambio (entró o salió de
    // algún lugar).
    final changes = _geofenceService.evaluate(
      currentLat: position.latitude,
      currentLng: position.longitude,
      places: _places,
    );

    // Por cada cambio detectado, arma un texto legible y lo agrega al
    // principio de la lista de eventos recientes ("insert(0, ...)" en vez
    // de "add(...)" para que el más nuevo quede primero).
    for (final change in changes) {
      final label = change.value == PlaceStatus.arrived
          ? 'Llegó a ${change.key.name}'
          : 'Salió de ${change.key.name}';
      _recentPlaceEvents.insert(0, label);
    }

    // Avisa a la interfaz (el mapa, principalmente) que hay datos nuevos
    // para redibujar.
    notifyListeners();
  }

  // Detiene el seguimiento por completo: cancela el stream y el
  // temporizador, limpia el usuario asociado, y apaga el servicio en
  // segundo plano.
  void stopTracking() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _userId = null;
    // ".catchError((_) {})" sobre un Future es la forma de decir "si esto
    // falla, ignora el error silenciosamente" sin necesidad de un bloque
    // try/catch completo — apropiado aquí porque detener un servicio que
    // tal vez ni siquiera estaba corriendo no debería nunca romper el
    // cierre de sesión del usuario.
    BackgroundLocationService.stop().catchError((_) {});
  }

  @override
  void dispose() {
    stopTracking();
    super.dispose();
  }
}
