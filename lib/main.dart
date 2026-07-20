// 'package:flutter/foundation.dart' trae utilidades básicas de Flutter que
// no dependen de la interfaz visual. De ahí solo importamos "kIsWeb": una
// variable booleana que Flutter define automáticamente y que vale "true"
// cuando la app se está ejecutando dentro de un navegador (Flutter Web) y
// "false" cuando corre como app nativa (Android/iOS/escritorio). La usamos
// para "apagar" código que solo funciona en apps nativas.
import 'package:flutter/foundation.dart' show kIsWeb;
// 'package:flutter/material.dart' es el paquete que trae TODOS los widgets
// visuales de Flutter que siguen el estilo "Material Design" de Google
// (botones, textos, Scaffold, etc). Prácticamente cualquier pantalla de la
// app depende de este import.
import 'package:flutter/material.dart';
// 'package:firebase_core' es el paquete base obligatorio para usar
// cualquier servicio de Firebase (Authentication, Firestore, etc). Antes de
// usar cualquiera de esos servicios hay que "inicializar" la conexión con
// el proyecto de Firebase, y eso es justo lo que hace la clase Firebase de
// este paquete.
import 'package:firebase_core/firebase_core.dart';
// Paquete externo (plugin) que permite crear un "foreground service" en
// Android: un proceso que Android no apaga aunque la app esté minimizada,
// a cambio de mostrar una notificación fija. Se usa para el rastreo de
// ubicación en segundo plano (ver background_location_service.dart).
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
// Archivo generado automáticamente por la herramienta "FlutterFire CLI" al
// conectar el proyecto Flutter con el proyecto de Firebase. Contiene las
// claves de configuración (apiKey, projectId, etc) de cada plataforma
// (Android, iOS, web). No se edita a mano.
import 'firebase_options.dart';
// Nuestro propio archivo: define el widget raíz de toda la app
// (LifeTrackApp), con el tema visual, las rutas y los "providers" de
// estado. Ver app.dart para el detalle comentado.
import 'app.dart';

// "void main()" es el punto de entrada obligatorio de cualquier programa en
// Dart: es la primera función que se ejecuta al abrir la app, igual que
// "main()" en C, Java o Python. La palabra "async" indica que esta función
// puede usar "await" adentro para esperar operaciones que tardan tiempo
// (como conectarse a internet) sin congelar el resto del programa mientras
// espera.
void main() async {
  // Flutter necesita que su "motor" interno (el puente entre Dart y el
  // código nativo de Android/iOS que dibuja en pantalla) esté listo antes
  // de poder ejecutar cualquier código que use plugins nativos (como
  // Firebase o el GPS). Esta línea garantiza justamente eso. Es obligatoria
  // siempre que se haga algo "async" antes de runApp().
  WidgetsFlutterBinding.ensureInitialized();
  // Puerto de comunicación entre el isolate del servicio en primer
  // plano (ubicación en segundo plano) y la UI. Ver
  // BackgroundLocationService. Usa dart:isolate por dentro, que no
  // existe en web — solo se llama en Android/iOS.
  //
  // Un "isolate" es la forma que tiene Dart de ejecutar código en paralelo,
  // en su propio hilo con su propia memoria (no comparte variables con el
  // hilo principal, a diferencia de un "thread" tradicional). El plugin de
  // foreground service corre parte de su lógica en un isolate aparte para
  // no bloquear la interfaz, y "initCommunicationPort()" abre el canal para
  // que ese isolate y la app principal puedan mandarse mensajes.
  if (!kIsWeb) {
    FlutterForegroundTask.initCommunicationPort();
  }
  // "await" pausa la ejecución de esta función (sin congelar la app entera)
  // hasta que Firebase.initializeApp() termine de conectar la app con el
  // proyecto de Firebase en la nube, usando las claves de
  // firebase_options.dart según en qué plataforma estemos corriendo
  // (DefaultFirebaseOptions.currentPlatform elige automáticamente la
  // configuración de Android, iOS o web). Todo lo que use
  // FirebaseAuth/Firestore más adelante depende de que esta línea haya
  // terminado primero.
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // runApp() es la función de Flutter que efectivamente "enciende" la
  // interfaz: toma un widget (aquí, nuestro widget raíz LifeTrackApp) y lo
  // dibuja en la pantalla del dispositivo. "const" antes de LifeTrackApp()
  // es una optimización de Dart: le dice al compilador que este widget no
  // va a cambiar en tiempo de ejecución, así que puede crearlo una sola vez
  // en memoria y reutilizarlo, en vez de recrearlo.
  runApp(const LifeTrackApp());
}
