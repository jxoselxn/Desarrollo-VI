import 'package:cloud_firestore/cloud_firestore.dart';
// Paquete externo que genera identificadores únicos universales (UUID):
// cadenas de texto aleatorias con altísima probabilidad de no repetirse
// nunca. Se usa aquí solo para generar el código de invitación de un
// círculo.
import 'package:uuid/uuid.dart';
import '../models/user_model.dart';
import '../models/circle_model.dart';
import '../models/place_model.dart';
import '../models/snapshot_model.dart';
import '../models/comment_model.dart';

/// Centraliza el acceso a las colecciones de Firestore.
/// Mantener toda la lógica de queries aquí facilita testear y
/// documentar el modelo de datos para el informe del curso.
// Esta es la clase más grande de la capa "services": es la ÚNICA parte de
// la app que habla directamente con Cloud Firestore. Todos los providers
// (AuthProvider, CircleProvider, etc.) pasan por aquí en vez de escribir
// consultas de Firestore por su cuenta — así, si algún día cambiara cómo
// se guarda algo en la base de datos, solo hay que tocar este archivo.
class FirestoreService {
  // Punto de entrada a la base de datos Firestore del proyecto.
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  // Instancia del generador de identificadores únicos (constante, no
  // necesita configuración).
  final Uuid _uuid = const Uuid();

  // ---------- USERS ----------
  // Lee UNA VEZ (no en tiempo real) el documento de un usuario por su uid.
  // "async" porque toda comunicación con Firestore tarda un tiempo
  // (implica una llamada de red).
  Future<UserModel?> getUser(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return UserModel.fromMap(doc.id, doc.data()!);
  }

  // Actualiza solo los campos de ubicación del usuario (no reescribe todo
  // el documento). ".update({...})" modifica únicamente las claves que se
  // le pasen, dejando el resto del documento intacto — a diferencia de
  // ".set(...)", que reemplazaría el documento completo.
  Future<void> updateUserLocation(String uid, GeoPoint location) async {
    await _db.collection('users').doc(uid).update({
      'lastLocation': location,
      // Timestamp.now() captura la fecha/hora del servidor de Firestore
      // en el momento de guardar, en su formato interno.
      'lastLocationUpdate': Timestamp.now(),
    });
  }

  Future<void> updateUserName(String uid, String name) async {
    await _db.collection('users').doc(uid).update({'name': name});
  }

  /// [photoUrl] en `null` borra la foto de perfil (queda con inicial).
  Future<void> updateUserPhoto(String uid, String? photoUrl) async {
    await _db.collection('users').doc(uid).update({'photoUrl': photoUrl});
  }

  /// Escucha en tiempo real el propio documento del usuario. A
  /// diferencia de [getUser] (lectura única), esto permite que
  /// `circleIds` se refresque solo apenas el usuario crea o se une a
  /// un círculo, sin tener que cerrar sesión y volver a entrar.
  // Un "Stream" es, a diferencia de un Future (que entrega UN solo valor y
  // termina), un flujo continuo de valores a lo largo del tiempo: cada vez
  // que el documento cambia en el servidor (lo edite quien sea, desde
  // cualquier dispositivo), Firestore manda automáticamente la versión
  // nueva a todos los que estén "escuchando" este stream.
  Stream<UserModel?> watchUser(String uid) {
    // ".snapshots()" es el método de Firestore que abre esa escucha en
    // tiempo real de un documento (en vez de ".get()", que es una lectura
    // única). ".map(...)" transforma cada valor que llega del stream (un
    // DocumentSnapshot "crudo" de Firestore) en un UserModel de Dart ya
    // tipado, aplicando la misma lógica de fromMap que en las demás
    // lecturas.
    return _db.collection('users').doc(uid).snapshots().map(
          (doc) => doc.exists ? UserModel.fromMap(doc.id, doc.data()!) : null,
        );
  }

  /// Escucha en tiempo real a todos los miembros de una lista de círculos.
  Stream<List<UserModel>> watchUsersInCircle(String circleId) {
    return _db
        .collection('users')
        // ".where('circleIds', arrayContains: circleId)" es un filtro de
        // Firestore que selecciona solo los documentos de usuario cuyo
        // campo "circleIds" (una lista) contiene ese circleId específico
        // — es decir, todos los miembros de ese círculo.
        .where('circleIds', arrayContains: circleId)
        .snapshots() // convierte la consulta en un stream en tiempo real.
        // Cada valor que llega es un QuerySnapshot (varios documentos a
        // la vez); "snap.docs" es la lista de documentos encontrados, y
        // se convierte cada uno en un UserModel con ".map(...).toList()".
        .map((snap) =>
            snap.docs.map((d) => UserModel.fromMap(d.id, d.data())).toList());
  }

