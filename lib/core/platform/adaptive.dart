// "dart:io" es una librería del propio lenguaje Dart (no un paquete
// externo) que da acceso a cosas del sistema operativo: archivos, sockets,
// procesos, etc. De ahí solo usamos "Platform", una clase que permite
// preguntar en qué sistema operativo está corriendo la app (Platform.isIOS,
// Platform.isAndroid...). Ojo: dart:io NO funciona en Flutter Web (por eso
// más abajo siempre revisamos primero kIsWeb).
import 'dart:io' show Platform;
// "Cupertino" es el nombre que usa Flutter para su set de widgets con
// apariencia de iOS (imitando el "Human Interface Guidelines" de Apple):
// botones, diálogos, indicadores de carga, íconos, todos con el estilo
// visual de un iPhone.
import 'package:flutter/cupertino.dart';
// De aquí solo usamos kIsWeb, la bandera que indica si estamos corriendo
// dentro de un navegador.
import 'package:flutter/foundation.dart' show kIsWeb;
// Los widgets "Material" (estilo Android/Google), que son los que se usan
// como respaldo/por defecto en cualquier plataforma que no sea iOS.
import 'package:flutter/material.dart';

/// Detecta si la app corre en una plataforma "estilo Apple" (iOS),
/// para decidir entre widgets Cupertino o Material. En web/desktop
/// (que no usamos localmente, ver README) siempre cae en Material.
// Esto es un "getter de nivel superior" (no pertenece a ninguna clase):
// se puede llamar en cualquier parte del código como si fuera una
// variable global de solo lectura, escribiendo simplemente
// "isApplePlatform". Por dentro ejecuta una expresión booleana cada vez
// que se lee: "!kIsWeb" (que NO estemos en la web) Y "Platform.isIOS" (que
// el sistema operativo detectado sea iOS). El operador "&&" exige que
// AMBAS condiciones sean verdaderas. Se pone "!kIsWeb" primero a propósito:
// si estuviéramos en la web, llamar a Platform.isIOS directamente
// lanzaría un error (dart:io no existe ahí), pero Dart evalúa los "&&" de
// izquierda a derecha y se detiene apenas encuentra un "false", así que
// nunca llega a evaluar Platform.isIOS en la web.
bool get isApplePlatform => !kIsWeb && Platform.isIOS;

/// Un botón de acción de diálogo, descrito de forma neutral para que
/// [showAdaptiveAlert] lo pinte como [CupertinoDialogAction] o
/// [TextButton] según la plataforma.
// Esta clase NO es un widget: es simplemente un "molde" de datos (a veces
// llamado DTO, Data Transfer Object) que describe "quiero un botón que
// diga tal texto y haga tal cosa al tocarlo", sin decidir todavía si ese
// botón se va a dibujar al estilo iOS o al estilo Android. Esa decisión la
// toma showAdaptiveAlert más abajo, leyendo estos datos.
class AdaptiveAlertAction {
  // "final" significa que, una vez que el objeto se crea, este valor ya no
  // se puede cambiar (es de solo lectura).
  final String label; // el texto visible del botón, ej. "Cancelar".
  // VoidCallback es un tipo de dato de Flutter que representa "una función
  // que no recibe argumentos y no devuelve nada" — exactamente lo que hace
  // falta para un onPressed. El "?" al final significa que puede ser null
  // (por ejemplo, para deshabilitar el botón mientras algo está cargando).
  final VoidCallback? onPressed;
  final bool isDefault; // si es el botón "principal"/recomendado del
                         // diálogo (se resalta visualmente).
  final bool isDestructive; // si representa una acción peligrosa (borrar,
                             // salir) — se pinta en rojo.

  // Constructor de la clase. "required" obliga a que quien cree un
  // AdaptiveAlertAction pase sí o sí ese valor. "this.isDefault = false"
  // fija un valor por defecto si no se especifica.
  const AdaptiveAlertAction({
    required this.label,
    required this.onPressed,
    this.isDefault = false,
    this.isDestructive = false,
  });
}

