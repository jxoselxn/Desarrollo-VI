import 'package:cloud_firestore/cloud_firestore.dart';

/// Un lugar importante definido por el usuario (ej. "Casa de Ana",
/// "Universidad", "Trabajo") con nombre libre — sin categoría fija.
/// Se usa para detectar llegada/salida (geofencing). Colección: `places/{placeId}`
// Modelo de datos: representa un documento de la colección "places".
class PlaceModel {
  final String id;
  final String circleId; // a qué círculo pertenece este lugar (solo se
                          // muestra a los miembros de ese círculo).
  final String createdBy; // uid de quien lo creó — usado tanto en la
                           // interfaz como en firestore.rules para permitir
                           // que solo esa persona lo edite o elimine.
  final String name;
  // GeoPoint es el tipo de dato propio de Firestore para guardar una
  // coordenada geográfica (latitud + longitud) de forma nativa, en vez de
  // guardar dos números sueltos.
  final GeoPoint location;
  final double radiusMeters; // radio de la geocerca, en metros: si un
                              // usuario se acerca a menos de esta
                              // distancia de "location", se considera que
                              // "llegó" al lugar.
  final String? photoUrl; // foto opcional del lugar (subida a Cloudinary),
                           // agregable al crearlo o después.

  // Constructor normal. "radiusMeters = 100" fija un radio por defecto de
  // 100 metros si no se especifica otro al crear el lugar.
  PlaceModel({
    required this.id,
    required this.circleId,
    required this.createdBy,
    required this.name,
    required this.location,
    this.radiusMeters = 100,
    this.photoUrl,
  });

  // Traduce el Map de Firestore a un PlaceModel de Dart.
  factory PlaceModel.fromMap(String id, Map<String, dynamic> map) {
    return PlaceModel(
      id: id,
      circleId: map['circleId'] ?? '',
      createdBy: map['createdBy'] ?? '',
      name: map['name'] ?? '',
      location: map['location'],
      // Firestore puede devolver los números como int o double según cómo
      // se hayan guardado; ".toDouble()" garantiza que, sea cual sea el
      // tipo original, aquí siempre quede como double (número decimal),
      // que es lo que espera el campo radiusMeters.
      radiusMeters: (map['radiusMeters'] ?? 100).toDouble(),
      photoUrl: map['photoUrl'],
    );
  }

  // Convierte de vuelta al formato Map que necesita Firestore para
  // guardar/actualizar.
  Map<String, dynamic> toMap() {
    return {
      'circleId': circleId,
      'createdBy': createdBy,
      'name': name,
      'location': location,
      'radiusMeters': radiusMeters,
      'photoUrl': photoUrl,
    };
  }
}

/// Estado de un usuario respecto a un lugar (usado por el servicio de geofencing).
// Un "enum" (enumeración) es un tipo de dato que solo puede valer una de
// unas pocas opciones fijas y con nombre — en vez de usar texto libre
// ("arrived"/"left" como String, donde se podría escribir mal por error),
// el compilador de Dart garantiza que PlaceStatus solo puede ser
// PlaceStatus.arrived o PlaceStatus.left, nada más. Lo usa
// GeofenceService para indicar si un evento fue "llegó al lugar" o "salió
// del lugar".
enum PlaceStatus { arrived, left }