  // ---------- CIRCLES ----------
  // Crea un círculo nuevo y lo asocia al usuario que lo crea.
  Future<CircleModel> createCircle(String name, String ownerId) async {
    // ".doc()" sin argumentos le pide a Firestore que genere un ID nuevo y
    // aleatorio para un documento que todavía no existe (sin guardar nada
    // todavía); ".id" extrae ese ID generado, para poder usarlo ya mismo
    // en el objeto CircleModel antes de guardarlo.
    final id = _db.collection('circles').doc().id;
    final circle = CircleModel(
      id: id,
      name: name,
      ownerId: ownerId,
      memberIds: [ownerId], // al crearlo, el único miembro es quien lo
                             // creó.
      // Genera un UUID (larguísimo), toma solo los primeros 6 caracteres
      // y los pasa a mayúsculas, para tener un código de invitación corto
      // y fácil de compartir de palabra o por mensaje.
      inviteCode: _uuid.v4().substring(0, 6).toUpperCase(),
      createdAt: DateTime.now(),
    );
    // Guarda el documento del círculo.
    await _db.collection('circles').doc(id).set(circle.toMap());
    // Además, agrega este círculo a la lista "circleIds" del usuario
    // creador. "FieldValue.arrayUnion([id])" es una instrucción especial
    // de Firestore que dice "agrega este valor a la lista, pero solo si
    // no está ya" — evita tener que leer la lista completa primero para
    // luego escribirla de vuelta con el valor añadido a mano.
    await _db.collection('users').doc(ownerId).update({
      'circleIds': FieldValue.arrayUnion([id]),
    });
    return circle;
  }

  // Une a un usuario a un círculo existente, a partir de su código de
  // invitación.
  Future<void> joinCircleByInviteCode(String inviteCode, String userId) async {
    // Busca, entre todos los círculos, el que tenga exactamente ese
    // código de invitación. ".limit(1)" le dice a Firestore que se
    // detenga apenas encuentre un resultado (los códigos deberían ser
    // únicos, así que nunca debería haber más de uno).
    final query = await _db
        .collection('circles')
        .where('inviteCode', isEqualTo: inviteCode)
        .limit(1)
        .get();
    // "query.docs" es la lista de documentos encontrados; si está vacía,
    // el código no corresponde a ningún círculo real.
    if (query.docs.isEmpty) {
      // "throw Exception(...)" interrumpe la ejecución de esta función
      // lanzando un error con ese mensaje. Quien llamó a esta función
      // (CircleProvider) debe rodearla con try/catch para capturar este
      // error y mostrárselo al usuario.
      throw Exception('Código de invitación no válido');
    }
    // "query.docs.first" toma el primer (y único) resultado.
    final circleDoc = query.docs.first;
    // ".reference" da acceso al documento real de Firestore para poder
    // modificarlo; se agrega el uid del nuevo miembro a la lista
    // memberIds del círculo.
    await circleDoc.reference.update({
      'memberIds': FieldValue.arrayUnion([userId]),
    });
    // Y en el otro sentido: se agrega el id de este círculo a la lista
    // circleIds del usuario.
    await _db.collection('users').doc(userId).update({
      'circleIds': FieldValue.arrayUnion([circleDoc.id]),
    });
  }

  Future<void> updateCircleName(String circleId, String name) async {
    await _db.collection('circles').doc(circleId).update({'name': name});
  }

  /// Saca al usuario del círculo (en ambos sentidos: `memberIds` del
  /// círculo y `circleIds` del usuario). Si era el último miembro, se
  /// borra el círculo entero en vez de dejarlo huérfano.
  Future<void> leaveCircle(String circleId, String userId) async {
    final circleRef = _db.collection('circles').doc(circleId);
    // "FieldValue.arrayRemove([userId])" es lo opuesto a arrayUnion: quita
    // ese valor específico de la lista, si estaba presente.
    await circleRef.update({
      'memberIds': FieldValue.arrayRemove([userId]),
    });
    await _db.collection('users').doc(userId).update({
      'circleIds': FieldValue.arrayRemove([circleId]),
    });

    // Después de quitarlo, se vuelve a leer el documento del círculo para
    // ver si quedó sin ningún miembro.
    final updatedDoc = await circleRef.get();
    final memberIds = List<String>.from(updatedDoc.data()?['memberIds'] ?? []);
    if (memberIds.isEmpty) {
      // "try { ... } catch (_) { ... }" intenta ejecutar el código de
      // adentro; si lanza un error, en vez de que ese error se propague y
      // rompa la operación completa de "salir del círculo", simplemente
      // se ignora (el guion bajo "_" en el catch significa "no me importa
      // cuál fue el error, no lo voy a usar").
      try {
        await circleRef.delete();
      } catch (_) {
        // Las reglas actuales solo dejan borrar al dueño; si el
        // último en salir no lo era, el círculo queda vacío pero sin
        // miembros no vuelve a aparecer para nadie de todas formas.
      }
    }
  }

