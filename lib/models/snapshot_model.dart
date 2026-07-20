import 'package:cloud_firestore/cloud_firestore.dart';

/// Una "instantánea": foto tomada desde la app y asociada a una ubicación.
/// Colección: `snapshots/{snapshotId}`
// Modelo de datos: representa un documento de la colección "snapshots".
class SnapshotModel {
  final String id;
  final String userId; // uid de quien tomó/publicó la foto — usado para
                        // permitir que solo esa persona la borre.
  final String circleId; // círculo al que pertenece (solo visible para
                          // sus miembros).
  final String imageUrl; // URL pública de la imagen, alojada en
                          // Cloudinary (no se guarda la foto en sí dentro
                          // de Firestore, Firestore no está pensado para
                          // guardar archivos grandes, solo texto/números).
  final GeoPoint location; // dónde se tomó la foto.
  final String? caption; // texto/descripción opcional de la foto.
  final DateTime createdAt;

  SnapshotModel({
    required this.id,
    required this.userId,
    required this.circleId,
    required this.imageUrl,
    required this.location,
    this.caption,
    required this.createdAt,
  });

  // Traduce el Map de Firestore a un SnapshotModel de Dart (mismo patrón
  // que en los demás modelos).
  factory SnapshotModel.fromMap(String id, Map<String, dynamic> map) {
    return SnapshotModel(
      id: id,
      userId: map['userId'] ?? '',
      circleId: map['circleId'] ?? '',
      imageUrl: map['imageUrl'] ?? '',
      location: map['location'],
      caption: map['caption'],
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  // Convierte de vuelta al Map que Firestore necesita para guardar el
  // documento.
  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'circleId': circleId,
      'imageUrl': imageUrl,
      'location': location,
      'caption': caption,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
