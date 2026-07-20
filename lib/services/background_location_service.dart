// Librería propia de Dart para acceder a información del sistema
// operativo; de aquí se usa "Platform.isAndroid" para saber en qué
// sistema operativo corre la app.
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
// Plugin que implementa el "foreground service" de Android: un proceso
// que el sistema operativo no mata aunque la app esté minimizada, a
// cambio de mostrar una notificación fija.
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// El callback debe ser una función top-level o estática (corre en un
/// isolate aparte, administrado por Android como servicio en primer
/// plano).
// "top-level" significa que esta función está declarada suelta, fuera de
// cualquier clase (a diferencia de casi todo el resto del código del
// proyecto). Es un requisito técnico del plugin: como esta función se va
// a ejecutar en un isolate totalmente aparte (otro "hilo" de ejecución,
// con su propia memoria), Dart necesita poder encontrarla sin depender de
// una instancia de ninguna clase.
// "@pragma('vm:entry-point')" es una anotación especial que le dice al
// compilador de Dart "no elimines esta función aunque parezca que nadie
// la llama desde el código Dart normal" — el plugin nativo (escrito en
// Kotlin, del lado de Android) la invoca directamente por su nombre, así
// que el compilador no debe optimizarla/eliminarla por error.
@pragma('vm:entry-point')
void _startCallback() {
  // Le dice al plugin qué clase debe manejar los eventos del servicio en
  // primer plano (definida justo abajo).
  FlutterForegroundTask.setTaskHandler(_LifeTrackTaskHandler());
}

/// TaskHandler mínimo: su único trabajo es mantener vivo el servicio
/// en primer plano (y por lo tanto el proceso de la app) mientras
/// está en segundo plano. El rastreo real de GPS sigue ocurriendo en
/// [LocationProvider], en el isolate principal — este handler no hace
/// su propio polling ni toca Firestore directamente.
// "extends TaskHandler" significa que esta clase hereda de una clase base
// del plugin llamada TaskHandler, y debe implementar sus métodos
// obligatorios (marcados con @override). Es el patrón de "clase molde":
// el plugin define QUÉ eventos van a ocurrir (inicio, repetición,
// destrucción del servicio) y esta clase decide QUÉ hacer en cada uno —
// en este caso, nada, porque el trabajo real de rastreo ya lo hace
// LocationProvider en el hilo principal de la app; este servicio solo
// existe para que Android no mate el proceso completo.
class _LifeTrackTaskHandler extends TaskHandler {
  // Se llama una vez cuando arranca el servicio en primer plano. Como el
  // cuerpo está vacío ("async {}"), no hace nada especial aquí.
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  // Se podría llamar periódicamente si se configurara un intervalo de
  // repetición (no se usa en este proyecto, ver eventAction más abajo).
  @override
  void onRepeatEvent(DateTime timestamp) {}

  // Se llama cuando el servicio se detiene/destruye.
  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

/// Envuelve `flutter_foreground_task` para mostrar la notificación
/// persistente que exige Android al mantener el rastreo de ubicación
/// activo con la app en segundo plano (no cerrada del todo — si el
/// usuario la desliza para cerrarla o Android mata el proceso por
/// completo, el servicio también se detiene).
class BackgroundLocationService {
  // Bandera para asegurarse de que la configuración inicial del plugin
  // (_ensureInitialized) se ejecute una única vez durante toda la vida de
  // la app, sin importar cuántas veces se llame a start().
  static bool _initialized = false;