  // Escucha en tiempo real todos los círculos a los que pertenece un
  // usuario (dada su lista de circleIds).
  Stream<List<CircleModel>> watchUserCircles(List<String> circleIds) {
    // Si el usuario no pertenece a ningún círculo todavía, Firestore no
    // permite hacer un "whereIn" con una lista vacía (lanzaría un error),
    // así que se devuelve directamente un stream que emite una lista
    // vacía, sin siquiera consultar la base de datos.
    // "Stream.value([])" crea un stream "de mentira" que solo emite ese
    // único valor y nunca más cambia — útil para casos como este.
    if (circleIds.isEmpty) return Stream.value([]);
    return _db
        .collection('circles')
        // "FieldPath.documentId" se refiere al ID del documento en sí (no
        // a un campo dentro de él); "whereIn: circleIds" trae todos los
        // documentos cuyo ID esté dentro de esa lista — es decir, todos
        // los círculos a los que pertenece este usuario, en una sola
        // consulta.
        .where(FieldPath.documentId, whereIn: circleIds)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => CircleModel.fromMap(d.id, d.data())).toList());
  }

  // ---------- PLACES ----------
  Future<void> createPlace(PlaceModel place) async {
    await _db.collection('places').doc(place.id).set(place.toMap());
  }

  // Escucha en tiempo real todos los lugares de un círculo.
  Stream<List<PlaceModel>> watchPlaces(String circleId) {
    return _db
        .collection('places')
        .where('circleId', isEqualTo: circleId)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => PlaceModel.fromMap(d.id, d.data())).toList());
  }

  Future<void> deletePlace(String placeId) async {
    await _db.collection('places').doc(placeId).delete();
  }

  Future<void> updatePlacePhoto(String placeId, String photoUrl) async {
    await _db.collection('places').doc(placeId).update({'photoUrl': photoUrl});
  }

  // ---------- SNAPSHOTS ----------
  Future<void> createSnapshot(SnapshotModel snapshot) async {
    await _db.collection('snapshots').doc(snapshot.id).set(snapshot.toMap());
  }

  // Escucha en tiempo real las instantáneas de un círculo, ordenadas de
  // la más reciente a la más vieja.
  Stream<List<SnapshotModel>> watchSnapshots(String circleId) {
    return _db
        .collection('snapshots')
        .where('circleId', isEqualTo: circleId)
        // ".orderBy('createdAt', descending: true)" ordena los
        // resultados por fecha de creación, de más nueva a más vieja.
        // IMPORTANTE: combinar un ".where" sobre un campo con un
        // ".orderBy" sobre OTRO campo distinto es justo el caso que
        // exige crear un índice compuesto en la consola de Firebase (ver
        // firestore.indexes.json); sin ese índice, esta consulta falla
        // con el error "failed-precondition".
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => SnapshotModel.fromMap(d.id, d.data()))
            .toList());
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    await _db.collection('snapshots').doc(snapshotId).delete();
  }

  // ---------- COMMENTS ----------
  Future<void> createComment(CommentModel comment) async {
    await _db.collection('comments').doc(comment.id).set(comment.toMap());
  }

  /// Comentarios de una instantánea o un lugar, del más viejo al más
  /// nuevo (como un hilo de conversación). Se filtra solo por
  /// [targetId]: los ids de Firestore son únicos entre colecciones,
  /// así que no hace falta también filtrar por `targetType`.
  Stream<List<CommentModel>> watchComments(String targetId) {
    return _db
        .collection('comments')
        .where('targetId', isEqualTo: targetId)
        // Sin "descending: true", por defecto ordena de más viejo a más
        // nuevo (orden cronológico normal de una conversación). Esta
        // consulta también combina where + orderBy sobre campos
        // distintos, así que también necesita su propio índice compuesto
        // (targetId + createdAt) — el mismo que causó el bug de
        // "TargetId" con mayúscula descrito en el documento técnico.
        .orderBy('createdAt')
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => CommentModel.fromMap(d.id, d.data())).toList());
  }

  Future<void> deleteComment(String commentId) async {
    await _db.collection('comments').doc(commentId).delete();
  }

  // Genera un ID nuevo y aleatorio para un documento de cualquier
  // colección, sin llegar a crear el documento todavía. Se usa cuando
  // hace falta conocer el ID de antemano (por ejemplo, para subir primero
  // una foto a Cloudinary usando ese ID como nombre de carpeta, y recién
  // después guardar el documento completo en Firestore).
  String newId(String collection) => _db.collection(collection).doc().id;
}
