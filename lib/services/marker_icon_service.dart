// "dart:ui" es una librería de bajo nivel del propio motor de Flutter que
// da acceso a primitivas de dibujo (lienzos, imágenes decodificadas,
// formas) — normalmente no se usa directamente al hacer pantallas (para
// eso están los widgets de Material/Cupertino), pero aquí hace falta
// porque estamos "dibujando" una imagen a mano (recortarla en círculo)
// en vez de solo mostrarla en pantalla. "as ui" le da un alias corto.
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
// Paquete oficial que integra el mapa de Google en Flutter. De aquí se
// usa el tipo "BitmapDescriptor": la clase que Google Maps exige para
// poder usar una imagen como ícono personalizado de un marcador (en vez
// del pin rojo por defecto).
import 'package:google_maps_flutter/google_maps_flutter.dart';
// Para descargar la imagen de la foto de perfil desde su URL.
import 'package:http/http.dart' as http;

/// Convierte la foto de perfil de un usuario (URL) en un ícono
/// circular con borde, para usarla como marcador en el mapa en vez
/// del pin genérico — así se ve "el rostro de la persona" en su
/// ubicación, como en Life360/Find My.
class MarkerIconService {
  // "static" = pertenece a la clase, se comparte entre TODAS las
  // pantallas de la app (no se crea una copia nueva por cada instancia).
  // Es un diccionario que guarda, para cada URL de foto ya procesada, el
  // ícono circular ya generado — así, si el mismo usuario aparece varias
  // veces (por ejemplo al reconstruirse el mapa), no hace falta descargar
  // y recortar la imagen de nuevo cada vez.
  static final Map<String, BitmapDescriptor> _cache = {};

  /// Devuelve el ícono cacheado si ya se generó antes para esa URL, o
  /// `null` mientras se genera por primera vez (usar
  /// [circularFromUrl] para disparar la generación en segundo plano).
  // "_cache[url]" busca esa clave en el diccionario; si no existe,
  // automáticamente devuelve null (por eso el tipo de retorno es
  // "BitmapDescriptor?", con el "?" indicando que puede ser null).
  static BitmapDescriptor? cached(String url) => _cache[url];