  static void _ensureInitialized() {
    if (_initialized) return; // ya se inicializó antes, no repetir.
    _initialized = true;
    // Configura cómo se va a ver y comportar el servicio en primer plano.
    FlutterForegroundTask.init(
      // Configuración específica de Android: cómo se ve la notificación
      // persistente obligatoria.
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'lifetrack_location', // identificador interno del
            // "canal" de notificaciones (Android agrupa notificaciones
            // por canal, y el usuario puede silenciar canales
            // específicos desde Ajustes).
        channelName: 'Rastreo de ubicación', // nombre visible del canal.
        channelDescription:
            'LifeTrack está compartiendo tu ubicación con tu círculo.',
        onlyAlertOnce: true, // no repetir el sonido/vibración de
                              // notificación cada vez que se actualiza su
                              // texto, solo la primera vez que aparece.
      ),
      // Configuración específica de iOS (aunque este servicio en la
      // práctica solo se activa en Android, ver más abajo).
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        // No queremos que el plugin ejecute su propio "loop" repetitivo
        // de eventos (onRepeatEvent) — el rastreo real lo hace
        // LocationProvider por su cuenta.
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false, // no arrancar el servicio automáticamente
                               // al encender el teléfono.
        allowWakeLock: true, // permite mantener el procesador activo lo
                              // necesario aunque la pantalla esté
                              // apagada.
        allowWifiLock: true, // similar, pero para mantener la conexión
                              // WiFi activa.
      ),
    );
  }

  /// Pide el permiso de notificaciones (obligatorio en Android 13+
  /// para mostrar la notificación del servicio) y, si aplica, sugiere
  /// excluir la app de la optimización de batería — en varios
  /// fabricantes (ej. Samsung) esto es necesario además del permiso
  /// de Android puro, o el sistema mata el servicio igual.
  static Future<void> requestPermissions() async {
    // El plugin no tiene implementación web (usa dart:isolate/canales
    // nativos por dentro) — cualquier llamada suya ahí falla.
    // "return" sin más, dentro de una función que devuelve Future<void>,
    // simplemente termina la función sin hacer nada (equivalente a "no
    // hacer nada en esta plataforma").
    if (kIsWeb || !Platform.isAndroid) return;

    // Revisa si el usuario ya concedió el permiso de notificaciones (en
    // Android 13 en adelante, mostrar CUALQUIER notificación requiere
    // permiso explícito, no solo las de este servicio).
    final notificationPermission = await FlutterForegroundTask.checkNotificationPermission();
    if (notificationPermission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    if (Platform.isAndroid) {
      // Pregunta si esta app está actualmente "protegida" de la
      // optimización agresiva de batería de Android (que suspende
      // procesos en segundo plano para ahorrar energía). Si no lo está,
      // se le pide al usuario que la excluya — sin esto, en varios
      // fabricantes (notablemente Samsung, como en el teléfono de
      // pruebas de este proyecto) el sistema puede matar el servicio de
      // todas formas después de un rato, incluso con el foreground
      // service activo.
      if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    }
  }

  // Arranca el servicio en primer plano (y, con él, la notificación
  // persistente).
  static Future<void> start() async {
    // El plugin en iOS es muy limitado (~30s cada 15 min, se destruye
    // al forzar el cierre de la app) — no aporta tracking continuo
    // real ahí, así que solo se activa en Android. En web ni siquiera
    // tiene implementación (usa dart:isolate/canales nativos).
    if (kIsWeb || !Platform.isAndroid) return;

    _ensureInitialized();
    // Evita arrancar el servicio dos veces si ya estaba corriendo.
    if (await FlutterForegroundTask.isRunningService) return;

    // Efectivamente inicia el servicio nativo de Android, con el título y
    // texto que va a mostrar la notificación persistente, y la función
    // callback (_startCallback, definida arriba) que Android va a
    // ejecutar dentro del isolate del servicio.
    await FlutterForegroundTask.startService(
      serviceId: 100, // identificador numérico arbitrario del servicio
                       // (útil si una app tuviera varios servicios en
                       // paralelo, que no es el caso aquí).
      notificationTitle: 'LifeTrack está activo',
      notificationText: 'Compartiendo tu ubicación con tu círculo.',
      callback: _startCallback,
    );
  }

  // Detiene el servicio en primer plano (y quita la notificación).
  static Future<void> stop() async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
