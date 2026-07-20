// Widgets visuales base de Flutter (Material Design).
import 'package:flutter/material.dart';
// Paquete externo "provider": es la herramienta que usamos para compartir
// datos/estado entre pantallas sin tener que pasarlos manualmente widget
// por widget. Trae las clases MultiProvider, ChangeNotifierProvider, y las
// extensiones context.watch()/context.read() que se usan en todo el
// proyecto.
import 'package:provider/provider.dart';

// Cada uno de estos son "providers" propios (clases que heredan de
// ChangeNotifier) que guardan el estado de una parte de la app y avisan a
// la interfaz cuando ese estado cambia. Se explican en detalle en sus
// propios archivos.
import 'providers/auth_provider.dart';
import 'providers/location_provider.dart';
import 'providers/circle_provider.dart';
import 'providers/places_provider.dart';
import 'providers/snapshot_provider.dart';

// Colores y estilos visuales generales de la app (ver app_theme.dart).
import 'core/theme/app_theme.dart';
// Pantalla de inicio de sesión, la primera que ve alguien sin cuenta
// iniciada.
import 'screens/auth/login_screen.dart';
// Pantalla del mapa principal, la primera que ve alguien ya logueado.
import 'screens/map/map_screen.dart';

// "StatelessWidget" es un widget de Flutter que NO guarda ningún estado
// propio que pueda cambiar con el tiempo: siempre se dibuja igual mientras
// no cambien los datos que recibe desde afuera. LifeTrackApp es el widget
// raíz de toda la aplicación: todo lo demás cuelga de él.
class LifeTrackApp extends StatelessWidget {
  // Constructor de la clase. "const" indica que se puede crear en tiempo de
  // compilación (más eficiente). "super.key" pasa una "key" opcional a la
  // clase padre (Widget): las keys ayudan a Flutter a identificar widgets
  // cuando la lista de hijos cambia, aquí no se usa para nada especial.
  const LifeTrackApp({super.key});

  // Todo widget de Flutter debe implementar build(): es el método que
  // describe QUÉ dibujar en pantalla. Flutter lo vuelve a llamar cada vez
  // que necesita redibujar este widget. Recibe un "BuildContext", que es
  // básicamente una referencia a "dónde estoy parado en el árbol de
  // widgets" (se usa, por ejemplo, para que context.watch() sepa a qué
  // provider engancharse).
  @override
  Widget build(BuildContext context) {
    // MultiProvider es un widget "envoltorio" (wrapper) que no dibuja nada
    // por sí mismo: su único trabajo es poner varios providers disponibles
    // para TODOS los widgets que estén "debajo" de él en el árbol (su
    // "child" y los hijos de ese child, sin importar qué tan anidados
    // estén). Así, cualquier pantalla de la app puede pedir, por ejemplo,
    // "el AuthProvider actual" sin que se lo tengamos que pasar a mano.
    return MultiProvider(
      // Lista de providers que quedan disponibles para toda la app.
      providers: [
        // ChangeNotifierProvider crea UNA instancia de la clase indicada
        // (aquí AuthProvider) y la deja "escuchable": cualquier widget
        // hijo puede suscribirse a ella, y cuando esa clase llame a
        // notifyListeners() internamente, todos los widgets suscritos se
        // redibujan solos. "create: (_) => AuthProvider()" es una función
        // que Flutter llama una sola vez para construir esa instancia (el
        // "_" es un parámetro de contexto que aquí no usamos, por eso el
        // guion bajo).
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => LocationProvider()),
        ChangeNotifierProvider(create: (_) => CircleProvider()),
        ChangeNotifierProvider(create: (_) => PlacesProvider()),
        ChangeNotifierProvider(create: (_) => SnapshotProvider()),
      ],
      // "child" es el widget que queda "envuelto" por todos los providers
      // de arriba: en este caso, toda la app visual empieza en MaterialApp.
      child: MaterialApp(
        // Título interno de la app (lo usa el sistema operativo en el
        // selector de apps recientes, por ejemplo). No es el nombre del
        // icono, eso se configura por separado en cada plataforma.
        title: 'LifeTrack',
        // Oculta la cinta roja de "DEBUG" que Flutter pone automáticamente
        // en la esquina superior derecha mientras se desarrolla.
        debugShowCheckedModeBanner: false,
        // Aplica nuestro tema visual propio (colores, tipografía) definido
        // en app_theme.dart a TODA la app de una sola vez.
        theme: AppTheme.light,
        // "home" es el widget que se muestra primero al abrir la app.
        // Aquí no ponemos directamente el login o el mapa: ponemos un
        // "portero" (AuthGate, definido abajo) que decide cuál mostrar.
        home: const AuthGate(),
      ),
    );
  }
}

/// Decide si mostrar el login o el mapa principal según el estado de auth.
// AuthGate ("puerta de autenticación") es otro StatelessWidget cuyo único
// trabajo es mirar si hay sesión iniciada y, según eso, mostrar una
// pantalla u otra. Se recalcula solo cada vez que el estado de sesión
// cambia (login/logout), gracias a que "observa" a AuthProvider.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    // context.watch<AuthProvider>() hace dos cosas a la vez: (1) busca,
    // subiendo por el árbol de widgets, la instancia de AuthProvider que
    // pusimos disponible en el MultiProvider de arriba, y (2) "suscribe"
    // este widget a sus cambios: cada vez que AuthProvider llame a
    // notifyListeners() (por ejemplo al iniciar o cerrar sesión), Flutter
    // vuelve a ejecutar este build() automáticamente.
    final auth = context.watch<AuthProvider>();
    // "isLoggedIn" es un getter de AuthProvider que devuelve true si hay
    // un usuario con sesión iniciada actualmente.
    if (auth.isLoggedIn) {
      // Si ya inició sesión, mostramos directamente el mapa principal.
      return const MapScreen();
    }
    // Si no hay sesión, mostramos la pantalla de inicio de sesión.
    return const LoginScreen();
  }
}