  /// Descarga la imagen, la recorta en círculo con un borde blanco y
  /// la convierte en [BitmapDescriptor]. Cachea el resultado por URL
  /// para no repetir el trabajo en cada rebuild del mapa.
  static Future<BitmapDescriptor?> circularFromUrl(
    String url, {
    int size = 160, // tamaño (ancho y alto) del ícono resultante, en
                     // píxeles.
    double borderWidth = 8, // grosor del borde blanco alrededor de la
                             // foto.
    Color borderColor = Colors.white,
  }) async {
    // Si ya se generó antes para esta misma URL, se devuelve
    // inmediatamente la versión guardada, sin descargar ni procesar nada
    // de nuevo.
    if (_cache.containsKey(url)) return _cache[url];

    // "try { ... } catch (_) { ... }": si cualquier paso de este proceso
    // falla (por ejemplo, la URL no responde, o la imagen está dañada),
    // se captura el error y se devuelve null en vez de que la app se
    // rompa — el mapa simplemente usará el pin por defecto de Google Maps
    // para ese usuario.
    try {
      // Descarga los bytes crudos de la imagen desde su URL pública
      // (alojada en Cloudinary).
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) return null;

      // "ui.instantiateImageCodec" decodifica esos bytes (que podrían
      // estar en formato JPG, PNG, etc.) y los convierte en una imagen
      // que Flutter puede dibujar. "targetWidth"/"targetHeight" le piden
      // que la reduzca directamente al tamaño final deseado durante la
      // decodificación (más eficiente que decodificarla a tamaño
      // completo y recién después achicarla).
      final codec = await ui.instantiateImageCodec(
        response.bodyBytes,
        targetWidth: size,
        targetHeight: size,
      );
      // Una imagen puede tener varios "frames" (por ejemplo un GIF
      // animado); para una foto normal solo hay uno, así que se toma el
      // primero.
      final frame = await codec.getNextFrame();
      final image = frame.image;

      // Un "PictureRecorder" es un lienzo en blanco en memoria (todavía
      // no visible en ninguna pantalla) sobre el que se puede dibujar a
      // mano con instrucciones de bajo nivel (círculos, líneas,
      // imágenes...), como si fuera Photoshop programado línea por línea.
      final recorder = ui.PictureRecorder();
      // "Canvas" es el objeto que efectivamente permite "pintar" sobre
      // ese lienzo.
      final canvas = Canvas(recorder);
      // Punto central del ícono (la mitad del ancho, la mitad del alto).
      final center = Offset(size / 2, size / 2);
      final radius = size / 2;

      // Dibuja un círculo relleno del color de borde (blanco) que ocupa
      // TODO el ícono — esto va a quedar como el "borde" visible
      // alrededor de la foto, ya que la foto se dibuja después, un poco
      // más chica, encima de este círculo.
      canvas.drawCircle(center, radius, Paint()..color = borderColor);

      // "canvas.save()" guarda el estado actual del lienzo (como un
      // "punto de control"), para poder deshacer los cambios de recorte
      // que vienen después con "canvas.restore()" (buena práctica para no
      // afectar dibujos posteriores fuera de este bloque).
      canvas.save();
      // "clipPath" restringe el área donde se puede dibujar a partir de
      // ahora: solo dentro de la forma indicada (aquí, un círculo
      // ("addOval" con un rectángulo perfectamente cuadrado dibuja un
      // círculo) un poco más chico que el borde, para que quede visible
      // el aro blanco alrededor). Cualquier cosa que se dibuje después de
      // esto queda "cortada" fuera de ese círculo.
      canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: radius - borderWidth)),
      );
      // Dibuja la foto de perfil ya descargada, estirándola para que
      // ocupe exactamente el tamaño del ícono (de sus dimensiones
      // originales — el primer Rect — al tamaño final — el segundo Rect).
      // Como el lienzo está "recortado" al círculo interior (por el
      // clipPath de arriba), solo se ve la parte de la foto que cae
      // dentro de ese círculo — el resto queda invisible.
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
        Paint()..isAntiAlias = true, // suaviza los bordes del recorte para
                                      // que no se vea "dentado".
      );
      // Deshace el recorte, volviendo al estado guardado con save() (por
      // si se quisiera seguir dibujando algo más después sin el límite
      // circular; aquí no hace falta, pero es la forma correcta de
      // "cerrar" un bloque de recorte).
      canvas.restore();

      // Convierte todo lo dibujado en el lienzo en una imagen final
      // (bitmap) de tamaño size x size.
      final picture = recorder.endRecording();
      final finalImage = await picture.toImage(size, size);
      // Convierte esa imagen a bytes en formato PNG, el formato de
      // archivo de imagen que se necesita para crear el ícono del
      // marcador.
      final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      // BitmapDescriptor.bytes es el método (de la versión moderna, no
      // obsoleta, del plugin de Google Maps) que convierte bytes PNG en
      // el tipo de dato que Google Maps necesita para dibujar un
      // marcador con ícono personalizado. "width"/"height" en 44 fijan el
      // tamaño final con el que se ve sobre el mapa (más chico que los
      // 160px de resolución interna, para que se vea nítido incluso en
      // pantallas de alta densidad de píxeles).
      final descriptor = BitmapDescriptor.bytes(
        byteData.buffer.asUint8List(),
        width: 44,
        height: 44,
      );
      // Guarda el resultado en la caché para no repetir este proceso la
      // próxima vez que se pida el ícono de esta misma URL.
      _cache[url] = descriptor;
      return descriptor;
    } catch (_) {
      return null;
    }
  }
}
