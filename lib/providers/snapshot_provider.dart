import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/snapshot_model.dart';
import '../services/camera_service.dart';
import '../services/firestore_service.dart';
import '../services/location_service.dart';

// Provider que guarda la lista de instantáneas del círculo activo y
// maneja todo el proceso de "tomar y publicar una foto nueva".
class SnapshotProvider extends ChangeNotifier {
  final CameraService _cameraService = CameraService();
  final FirestoreService _firestoreService = FirestoreService();
  final LocationService _locationService = LocationService();

  StreamSubscription<List<SnapshotModel>>? _subscription;
  String? _circleId; // círculo cuyas instantáneas se están escuchando.
  List<SnapshotModel> _snapshots = [];
  bool _isUploading = false; // true mientras se está subiendo una foto
                              // nueva a Cloudinary/Firestore.

  List<SnapshotModel> get snapshots => _snapshots;
  bool get isUploading => _isUploading;
  // Mensaje de error al CARGAR la lista de instantáneas (por ejemplo, un
  // índice de Firestore faltante), o null si no hay ninguno.
  String? get loadError => _loadError;
  String? _loadError;
  // Mensaje de error al PUBLICAR una instantánea nueva (permiso de
  // cámara denegado, fallo de red al subir a Cloudinary, etc.).
  String? get publishError => _publishError;
  String? _publishError;

  // Empieza a escuchar en tiempo real las instantáneas de un círculo.
  void loadSnapshots(String circleId) {
    if (_circleId == circleId) return; // evita recrear la suscripción si
                                        // ya se está escuchando este
                                        // mismo círculo.
    _circleId = circleId;
    _subscription?.cancel();
    _subscription = _firestoreService.watchSnapshots(circleId).listen(
      // Primer callback: se ejecuta cuando llega una lista nueva de
      // instantáneas correctamente.
      (list) {
        _loadError = null; // si antes había un error, se limpia apenas
                            // vuelve a funcionar.
        _snapshots = list;
        notifyListeners();
      },
      // "onError" es un segundo callback opcional de ".listen()": se
      // ejecuta si el STREAM MISMO falla (no un dato en particular, sino
      // la consulta completa), por ejemplo si Firestore rechaza la
      // consulta por falta de un índice compuesto. Sin este manejo
      // explícito, ese error quedaría como una excepción sin capturar en
      // algún lugar del código, y las instantáneas de otros miembros del
      // círculo simplemente nunca aparecerían, sin ningún mensaje visible
      // que explicara por qué — este fue justamente uno de los bugs reales
      // documentados en el informe técnico.
      onError: (Object e) {
        // Ej. falta un índice compuesto en Firestore: sin esto, el
        // error queda como excepción no manejada y las instantáneas
        // de otros miembros nunca cargan sin explicación visible.
        // "debugPrint" imprime el mensaje en la consola de depuración
        // (solo visible mientras se desarrolla, no en producción) — útil
        // para diagnosticar sin necesidad de mostrárselo también al
        // usuario final.
        debugPrint('Error al cargar instantáneas: $e');
        _loadError = e.toString();
        notifyListeners();
      },
    );
  }

  /// Captura una foto con la cámara, obtiene la ubicación actual y
  /// crea la instantánea completa (sube imagen + guarda documento).
  Future<bool> captureAndPublishSnapshot({
    required String userId,
    required String circleId,
    String? caption,
  }) async {
    _isUploading = true;
    _publishError = null;
    notifyListeners();
    try {
      // image_picker a veces devuelve `null` en silencio si el
      // permiso de cámara fue denegado, sin distinguirlo de que el
      // usuario simplemente canceló — se revisa el permiso primero
      // para poder avisar exactamente qué pasó.
      final cameraStatus = await Permission.camera.status;
      if (cameraStatus.isPermanentlyDenied) {
        _publishError =
            'El permiso de cámara está bloqueado. Ve a Ajustes del teléfono → '
            'Apps → LifeTrack → Permisos, y actívalo.';
        return false;
      }

      // Abre la cámara y espera la foto.
      final photo = await _cameraService.capturePhoto();
      if (photo == null) {
        // Vuelve a revisar el permiso DESPUÉS del intento: si en este
        // punto está denegado, es casi seguro que esa fue la causa real
        // de que "photo" saliera null (no una cancelación voluntaria).
        final statusAfter = await Permission.camera.status;
        _publishError = statusAfter.isDenied
            ? 'No se pudo abrir la cámara: falta el permiso de cámara.'
            : null; // el usuario canceló a propósito, no es un error
        return false;
      }

      // Obtiene la posición GPS actual, para asociarla a la foto (así se
      // puede mostrar dónde se tomó cada instantánea).
      final position = await _locationService.getCurrentPosition();
      // Sube la imagen a Cloudinary y obtiene su URL pública.
      final imageUrl = await _cameraService.uploadSnapshot(photo, userId);

      // Arma el documento completo de la instantánea en memoria.
      final snapshot = SnapshotModel(
        id: _firestoreService.newId('snapshots'),
        userId: userId,
        circleId: circleId,
        imageUrl: imageUrl,
        location: GeoPoint(position.latitude, position.longitude),
        caption: caption,
        createdAt: DateTime.now(),
      );

      // Lo guarda en Firestore — a partir de aquí, el stream de
      // loadSnapshots() de todos los miembros del círculo (incluido este
      // mismo dispositivo) va a recibir esta instantánea nueva
      // automáticamente.
      await _firestoreService.createSnapshot(snapshot);
      return true;
    } catch (e) {
      debugPrint('Error al publicar instantánea: $e');
      _publishError = e.toString();
      return false;
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }

  /// Borra una instantánea (solo el dueño puede, ver firestore.rules).
  Future<void> deleteSnapshot(String snapshotId) {
    return _firestoreService.deleteSnapshot(snapshotId);
  }

  /// Limpia todo el estado (instantáneas, errores, suscripción activa,
  /// círculo escuchado). Se llama al cerrar sesión (ver
  /// [MapScreen.dispose]): igual que [PlacesProvider.clear], evita que
  /// una cuenta nueva vea, aunque sea brevemente, las instantáneas de la
  /// cuenta anterior.
  void clear() {
    _subscription?.cancel();
    _subscription = null;
    _circleId = null;
    _snapshots = [];
    _loadError = null;
    _publishError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
