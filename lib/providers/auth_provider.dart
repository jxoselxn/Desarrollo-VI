// "dart:async" trae las clases para trabajar con operaciones asíncronas
// más avanzadas que un simple Future; aquí se usa "StreamSubscription",
// el "control remoto" de una suscripción a un Stream (permite cancelarla
// más adelante).
import 'dart:async';
// De aquí se usa "ChangeNotifier", la clase base de Flutter que permite
// que un objeto "avise" a la interfaz cuando algo dentro de él cambió.
import 'package:flutter/foundation.dart';
// Plugin para elegir/tomar fotos; de aquí se usa el tipo "XFile" que
// representa el archivo elegido.
import 'package:image_picker/image_picker.dart';
// Plugin para consultar y pedir permisos del sistema (cámara, ubicación,
// notificaciones...).
import 'package:permission_handler/permission_handler.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/camera_service.dart';
import '../services/firestore_service.dart';

// "extends ChangeNotifier" es lo que convierte a esta clase en un
// "provider" observable: hereda la capacidad de "notifyListeners()"
// (avisar a todo el que esté escuchando que algo cambió) y de ser
// registrada en el MultiProvider de app.dart. AuthProvider es la fuente
// de verdad de "quién ha iniciado sesión ahora mismo" para toda la app.
class AuthProvider extends ChangeNotifier {
  // Instancias de los servicios de la capa de abajo, que sí hablan
  // directamente con Firebase.
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final CameraService _cameraService = CameraService();

  // Referencia a la suscripción activa al stream del perfil del usuario
  // (watchUser), guardada para poder cancelarla cuando cambie de usuario
  // o se cierre sesión — sin esto, quedarían "escuchas" viejas activas
  // en segundo plano, consumiendo datos innecesariamente (una fuga de
  // memoria/recursos).
  StreamSubscription<UserModel?>? _userSubscription;
  // El usuario actualmente logueado (con todos sus datos: nombre, foto,
  // círculos...), o null si no hay sesión iniciada.
  UserModel? _currentUser;
  bool _isLoading = false; // true mientras se está procesando un
                            // login/registro.
  bool _isUpdatingPhoto = false; // true mientras se está subiendo una
                                  // foto de perfil nueva.
  String? _errorMessage; // último mensaje de error a mostrar en pantalla,
                          // o null si no hay ninguno pendiente.

  // Getters públicos: la única forma en que las pantallas pueden LEER
  // este estado (nunca lo modifican directamente, todo cambio pasa por
  // los métodos de abajo, para mantener la lógica centralizada aquí).
  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get isUpdatingPhoto => _isUpdatingPhoto;
  String? get errorMessage => _errorMessage;
  // Getter calculado: no guarda su propio valor, lo deriva de
  // _currentUser en el momento en que se consulta.
  bool get isLoggedIn => _currentUser != null;

  // El constructor de la clase (se ejecuta una sola vez, cuando
  // MultiProvider crea la instancia de AuthProvider al arrancar la app).
  AuthProvider() {
    // Se suscribe al stream de Firebase Authentication que avisa cada vez
    // que cambia el estado de sesión (inicio, cierre, o incluso que
    // expiró el token).
    _authService.authStateChanges.listen((firebaseUser) {
      // Cada vez que cambia la sesión, primero se cancela cualquier
      // suscripción anterior al perfil de Firestore del usuario previo
      // (si la había), para no quedarnos escuchando los datos de otra
      // persona por error.
      _userSubscription?.cancel();
      if (firebaseUser == null) {
        // Se cerró sesión (o nunca hubo una): se limpia el usuario
        // actual y se avisa a la interfaz para que, por ejemplo, AuthGate
        // (en app.dart) vuelva a mostrar la pantalla de login.
        _currentUser = null;
        notifyListeners();
        return;
      }
      // Escucha en vivo (no una lectura única): así currentUser.circleIds
      // se actualiza solo apenas el usuario crea o se une a un círculo,
      // sin necesidad de reiniciar sesión.
      _userSubscription = _firestoreService.watchUser(firebaseUser.uid).listen((user) {
        _currentUser = user;
        notifyListeners();
      });
    });
  }

