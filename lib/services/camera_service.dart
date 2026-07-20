// "dart:convert" es una librería del propio Dart (no un paquete externo)
// que trae utilidades para convertir entre texto y estructuras de datos,
// como JSON. Aquí se usa "jsonDecode" para interpretar la respuesta que
// manda Cloudinary.
import 'dart:convert';
// Paquete externo que permite hacer peticiones HTTP (GET, POST, etc.)
// desde Dart — es literalmente el que "habla por internet" con el
// servidor de Cloudinary. "as http" le pone un alias corto al paquete,
// para escribir "http.algo" en vez de su nombre completo.
import 'package:http/http.dart' as http;
// Paquete externo (plugin) que abre la cámara nativa o la galería de
// fotos del dispositivo y devuelve el archivo elegido como un "XFile" (un
// tipo de archivo simplificado, que sí funciona igual en Android, iOS Y
// web — a diferencia de dart:io.File, que no existe en la web).
import 'package:image_picker/image_picker.dart';
import '../core/config/cloudinary_config.dart';

/// Maneja la captura/selección de fotos y su subida a Cloudinary
/// (plan gratuito, sin tarjeta) — instantáneas y fotos de perfil. Se
/// usa Cloudinary en vez de Firebase Storage porque Storage ahora
/// exige activar el plan Blaze (con tarjeta) en proyectos nuevos.
///
/// Trabaja con [XFile]/bytes en memoria en vez de `dart:io.File`:
/// ese tipo no existe en Flutter web, así que usarlo rompía la subida
/// de fotos (instantáneas y perfil) al probar la app en Chrome.
class CameraService {
  // Instancia del plugin image_picker, reutilizada para todas las
  // capturas/selecciones de foto de este servicio.
  final ImagePicker _picker = ImagePicker();

  // Abre la cámara del dispositivo y espera a que el usuario tome una
  // foto (o cancele, en cuyo caso devuelve null — de ahí el "?" en
  // "Future<XFile?>"). "imageQuality: 80" le pide comprimir la foto al
  // 80% de calidad antes de entregarla, para que pese menos al subirla.
  Future<XFile?> capturePhoto() {
    return _picker.pickImage(source: ImageSource.camera, imageQuality: 80);
  }

  // Igual que capturePhoto, pero abriendo el selector de galería en vez
  // de la cámara en vivo.
  Future<XFile?> pickFromGallery() {
    return _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
  }

  /// Sube una instantánea a `snapshots/{userId}` y devuelve su URL pública.
  // Estos tres métodos públicos son solo "atajos" con nombre claro que
  // llaman al método privado _uploadToCloudinary (ver abajo) indicando en
  // qué subcarpeta de Cloudinary debe quedar guardada cada tipo de foto,
  // para mantener el contenido organizado dentro de la cuenta de
  // Cloudinary.
  Future<String> uploadSnapshot(XFile imageFile, String userId) {
    return _uploadToCloudinary(imageFile, folder: 'snapshots/$userId');
  }

  /// Sube una foto de perfil a `profile_photos/{userId}` y devuelve su URL pública.
  Future<String> uploadProfilePhoto(XFile imageFile, String userId) {
    return _uploadToCloudinary(imageFile, folder: 'profile_photos/$userId');
  }

  /// Sube una foto de un lugar a `place_photos/{placeId}` y devuelve su URL pública.
  Future<String> uploadPlacePhoto(XFile imageFile, String placeId) {
    return _uploadToCloudinary(imageFile, folder: 'place_photos/$placeId');
  }

  /// Sube la imagen a Cloudinary (subida "unsigned", sin backend
  /// propio) y devuelve la URL pública (`secure_url`).
  // El guion bajo al inicio del nombre ("_uploadToCloudinary") indica que
  // este método es PRIVADO: solo se puede llamar desde dentro de este
  // mismo archivo, no desde otras partes de la app (que deben usar los
  // tres métodos públicos de arriba en su lugar).
  Future<String> _uploadToCloudinary(XFile imageFile, {required String folder}) async {
    // Salvaguarda: si alguien clona el proyecto y no ha puesto sus
    // propias credenciales de Cloudinary todavía, se lanza un error claro
    // en vez de fallar de forma confusa más adelante.
    if (!CloudinaryConfig.isConfigured) {
      throw Exception(
        'Cloudinary no está configurado. Completa cloudName y uploadPreset '
        'en lib/core/config/cloudinary_config.dart (ver README).',
      );
    }

    // Lee el contenido completo del archivo de imagen como una secuencia
    // de bytes (números que representan la imagen), en vez de convertirlo
    // a un dart:io.File — esto es justo lo que permite que la subida
    // funcione igual en Android, iOS y la web.
    final bytes = await imageFile.readAsBytes();
    // "http.MultipartRequest" arma una petición HTTP de tipo "multipart":
    // el formato que se usa para subir archivos (junto con campos de
    // texto normales) a través de internet, el mismo que usa cualquier
    // formulario web con un botón "Subir archivo". 'POST' es el "verbo"
    // HTTP que se usa para crear/enviar datos nuevos a un servidor.
    final request = http.MultipartRequest('POST', CloudinaryConfig.uploadUrl)
      // El operador ".." ("cascada") permite llamar varios métodos
      // seguidos sobre el mismo objeto sin tener que repetir su nombre
      // cada vez. Aquí se van agregando, uno por uno, los campos que pide
      // Cloudinary:
      // - "upload_preset": el nombre del perfil de subida sin firma (ver
      //   cloudinary_config.dart) — le dice a Cloudinary "acepta esta
      //   subida según las reglas de este preset".
      ..fields['upload_preset'] = CloudinaryConfig.uploadPreset
      // - "folder": en qué subcarpeta de la cuenta de Cloudinary debe
      //   quedar guardada esta imagen.
      ..fields['folder'] = folder
      // - adjunta el archivo en sí: "file" es el nombre de campo que
      //   Cloudinary espera para el archivo, "bytes" es el contenido, y
      //   "filename" el nombre original del archivo (usado solo como
      //   referencia).
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: imageFile.name));

    // "request.send()" efectivamente envía la petición por internet y
    // espera la respuesta; como puede ser un archivo grande, la respuesta
    // llega "en streaming" (por partes) en vez de todo de una vez.
    final streamedResponse = await request.send();
    // "http.Response.fromStream(...)" junta todas esas partes en una
    // sola respuesta completa y fácil de leer.
    final response = await http.Response.fromStream(streamedResponse);

    // El código 200 es el código HTTP estándar que significa "todo salió
    // bien". Cualquier otro código (400, 401, 500...) indica un error.
    if (response.statusCode != 200) {
      throw Exception('Error al subir la imagen a Cloudinary: ${response.body}');
    }

    // Cloudinary responde con un texto en formato JSON; "jsonDecode"
    // lo convierte en un Map<String, dynamic> de Dart para poder leer sus
    // campos.
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    // "secure_url" es el campo dentro de esa respuesta que contiene la
    // URL pública (https) donde ya quedó alojada la imagen, lista para
    // guardarse en el documento de Firestore correspondiente y mostrarse
    // en la app.
    return data['secure_url'] as String;
  }
}