/// Muestra un diálogo de alerta/confirmación nativo de la plataforma:
/// [CupertinoAlertDialog] en iOS, [AlertDialog] en Android.
// "Future<T?>" significa que esta función devuelve, en algún momento en el
// futuro (cuando el usuario cierre el diálogo), un valor de tipo T (o
// null). El "<T>" después del nombre de la función es un "generic": deja
// que quien llame a esta función decida qué tipo de dato espera recibir de
// vuelta del diálogo (en este proyecto normalmente no se usa el valor de
// retorno, los diálogos se cierran con Navigator.pop(context) directo).
Future<T?> showAdaptiveAlert<T>({
  required BuildContext context,
  required String title,
  Widget? content, // el cuerpo del diálogo (puede ser texto, un campo de
                    // texto, etc.) — opcional.
  required List<AdaptiveAlertAction> actions, // los botones del diálogo.
}) {
  // Si detectamos iOS, dibujamos el diálogo con apariencia nativa de
  // Apple.
  if (isApplePlatform) {
    // showCupertinoDialog es la función de Flutter que abre un diálogo
    // modal (bloquea el resto de la pantalla hasta que se cierre) con
    // estilo iOS.
    return showCupertinoDialog<T>(
      context: context,
      // "builder" es una función que Flutter llama para construir el
      // contenido del diálogo; recibe su propio BuildContext (ctx) porque
      // técnicamente el diálogo vive en una parte distinta del árbol de
      // widgets.
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(title),
        content: content,
        // ".map(...)" recorre cada AdaptiveAlertAction de la lista
        // "actions" y lo convierte ("transforma") en un widget real de
        // botón Cupertino. ".toList()" al final convierte el resultado
        // (que internamente es un "Iterable" perezoso) en una List de
        // verdad, que es lo que espera el parámetro "actions" del
        // diálogo.
        actions: actions
            .map((a) => CupertinoDialogAction(
                  onPressed: a.onPressed,
                  isDefaultAction: a.isDefault, // lo pinta en negrita.
                  isDestructiveAction: a.isDestructive, // lo pinta en rojo.
                  child: Text(a.label),
                ))
            .toList(),
      ),
    );
  }

  // Si no es iOS (Android, o cualquier otra plataforma), usamos el
  // diálogo estándar de Material.
  return showDialog<T>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: content,
      actions: actions
          // El operador ternario "condición ? valorSiTrue : valorSiFalse"
          // decide, para cada botón, qué widget usar: si es la acción
          // "default" se dibuja como FilledButton (relleno, más
          // llamativo); si no, como TextButton (solo texto).
          .map((a) => a.isDefault
              ? FilledButton(onPressed: a.onPressed, child: Text(a.label))
              : TextButton(
                  onPressed: a.onPressed,
                  // Si es una acción destructiva, se le pasa un estilo que
                  // pinta el texto en rojo; si no, "null" dice "usa el
                  // estilo por defecto".
                  style: a.isDestructive
                      ? TextButton.styleFrom(foregroundColor: Colors.red)
                      : null,
                  child: Text(a.label),
                ))
          .toList(),
    ),
  );
}

/// Indicador de carga nativo de la plataforma.
// Este SÍ es un widget de verdad (StatelessWidget): un pequeño círculo
// giratorio que se muestra mientras algo está cargando (subir una foto,
// iniciar sesión, etc.), con la apariencia nativa de cada plataforma.
class AdaptiveLoadingIndicator extends StatelessWidget {
  final double size; // tamaño en píxeles lógicos (ancho y alto).
  final Color? color; // color opcional; si es null, usa el color por
                       // defecto del tema.

  const AdaptiveLoadingIndicator({super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    if (isApplePlatform) {
      // El "spinner" clásico de iOS (esas rayitas grises girando).
      return CupertinoActivityIndicator(color: color);
    }
    // SizedBox fuerza un tamaño exacto a su hijo — sin esto, el círculo de
    // carga de Material (CircularProgressIndicator) intentaría ocupar todo
    // el espacio disponible en vez del tamaño pequeño que queremos.
    return SizedBox(
      height: size,
      width: size,
      child: CircularProgressIndicator(
        strokeWidth: 2, // grosor de la línea del círculo.
        color: color,
      ),
    );
  }
}

/// Elige entre un ícono Material y uno Cupertino según la plataforma.
// Función simple (no un widget) que recibe dos íconos posibles y devuelve
// el que corresponda según la plataforma detectada. "IconData" es el tipo
// de dato que usa Flutter internamente para representar un ícono (un
// número que apunta a un glifo dentro de una fuente de íconos, como
// Icons.delete o CupertinoIcons.delete).
IconData adaptiveIcon({required IconData material, required IconData cupertino}) {
  return isApplePlatform ? cupertino : material;
}
