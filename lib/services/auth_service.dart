// Paquete oficial de Firebase para autenticación de usuarios: registro,
// inicio de sesión, cierre de sesión, recuperación de contraseña, etc. Es
// el que sabe "hablar" con el servidor de Firebase Authentication.
import 'package:firebase_auth/firebase_auth.dart';
// Paquete oficial de Firebase para la base de datos Cloud Firestore.
import 'package:cloud_firestore/cloud_firestore.dart';
// Nuestro modelo de datos del usuario (ver models/user_model.dart).
import '../models/user_model.dart';

/// Encapsula todas las operaciones de autenticación.
// Esta clase pertenece a la capa "services": no guarda estado que la
// interfaz observe (eso lo hace AuthProvider más arriba en la cadena), ni
// dibuja nada. Su única responsabilidad es hablar con Firebase
// Authentication y Firestore, y devolver resultados simples (o lanzar un
// error si algo falla) para que AuthProvider los use.
class AuthService {
  // "FirebaseAuth.instance" da acceso al único objeto ("singleton") que
  // representa la conexión de autenticación con el proyecto de Firebase
  // configurado en firebase_options.dart. Se guarda en una variable
  // privada (el guion bajo "_auth" al inicio del nombre hace que Dart
  // considere esta variable privada del archivo/clase, no accesible desde
  // afuera).
  final FirebaseAuth _auth = FirebaseAuth.instance;
  // Lo mismo pero para Firestore: el punto de entrada a la base de datos.
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Stream (flujo continuo de eventos) que emite un valor cada vez que
  // cambia el estado de sesión: cuando alguien inicia sesión, emite el
  // objeto User; cuando cierra sesión, emite null. AuthProvider se
  // suscribe a este stream para enterarse en tiempo real de cambios de
  // sesión (por ejemplo, si el token expira). "User?" es el tipo propio de
  // Firebase Auth que representa a un usuario autenticado (distinto de
  // nuestro UserModel, que es el documento de Firestore con más datos como
  // el nombre o la foto).
  Stream<User?> get authStateChanges => _auth.authStateChanges();
  // Getter de acceso directo (no en tiempo real) al usuario actualmente
  // autenticado, si lo hay.
  User? get currentUser => _auth.currentUser;

  // Registra una cuenta nueva. "async" permite usar "await" adentro para
  // esperar respuestas del servidor sin bloquear la app. Devuelve un
  // Future<UserModel>: una promesa de que, en algún momento, esta función
  // entregará un UserModel (o lanzará una excepción si algo sale mal, por
  // ejemplo si el correo ya está en uso).
  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
  }) async {
    // Le pide a Firebase Authentication que cree la cuenta con ese correo
    // y contraseña. "await" espera la respuesta del servidor antes de
    // seguir. "credential" contiene, entre otras cosas, el nuevo usuario
    // creado.
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    // "credential.user" podría ser null en teoría (por eso Firebase lo
    // tipa como User?), pero justo después de crear la cuenta con éxito
    // siempre existe; el "!" le dice a Dart "confía en mí, en este punto
    // no es null" (si en verdad lo fuera, lanzaría un error aquí mismo).
    final uid = credential.user!.uid;

    // Firebase Authentication solo guarda correo/contraseña — el nombre,
    // la foto, etc. se guardan aparte, como un documento propio en
    // Firestore. Aquí se arma ese documento en memoria.
    final newUser = UserModel(
      uid: uid,
      name: name,
      email: email,
      createdAt: DateTime.now(),
    );

    // "_firestore.collection('users')" apunta a la colección "users";
    // ".doc(uid)" apunta al documento específico con ese id (mismo id que
    // el uid de autenticación, para que sea fácil de relacionar);
    // ".set(...)" crea (o sobreescribe) ese documento con los datos
    // indicados. "newUser.toMap()" convierte el objeto Dart al
    // Map<String, dynamic> que Firestore necesita (ver user_model.dart).
    await _firestore.collection('users').doc(uid).set(newUser.toMap());
    return newUser;
  }

  // Inicia sesión con correo y contraseña ya existentes.
  Future<UserModel?> login({
    required String email,
    required String password,
  }) async {
    // Le pide a Firebase Authentication que valide esas credenciales
    // contra el servidor.
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    // Una vez autenticado, se busca el documento de Firestore con el
    // perfil completo de ese usuario (nombre, foto, etc). ".get()" hace
    // una lectura única (no un stream) del documento.
    final doc = await _firestore
        .collection('users')
        .doc(credential.user!.uid)
        .get();
    // "doc.exists" indica si el documento realmente existe en la base de
    // datos (podría no existir si, por algún motivo raro, la cuenta de
    // Authentication existe pero nunca se creó su perfil en Firestore).
    if (!doc.exists) return null;
    // "doc.data()!" obtiene el contenido del documento como
    // Map<String, dynamic> (el "!" asume que no es null, ya que
    // confirmamos arriba que el documento existe), y UserModel.fromMap lo
    // convierte en un objeto Dart.
    return UserModel.fromMap(doc.id, doc.data()!);
  }

  // Cierra la sesión actual.
  Future<void> logout() async {
    await _auth.signOut();
  }

  // Envía un correo de recuperación de contraseña a la dirección
  // indicada (funcionalidad estándar de Firebase Authentication, no
  // requiere que nosotros implementemos el envío de correos).
  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }
}
