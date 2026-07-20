import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/circle_model.dart';
import '../models/user_model.dart';
import '../services/firestore_service.dart';

// Provider (ChangeNotifier) que guarda todo el estado relacionado a
// círculos: a cuáles pertenece el usuario, cuál está activo ahora mismo
// (el que se muestra en el mapa), y quiénes son sus miembros.
class CircleProvider extends ChangeNotifier {
  final FirestoreService _firestoreService = FirestoreService();

  // Guarda la última lista de circleIds que se usó para suscribirse, para
  // poder comparar en la próxima llamada a loadCircles() y evitar volver
  // a crear la misma suscripción si no cambió nada.
  List<String> _watchedCircleIds = [];
  // "StreamSubscription?" es el "control remoto" de una suscripción
  // activa a un stream; se guarda para poder cancelarla más adelante
  // (evitar fugas de memoria/datos innecesarios) cuando cambie a qué hay
  // que escuchar.
  StreamSubscription<List<CircleModel>>? _circlesSubscription;
  StreamSubscription<List<UserModel>>? _membersSubscription;

  List<CircleModel> _circles = []; // todos los círculos del usuario.
  CircleModel? _activeCircle; // cuál de esos círculos está seleccionado
                               // ahora mismo (el que se ve en el mapa).
  List<UserModel> _membersLocations = []; // los usuarios (con su última
                                           // ubicación) que pertenecen al
                                           // círculo activo.

  // Getters de solo lectura para que las pantallas consulten este
  // estado.
  List<CircleModel> get circles => _circles;
  CircleModel? get activeCircle => _activeCircle;
  List<UserModel> get membersLocations => _membersLocations;

  /// Se llama en cada build de [MapScreen] con los `circleIds` vigentes
  /// del usuario (ahora en vivo, ver [AuthProvider]). Antes esta lista
  /// se capturaba una sola vez al iniciar sesión, así que un círculo
  /// recién creado o unido nunca aparecía hasta reiniciar la app.
  void loadCircles(List<String> circleIds) {
    // "listEquals" (de package:flutter/foundation.dart) compara dos
    // listas elemento por elemento. Si la lista de circleIds recibida es
    // exactamente igual a la que ya se estaba escuchando, no hace falta
    // hacer nada — esto evita crear una suscripción nueva a Firestore
    // cada vez que MapScreen se reconstruye (que puede pasar muy seguido)
    // aunque los círculos del usuario no hayan cambiado en absoluto.
    if (listEquals(_watchedCircleIds, circleIds)) return;
    // "List.of(circleIds)" crea una copia nueva de la lista (no solo una
    // referencia a la misma), para que futuras modificaciones de la
    // lista original no afecten a esta copia guardada.
    _watchedCircleIds = List.of(circleIds);

    // Cancela cualquier suscripción anterior antes de crear la nueva —
    // sin esto quedarían varias suscripciones activas a la vez,
    // desperdiciando recursos y potencialmente causando actualizaciones
    // duplicadas.
    _circlesSubscription?.cancel();
    // Se suscribe en tiempo real a los círculos correspondientes a esos
    // ids. Cada vez que cualquiera de esos documentos cambie en
    // Firestore (o se agregue/quite un círculo de la lista), este
    // callback se ejecuta de nuevo con la lista actualizada.
    _circlesSubscription = _firestoreService.watchUserCircles(circleIds).listen((circles) {
      _circles = circles;
      // Revisa si el círculo que estaba activo sigue existiendo dentro de
      // la nueva lista de círculos (podría haber dejado de existir si el
      // usuario salió de él desde otro dispositivo, por ejemplo).
      final activeStillValid =
          _activeCircle != null && circles.any((c) => c.id == _activeCircle!.id);
      if (!activeStillValid) {
        if (circles.isNotEmpty) {
          // Si el círculo activo ya no es válido pero hay otros
          // disponibles, se selecciona automáticamente el primero.
          setActiveCircle(circles.first);
        } else {
          // Se quedó sin círculos (ej. salió del único que tenía): no
          // dejar el círculo activo apuntando a uno que ya no existe.
          _activeCircle = null;
          _membersSubscription?.cancel();
          _membersLocations = [];
          notifyListeners();
        }
      } else {
        // El círculo activo sigue siendo válido: solo se avisa del
        // cambio (por ejemplo, se actualizó su nombre) sin tener que
        // volver a elegir uno activo.
        notifyListeners();
      }
    });
  }

