import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/platform/adaptive.dart';
import '../../providers/auth_provider.dart';
import 'register_screen.dart';

// A diferencia de StatelessWidget (como AuthGate en app.dart), un
// "StatefulWidget" SÍ puede guardar datos propios que cambian con el
// tiempo sin depender de ningún provider externo — aquí, por ejemplo, el
// texto que el usuario va escribiendo en los campos. Un StatefulWidget
// siempre viene en DOS partes: esta clase (LoginScreen), que es solo una
// "receta" liviana y casi vacía, y una clase "State" aparte
// (_LoginScreenState, justo abajo) que es donde vive el estado de verdad
// y la lógica.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  // Todo StatefulWidget debe implementar createState(): le dice a
  // Flutter "aquí está el objeto que va a manejar mi estado interno".
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

// El guion bajo inicial indica que esta clase es privada de este archivo
// (nadie de afuera necesita referenciarla directamente). "State<LoginScreen>"
// significa "este es el estado que le corresponde al widget LoginScreen".
class _LoginScreenState extends State<LoginScreen> {
  // "GlobalKey<FormState>" es un identificador único que se le asigna a un
  // widget Form para poder "hablarle" directamente desde el código (por
  // ejemplo, pedirle "valida todos tus campos ahora") sin tener que pasar
  // por el árbol de widgets normal.
  final _formKey = GlobalKey<FormState>();
  // "TextEditingController" es el objeto que guarda y controla el texto
  // real que hay dentro de un campo de texto (TextFormField); permite
  // leerlo (.text), cambiarlo, o escuchar cuándo cambia.
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  // Método propio (no heredado de Flutter) que maneja el botón "Iniciar
  // sesión".
  Future<void> _handleLogin() async {
    // "_formKey.currentState!.validate()" le pide al Form que revise
    // TODOS sus campos contra las reglas de "validator" definidas más
    // abajo, y devuelve true solo si todos pasaron. Si alguno falla, el
    // propio Form muestra el mensaje de error debajo de ese campo
    // automáticamente, y aquí simplemente se corta la ejecución con
    // "return".
    if (!_formKey.currentState!.validate()) return;
    // "context.read<AuthProvider>()" busca la instancia de AuthProvider
    // disponible más arriba en el árbol de widgets (puesta ahí por
    // MultiProvider en app.dart), pero SIN suscribirse a sus cambios (a
    // diferencia de context.watch) — apropiado aquí porque esto ocurre
    // dentro de una función disparada por un botón, no dentro de build().
    final auth = context.read<AuthProvider>();
    final success = await auth.login(
      _emailController.text.trim(), // ".trim()" quita espacios sobrantes
                                     // al inicio/final del texto escrito.
      _passwordController.text,
    );
    // "mounted" es una propiedad heredada de State que indica si este
    // widget todavía existe en pantalla en este momento — es importante
    // revisarla después de un "await", porque el usuario podría haber
    // salido de esta pantalla mientras se esperaba la respuesta del
    // login, y usar "context" de un widget que ya no existe causaría un
    // error.
    if (!success && mounted) {
      // Muestra un mensaje flotante temporal (SnackBar) con el error.
      // "auth.errorMessage ?? '...'" usa el mensaje específico del error
      // si existe, o un mensaje genérico si por algún motivo no lo hay.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? 'Error al iniciar sesión')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // "context.watch<AuthProvider>()" SÍ se suscribe a los cambios: si
    // "isLoading" cambia (por ejemplo al iniciar sesión), este build() se
    // vuelve a ejecutar automáticamente, actualizando el botón para
    // mostrar el indicador de carga.
    final auth = context.watch<AuthProvider>();

    // "Scaffold" es el widget base de una pantalla completa en Material
    // Design: da la estructura estándar (fondo, un lugar para la barra
    // superior si se quisiera, un lugar para el contenido...).
    return Scaffold(
      // "SafeArea" evita que el contenido quede tapado por elementos del
      // propio sistema operativo (la barra de notificaciones arriba, el
      // "notch" de la cámara, los botones de navegación abajo).
      body: SafeArea(
        // "Padding" agrega un margen interno alrededor de su hijo; aquí,
        // 24 píxeles lógicos a la izquierda y a la derecha.
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          // "Form" es el widget que agrupa varios campos de entrada
          // (TextFormField) para poder validarlos todos juntos con una
          // sola llamada, usando la "key" definida arriba para
          // conectarlo con _handleLogin().
          child: Form(
            key: _formKey,
            // "Column" apila a sus widgets hijos uno debajo del otro
            // (verticalmente) — es de los widgets de diseño más usados en
            // Flutter, el equivalente a un "flex column" de CSS.
            child: Column(
              // Centra verticalmente todo el contenido dentro del espacio
              // disponible.
              mainAxisAlignment: MainAxisAlignment.center,
              // Estira cada hijo para que ocupe todo el ancho disponible
              // (por eso los botones y campos de texto se ven de ancho
              // completo, sin tener que fijarles un tamaño a mano).
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // "Icon" dibuja un ícono de la biblioteca de Material
                // (Icons.location_on = un pin de ubicación).
                // "Theme.of(context).colorScheme.primary" lee el color
                // principal definido en app_theme.dart, para que el
                // ícono use el mismo verde que el resto de la app en vez
                // de un color fijo a mano.
                Icon(Icons.location_on,
                    size: 72, color: Theme.of(context).colorScheme.primary),
                // "SizedBox" con solo "height" (sin ancho) se usa
                // constantemente en Flutter como un simple "espaciador"
                // vertical entre dos widgets, sin necesidad de un widget
                // más complejo.
                const SizedBox(height: 8),
                Text(
                  'LifeTrack',
                  textAlign: TextAlign.center,
                  // Reutiliza el estilo de texto "headlineMedium" ya
                  // definido por el tema de la app, en vez de fijar una
                  // fuente/tamaño a mano.
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 32),
                // "TextFormField" es un campo de texto que además sabe
                // integrarse con un Form: define su propia regla de
                // "validator" (una función que recibe el texto actual y
                // devuelve un mensaje de error, o null si es válido).
                TextFormField(
                  controller: _emailController,
                  // Ajusta el teclado que aparece (en móvil) para
                  // facilitar escribir un correo (agrega el símbolo @
                  // como acceso directo, por ejemplo).
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Correo electrónico'),
                  // "(v) => ..." es una función anónima ("lambda"): recibe
                  // el valor actual del campo (v, que puede ser null) y
                  // devuelve el mensaje de error si no contiene un "@", o
                  // null si está bien.
                  validator: (v) =>
                      (v == null || !v.contains('@')) ? 'Correo inválido' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  // Oculta el texto escrito con puntos/asteriscos, como
                  // cualquier campo de contraseña.
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Contraseña'),
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Mínimo 6 caracteres'
                      : null,
                ),
                const SizedBox(height: 24),
                // "ElevatedButton" es el botón "sólido"/relleno estándar
                // de Material. "onPressed" define qué pasa al tocarlo: si
                // "auth.isLoading" es true, se le pasa "null" — en
                // Flutter, un botón con onPressed en null queda
                // automáticamente deshabilitado (gris, no reacciona al
                // toque), evitando que el usuario mande el formulario dos
                // veces mientras ya se está procesando.
                ElevatedButton(
                  onPressed: auth.isLoading ? null : _handleLogin,
                  // Mientras carga, muestra el spinner adaptativo en vez
                  // del texto del botón.
                  child: auth.isLoading
                      ? const AdaptiveLoadingIndicator(color: Colors.white)
                      : const Text('Iniciar sesión'),
                ),
                const SizedBox(height: 12),
                // "TextButton" es un botón "de solo texto", sin fondo
                // relleno — usado aquí para una acción secundaria (ir a
                // la pantalla de registro).
                TextButton(
                  onPressed: () {
                    // "Navigator.of(context).push(...)" apila una
                    // pantalla nueva encima de la actual (el usuario
                    // puede volver con el botón de "atrás").
                    // "MaterialPageRoute" define CÓMO se hace esa
                    // transición (la animación estándar de "deslizar
                    // desde la derecha" de Android/Material) y QUÉ
                    // pantalla mostrar ("builder" construye el widget de
                    // destino, aquí RegisterScreen).
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const RegisterScreen()),
                    );
                  },
                  child: const Text('¿No tienes cuenta? Regístrate'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
