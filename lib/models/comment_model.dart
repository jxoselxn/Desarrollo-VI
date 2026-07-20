import 'package:cloud_firestore/cloud_firestore.dart';

/// Comentario público de un miembro del círculo sobre una instantánea
/// o un lugar marcado en el mapa — la "conversación" del círculo
/// alrededor de esos dos tipos de contenido. Colección: `comments/{commentId}`.
///
/// [targetId] es el id de la instantánea o el lugar comentado; no
/// hace falta guardar también el tipo para la consulta (los ids de
/// Firestore son únicos entre colecciones), pero se guarda igual como
/// metadata útil para depurar/mostrar.
// Modelo de datos: representa un documento de la colección "comments".
// Una misma colección de comentarios sirve tanto para instantáneas como
// para lugares (en vez de tener dos colecciones separadas "comentarios de
// instantáneas" y "comentarios de lugares"), diferenciándolos con el campo
// targetId (a qué documento pertenece el comentario).
class CommentModel {
  final String id;
  final String targetType; // 'snapshot' | 'place' — el comentario de más
                            // arriba explica que este campo es solo
                            // informativo (no se usa para filtrar en la
                            // consulta), porque el targetId ya identifica
                            // sin ambigüedad de qué documento se trata.
  final String targetId; // id de la instantánea o el lugar comentado.
  final String userId; // uid de quien escribió el comentario — permite
                        // que solo esa persona pueda borrarlo.
  final String userName; // nombre a mostrar junto al comentario (se
                          // guarda una copia aparte para no tener que
                          // hacer una consulta extra a "users" solo para
                          // mostrar el nombre de cada comentario).
  final String text; // el contenido del comentario.
  final DateTime createdAt;

  CommentModel({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.userId,
    required this.userName,
    required this.text,
    required this.createdAt,
  });

  // Traduce el Map de Firestore a un CommentModel de Dart.
  factory CommentModel.fromMap(String id, Map<String, dynamic> map) {
    return CommentModel(
      id: id,
      targetType: map['targetType'] ?? '',
      targetId: map['targetId'] ?? '',
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? '',
      text: map['text'] ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  // Convierte de vuelta al Map que Firestore necesita para guardar el
  // documento.
  Map<String, dynamic> toMap() {
    return {
      'targetType': targetType,
      'targetId': targetId,
      'userId': userId,
      'userName': userName,
      'text': text,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
