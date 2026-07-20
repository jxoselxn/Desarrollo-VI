// Da acceso al tipo Timestamp (fechas en formato Firestore) usado en
// fromMap/toMap más abajo.
import 'package:cloud_firestore/cloud_firestore.dart';

/// Un "círculo social" agrupa usuarios que comparten ubicación entre sí
/// (ej. familia, pareja, amigos). Colección: `circles/{circleId}`
// Modelo de datos (mismo concepto que UserModel: representa un documento
// de Firestore como una clase de Dart tipada). Cada instancia de
// CircleModel corresponde a un documento de la colección "circles".
class CircleModel {
  final String id; // ID del documento en Firestore.
  final String name; // nombre visible del círculo (editable).
  final String ownerId; // uid de quien creó el círculo (único que puede
                         // eliminarlo, según firestore.rules).
  final List<String> memberIds; // uids de todos los usuarios que
                                 // pertenecen a este círculo.
  final String inviteCode; // código corto que otros usuarios ingresan
                            // para unirse al círculo.
  final DateTime createdAt;

  // Constructor normal: arma un CircleModel en memoria a partir de valores
  // ya conocidos (por ejemplo, al crear un círculo nuevo). Todos los
  // campos son "required": un círculo siempre debe tener todos estos
  // datos, no hay valores opcionales aquí.
  CircleModel({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.memberIds,
    required this.inviteCode,
    required this.createdAt,
  });

  // Igual patrón que en UserModel.fromMap: traduce el Map<String, dynamic>
  // que devuelve Firestore a un objeto CircleModel bien tipado, con "??"
  // como respaldo por si algún campo faltara en el documento.
  factory CircleModel.fromMap(String id, Map<String, dynamic> map) {
    return CircleModel(
      id: id,
      name: map['name'] ?? '',
      ownerId: map['ownerId'] ?? '',
      // Convierte la lista genérica que entrega Firestore en una
      // List<String> concreta.
      memberIds: List<String>.from(map['memberIds'] ?? []),
      inviteCode: map['inviteCode'] ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  // Convierte este objeto de vuelta al Map que Firestore necesita para
  // guardarlo/actualizarlo. Nótese que "id" no se incluye aquí: el ID del
  // documento se maneja aparte (como parámetro del método de Firestore que
  // hace el guardado), no como un campo dentro de los datos del documento.
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'ownerId': ownerId,
      'memberIds': memberIds,
      'inviteCode': inviteCode,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
