import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/place_model.dart';
import '../services/firestore_service.dart';

/// Lugares importantes del círculo activo, en tiempo real. Fuente
/// única compartida por [PlacesScreen] (lista/CRUD) y [MapScreen]
/// (marcadores + geofencing vía [LocationProvider.updatePlaces]).
class PlacesProvider extends ChangeNotifier {
  final FirestoreService _firestoreService = FirestoreService();

  StreamSubscription<List<PlaceModel>>? _subscription;
  String? _circleId; // de qué círculo son los lugares que se están
                      // escuchando actualmente.
  List<PlaceModel> _places = [];

  List<PlaceModel> get places => _places;
  String? get circleId => _circleId;

  // Empieza a escuchar en tiempo real los lugares de un círculo.
  void loadPlaces(String circleId) {
    // Si ya se está escuchando ESTE MISMO círculo, no hace falta crear
    // una suscripción nueva (evita recrearla en cada rebuild de
    // MapScreen).
    if (_circleId == circleId) return;
    _circleId = circleId;
    _subscription?.cancel();
    _subscription = _firestoreService.watchPlaces(circleId).listen((places) {
      _places = places;
      notifyListeners();
    });
  }

  /// Limpia todo el estado (lugares, suscripción activa, círculo
  /// escuchado). Se llama al cerrar sesión (ver [MapScreen.dispose]):
  /// sin esto, este provider — que vive durante toda la vida de la app,
  /// no solo mientras hay sesión iniciada — seguía mostrando los
  /// lugares del usuario anterior hasta que el nuevo usuario entrara a
  /// un círculo con el mismo id (o, con cuentas nuevas sin círculo, no
  /// se limpiaba nunca).
  void clear() {
    _subscription?.cancel();
    _subscription = null;
    _circleId = null;
    _places = [];
    notifyListeners();
  }

  // Crea un lugar nuevo (delega a FirestoreService).
  Future<void> createPlace(PlaceModel place) {
    return _firestoreService.createPlace(place);
  }

  Future<void> deletePlace(String placeId) {
    return _firestoreService.deletePlace(placeId);
  }

  Future<void> updatePlacePhoto(String placeId, String photoUrl) {
    return _firestoreService.updatePlacePhoto(placeId, photoUrl);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