  // Registra una cuenta nueva. Devuelve "true"/"false" (en vez de lanzar
  // el error hacia arriba) para que la pantalla de registro pueda mostrar
  // un mensaje sin necesidad de un try/catch propio.
  Future<bool> register(String name, String email, String password) async {
    _setLoading(true);
    try {
      _currentUser = await _authService.register(
        name: name,
        email: email,
        password: password,
      );
      _errorMessage = null; // limpia cualquier error previo si esta vez
                             // sí funcionó.
      return true;
    } catch (e) {
      // "e" es el error/excepción capturado; ".toString()" lo convierte
      // en un texto legible para mostrarlo en pantalla.
      _errorMessage = e.toString();
      return false;
    } finally {
      // El bloque "finally" se ejecuta SIEMPRE, haya funcionado o no el
      // try — se usa para "apagar" el estado de carga sin importar el
      // resultado.
      _setLoading(false);
    }
  }

  // Inicia sesión con una cuenta ya existente. Mismo patrón que
  // register().
  Future<bool> login(String email, String password) async {
    _setLoading(true);
    try {
      _currentUser = await _authService.login(email: email, password: password);
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // Cierra la sesión actual.
  Future<void> logout() async {
    await _authService.logout();
    _currentUser = null;
    notifyListeners();
  }

  // Cambia el nombre del usuario actual.
  Future<bool> updateName(String name) async {
    final uid = _currentUser?.uid;
    // Si no hay sesión iniciada, o el nombre está vacío (después de
    // quitarle espacios con .trim()), no se hace nada.
    if (uid == null || name.trim().isEmpty) return false;
    try {
      await _firestoreService.updateUserName(uid, name.trim());
      // _currentUser se refresca solo vía watchUser.
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Toma/elige una foto, la sube a Cloudinary y la fija como foto de
  /// perfil. Esa misma URL se usa luego como ícono del marcador del
  /// usuario en el mapa (ver MapScreen).
  Future<bool> updatePhoto({required bool fromCamera}) async {
    final uid = _currentUser?.uid;
    if (uid == null) return false;

    _isUpdatingPhoto = true;
    _errorMessage = null;
    notifyListeners(); // avisa a la interfaz para que muestre el
                        // indicador de carga (isUpdatingPhoto = true).
    try {
      if (fromCamera) {
        // Antes de siquiera intentar abrir la cámara, revisa si el
        // permiso ya fue denegado "para siempre" — así se puede mostrar
        // un mensaje útil (con instrucciones) en vez del error genérico
        // que daría el sistema operativo.
        final cameraStatus = await Permission.camera.status;
        if (cameraStatus.isPermanentlyDenied) {
          _errorMessage =
              'El permiso de cámara está bloqueado. Ve a Ajustes del teléfono → '
              'Apps → LifeTrack → Permisos, y actívalo.';
          return false;
        }
      }

      // Abre la cámara o la galería según lo que haya pedido la
      // pantalla.
      final XFile? photo = fromCamera
          ? await _cameraService.capturePhoto()
          : await _cameraService.pickFromGallery();
      if (photo == null) {
        // El usuario canceló sin elegir foto, o (si venía de la cámara)
        // el permiso fue denegado justo en ese momento — se distingue
        // para dar un mensaje más preciso en el segundo caso.
        if (fromCamera && (await Permission.camera.status).isDenied) {
          _errorMessage = 'No se pudo abrir la cámara: falta el permiso de cámara.';
        }
        return false;
      }

      // Sube la foto elegida a Cloudinary y guarda su URL pública como
      // foto de perfil del usuario en Firestore.
      final url = await _cameraService.uploadProfilePhoto(photo, uid);
      await _firestoreService.updateUserPhoto(uid, url);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isUpdatingPhoto = false;
      notifyListeners();
    }
  }

  // Quita la foto de perfil (queda con la inicial del nombre como ícono,
  // según la lógica de la pantalla de perfil).
  Future<bool> removePhoto() async {
    final uid = _currentUser?.uid;
    if (uid == null) return false;
    try {
      await _firestoreService.updateUserPhoto(uid, null);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  // Método auxiliar privado para cambiar "_isLoading" y avisar a la
  // interfaz en un solo paso, evitando repetir estas dos líneas en cada
  // método.
  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  // "dispose()" es un método especial que Flutter llama automáticamente
  // cuando este provider deja de existir (en la práctica, casi nunca
  // ocurre para los providers de MultiProvider, que viven mientras vive
  // la app entera, pero es buena práctica implementarlo siempre).
  // "@override" indica que se está redefiniendo un método que ya existía
  // en la clase padre (ChangeNotifier).
  @override
  void dispose() {
    // Cancela la suscripción activa para no dejar un "oyente" de
    // Firestore corriendo en el vacío.
    _userSubscription?.cancel();
    // Llama también a la versión original de dispose() de ChangeNotifier,
    // para que haga su propia limpieza interna.
    super.dispose();
  }
}
