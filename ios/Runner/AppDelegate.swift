// Este archivo es código Swift (el lenguaje nativo de iOS/macOS), no
// Dart — es el punto de entrada nativo de la app en iOS, equivalente en
// concepto a MainActivity.kt en Android o a main.dart en Flutter, pero a
// nivel del sistema operativo. Solo se ejecuta al compilar y correr la
// app en un dispositivo/simulador iOS real, con Xcode — no se pudo
// probar en este entorno de desarrollo (Windows, sin Mac disponible),
// pero el código queda listo para cuando se compile en un equipo Mac.

// "import" en Swift es equivalente al "import" de Dart: trae el código de
// otro módulo para poder usarlo.
import Flutter // El framework de Flutter para iOS.
import GoogleMaps // El SDK nativo de Google Maps para iOS (necesario
                   // para inicializarlo con la API key, ver abajo).
import UIKit // El framework base de interfaz de iOS (Apple).
import flutter_foreground_task // El plugin de servicio en segundo plano.

// "@main" marca esta clase como el punto de entrada del programa (Swift
// busca aquí para arrancar la app, similar a "void main()" en Dart).
// "@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate"
// declara una clase llamada AppDelegate que hereda el comportamiento
// estándar de una app Flutter en iOS (FlutterAppDelegate) y además
// implementa un protocolo adicional (FlutterImplicitEngineDelegate) para
// poder registrar plugins en un motor de Flutter "implícito" (usado por
// el foreground service, que corre en su propio contexto separado del
// de la app principal).
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // "override func application(...)" redefine el método que iOS llama
  // automáticamente apenas termina de arrancar el proceso de la app —
  // es el lugar estándar en iOS para hacer configuración inicial, igual
  // que main() en Dart o onCreate() en Android.
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Key de "Maps SDK for iOS" (Google Cloud Console), restringida al
    // Bundle ID com.example.semestralProyecto. Ver README, sección 4.
    // Sin esta línea, el widget GoogleMap de Flutter mostraría un mapa
    // en blanco/gris en iOS — es el equivalente exacto a la meta-data
    // "com.google.android.geo.API_KEY" del AndroidManifest.xml, pero
    // Android la configura de forma declarativa (en el XML) mientras que
    // iOS requiere esta llamada explícita en código.
    // No se deja la key real aquí (este archivo sí se sube a git): pon la
    // tuya antes de compilar en Xcode.
    GMSServices.provideAPIKey("YOUR_IOS_MAPS_API_KEY_HERE")

    // Registra los plugins también para el isolate aparte que usa
    // flutter_foreground_task (ubicación en segundo plano). No se
    // pudo probar en iOS real desde este entorno (requiere Mac).
    // El foreground service corre su propia instancia "implícita" del
    // motor de Flutter (separada de la de la app visible), y esa
    // instancia necesita su propio registro de plugins (Firebase,
    // geolocator, etc.) para poder usarlos — este bloque le dice al
    // plugin de foreground task cómo hacer ese registro cuando lo
    // necesite.
    SwiftFlutterForegroundTaskPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // "if #available(iOS 10.0, *)" es la forma en Swift de comprobar, en
    // tiempo de ejecución, si la versión de iOS instalada soporta cierta
    // API (aquí, las notificaciones de usuario modernas) antes de
    // usarla — evita que la app truene en versiones de iOS más viejas
    // que no tienen esa función disponible.
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }

    // Llama a la implementación original de este método (la de
    // FlutterAppDelegate), que hace toda la inicialización estándar de
    // Flutter — "super" aquí es el mismo concepto que "super.dispose()"
    // en las clases Dart de este proyecto: primero se hace la
    // configuración propia, y al final se deja que la clase padre
    // termine su propio trabajo.
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // Método exigido por el protocolo FlutterImplicitEngineDelegate:
  // registra los plugins de Flutter también en ese motor "implícito"
  // aparte (el mismo concepto explicado arriba, pero como método
  // separado en vez de closure).
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