  // Cambia cuál es el círculo "activo" (el que se muestra en el mapa) y
  // empieza a escuchar en tiempo real a sus miembros.
  void setActiveCircle(CircleModel circle) {
    _activeCircle = circle;
    _watchMembers(circle.id);
    notifyListeners();
  }

  // Se suscribe en tiempo real a la lista de usuarios que pertenecen a un
  // círculo específico (sus ubicaciones, nombres, fotos...).
  void _watchMembers(String circleId) {
    _membersSubscription?.cancel();
    _membersSubscription = _firestoreService.watchUsersInCircle(circleId).listen((users) {
      _membersLocations = users;
      notifyListeners();
    });
  }

  // Crea un círculo nuevo (delega toda la lógica real a FirestoreService).
  Future<CircleModel> createCircle(String name, String ownerId) {
    return _firestoreService.createCircle(name, ownerId);
  }

  // Une al usuario a un círculo existente usando su código de invitación.
  Future<void> joinCircle(String inviteCode, String userId) {
    return _firestoreService.joinCircleByInviteCode(inviteCode, userId);
  }

  Future<void> updateCircleName(String circleId, String name) {
    return _firestoreService.updateCircleName(circleId, name);
  }

  /// Deja el círculo. Si era el activo, se limpia de inmediato en vez
  /// de esperar la vuelta del stream de Firestore.
  Future<void> leaveCircle(String circleId, String userId) async {
    await _firestoreService.leaveCircle(circleId, userId);
    if (_activeCircle?.id == circleId) {
      // Se limpia el estado local INMEDIATAMENTE (sin esperar a que
      // llegue la próxima actualización del stream de watchUserCircles),
      // para que la interfaz reaccione al instante en vez de mostrar por
      // un momento un círculo del que el usuario ya salió.
      _activeCircle = null;
      _membersSubscription?.cancel();
      _membersLocations = [];
      notifyListeners();
    }
  }

  /// Miembros de cualquier círculo (no solo el activo) — para ver la
  /// lista de integrantes al entrar al detalle de un círculo desde
  /// [CirclesScreen], sin necesidad de activarlo primero.
  Stream<List<UserModel>> watchMembersOf(String circleId) {
    return _firestoreService.watchUsersInCircle(circleId);
  }

  /// Limpia todo el estado (círculos, círculo activo, miembros,
  /// suscripciones activas). Se llama al cerrar sesión (ver
  /// [MapScreen.dispose]): este provider vive durante toda la vida de
  /// la app, no solo mientras hay sesión iniciada, así que sin esto una
  /// cuenta nueva podía ver — aunque fuera solo un instante, hasta que
  /// llegara la próxima actualización de Firestore — los círculos y
  /// miembros de la cuenta anterior.
  void clear() {
    _circlesSubscription?.cancel();
    _membersSubscription?.cancel();
    _circlesSubscription = null;
    _membersSubscription = null;
    _watchedCircleIds = [];
    _circles = [];
    _activeCircle = null;
    _membersLocations = [];
    notifyListeners();
  }

  @override
  void dispose() {
    // Cancela ambas suscripciones activas al destruirse el provider, para
    // no dejar "oyentes" de Firestore corriendo sin necesidad.
    _circlesSubscription?.cancel();
    _membersSubscription?.cancel();
    super.dispose();
  }
}
