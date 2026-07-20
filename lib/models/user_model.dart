// Paquete oficial de Firebase para Flutter que da acceso a Cloud
// Firestore (la base de datos). De aquí usamos dos tipos de dato propios
// de Firestore: GeoPoint (una coordenada lat/lng) y Timestamp (una fecha
// guardada en el formato interno de Firestore, distinto del DateTime de
// Dart).
import 'package:cloud_firestore/cloud_firestore.dart';

/// Representa a un usuario registrado en la plataforma.
/// Colección Firestore: `users/{uid}`
// Esta clase NO es un widget ni tiene lógica: es un "modelo de datos", es
// decir, la representación en Dart de lo que hay guardado como un
// documento dentro de la colección "users" de Firestore. Cada instancia de
// UserModel corresponde a un documento real en la base de datos.
class UserModel {
  // "final" = una vez creado el objeto, este dato no cambia (si el nombre
  // cambia, se crea un UserModel nuevo, no se "edita" el mismo objeto).
  final String uid; // identificador único del usuario, generado por
                     // Firebase Authentication al registrarse. Es el ID
                     // del documento en Firestore (users/<uid>).
  final String name;
  final String email;
  // El "?" después del tipo (String?, GeoPoint?, DateTime?) indica que ese
  // valor puede ser "null" (no tener ningún valor): la foto es opcional,
  // igual que la última ubicación conocida (un usuario recién registrado
  // aún no ha compartido dónde está).
  final String? photoUrl; // URL pública de la foto de perfil (alojada en
                           // Cloudinary), o null si no tiene foto.
  final GeoPoint? lastLocation; // última coordenada GPS conocida de este
                                 // usuario.
  final DateTime? lastLocationUpdate; // fecha/hora de esa última
                                       // ubicación.
  final List<String> circleIds; // círculos sociales a los que pertenece
  final DateTime createdAt; // fecha en la que se creó la cuenta.

  // Constructor "normal" de la clase: se usa para construir un UserModel
  // en memoria a partir de valores ya conocidos en el código Dart (por
  // ejemplo, al registrar un usuario nuevo). "required" obliga a pasar ese
  // dato; los que tienen "this.campo" sin "required" son opcionales y
  // valen null (o el valor por defecto indicado, como "circleIds = const
  // []", una lista vacía) si no se especifican.
  UserModel({
    required this.uid,
    required this.name,
    required this.email,
    this.photoUrl,
    this.lastLocation,
    this.lastLocationUpdate,
    this.circleIds = const [],
    required this.createdAt,
  });

  // Un "factory constructor" es un tipo especial de constructor en Dart
  // que, en vez de simplemente llenar los campos del objeto, puede
  // contener lógica y decidir cómo construirlo. Aquí se usa para
  // "traducir" el formato en el que Firestore entrega los datos (un
  // Map<String, dynamic>, básicamente un diccionario de texto → cualquier
  // tipo de dato) hacia un UserModel de Dart bien tipado. "uid" se recibe
  // aparte porque el identificador del documento no viene dentro del
  // propio mapa de datos, Firestore lo maneja por separado.
  factory UserModel.fromMap(String uid, Map<String, dynamic> map) {
    return UserModel(
      uid: uid,
      // "map['name'] ?? ''" lee la clave "name" del mapa; el operador "??"
      // es "si el valor de la izquierda es null, usa el de la derecha en
      // su lugar" — así, si por algún motivo el documento no tiene ese
      // campo, no se rompe la app, simplemente queda como texto vacío.
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      photoUrl: map['photoUrl'],
      lastLocation: map['lastLocation'],
      // Firestore guarda las fechas como un objeto "Timestamp" propio
      // (no como el DateTime de Dart). "map['lastLocationUpdate'] as
      // Timestamp?" le dice a Dart "trata este valor como un Timestamp que
      // puede ser null"; el "?." después llama a ".toDate()" (que
      // convierte el Timestamp a un DateTime normal de Dart) SOLO si el
      // valor no es null — si fuera null, toda la expresión da null sin
      // lanzar ningún error.
      lastLocationUpdate: (map['lastLocationUpdate'] as Timestamp?)?.toDate(),
      // Firestore guarda las listas como "List<dynamic>" (una lista de
      // "cualquier tipo"). "List<String>.from(...)" la convierte a una
      // lista concreta de texto. "map['circleIds'] ?? []" evita un error
      // si el campo no existiera todavía en el documento.
      circleIds: List<String>.from(map['circleIds'] ?? []),
      // Aquí además del "?." se agrega "?? DateTime.now()": si no hubiera
      // fecha de creación guardada, se usa la fecha/hora actual como
      // respaldo, para que "createdAt" (que no es opcional en esta clase)
      // siempre tenga un valor válido.
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  // El proceso inverso a fromMap: convierte este objeto UserModel de
  // vuelta a un Map<String, dynamic>, que es el formato que espera
  // Firestore para guardar/actualizar un documento (se usa dentro de
  // FirestoreService cada vez que se escribe un usuario en la base de
  // datos).
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'photoUrl': photoUrl,
      // El operador ternario "condición ? valorSiTrue : valorSiFalse"
      // convierte el DateTime de Dart de vuelta al formato Timestamp que
      // entiende Firestore, solo si no es null (si es null, se guarda
      // null directamente).
      'lastLocation': lastLocation,
      'lastLocationUpdate': lastLocationUpdate != null
          ? Timestamp.fromDate(lastLocationUpdate!)
          : null,
      'circleIds': circleIds,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  // "copyWith" es un patrón muy común en Dart/Flutter para "editar" un
  // objeto inmutable (uno cuyos campos son todos "final" y no se pueden
  // modificar directamente): en vez de cambiar el objeto original, se crea
  // uno NUEVO que copia todos los valores del original, excepto los pocos
  // campos que se le indiquen explícitamente como distintos. Por ejemplo,
  // "usuario.copyWith(name: 'Nuevo nombre')" devuelve un UserModel igual
  // al original pero con el nombre cambiado.
  UserModel copyWith({
    String? name,
    String? photoUrl,
    GeoPoint? lastLocation,
    DateTime? lastLocationUpdate,
    List<String>? circleIds,
  }) {
    return UserModel(
      uid: uid, // el uid nunca cambia, se copia siempre igual.
      // "name ?? this.name": si se pasó un nombre nuevo, se usa ese; si no
      // (quedó null), se conserva el valor actual del objeto
      // ("this.name").
      name: name ?? this.name,
      email: email, // el correo tampoco se puede cambiar con este método.
      photoUrl: photoUrl ?? this.photoUrl,
      lastLocation: lastLocation ?? this.lastLocation,
      lastLocationUpdate: lastLocationUpdate ?? this.lastLocationUpdate,
      circleIds: circleIds ?? this.circleIds,
      createdAt: createdAt,
    );
  }
}
