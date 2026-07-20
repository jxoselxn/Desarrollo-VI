import 'package:flutter/material.dart';

// Clase que agrupa, en un solo lugar, la apariencia visual de toda la app
// (colores, bordes, botones). No es una pantalla ni un widget: es solo un
// contenedor de constantes y de un "tema" reutilizable, para no repetir
// estos valores en cada pantalla por separado.
class AppTheme {
  // "static" significa que esta variable pertenece a la clase en sí (se
  // accede como AppTheme.primary) y no a una instancia concreta — no hace
  // falta escribir "AppTheme()" para usarla. "const" significa que su valor
  // se fija en tiempo de compilación y nunca cambia durante la ejecución.
  // Color(0xFF2E7D67) crea un color a partir de su código hexadecimal
  // (formato ARGB: FF = opacidad 100%, 2E7D67 = el verde en sí).
  static const Color primary = Color(0xFF2E7D67); // verde, conecta con la
                                                    // conexión del usuario con la naturaleza
  static const Color secondary = Color(0xFF4A90A4);

  // Un "getter" (get light) es una propiedad calculada: se lee como si
  // fuera una variable (AppTheme.light) pero por dentro ejecuta código cada
  // vez que se consulta. Devuelve un objeto ThemeData, la clase de Flutter
  // que agrupa TODA la configuración visual de una MaterialApp (colores,
  // tipografías, estilos de botones, etc.).
  static ThemeData get light {
    return ThemeData(
      // Activa la versión más reciente del lenguaje visual de Google
      // (Material 3), con bordes más redondeados y colores dinámicos.
      useMaterial3: true,
      // ColorScheme.fromSeed genera automáticamente una paleta completa de
      // colores armónicos (fondo, texto, botones, errores, etc.) a partir
      // de un solo color "semilla" (seedColor) — en vez de tener que
      // definir manualmente cada color de la paleta uno por uno.
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.light, // modo claro (no oscuro).
      ),
      // Configura el estilo de TODAS las barras superiores (AppBar) de la
      // app de una sola vez, en vez de repetirlo pantalla por pantalla.
      appBarTheme: const AppBarTheme(
        centerTitle: true, // centra el texto del título en vez de
                            // alinearlo a la izquierda.
        elevation: 0, // quita la sombra debajo de la barra, para un look
                       // plano.
      ),
      // Estilo por defecto de todos los campos de texto (TextField) de la
      // app: bordes redondeados y fondo relleno.
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12), // esquinas redondeadas,
                                                     // 12 píxeles lógicos de
                                                     // radio.
        ),
        filled: true, // el campo de texto tiene un color de fondo (no es
                       // transparente).
      ),
      // Estilo por defecto de todos los botones "elevados" (ElevatedButton,
      // los botones rellenos/sólidos) de la app.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14), // espacio
              // interno arriba y abajo del texto del botón (EdgeInsets
              // define márgenes/rellenos; "symmetric" pone el mismo valor
              // arriba y abajo).
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12), // mismas esquinas
                                                       // redondeadas que
                                                       // los campos de
                                                       // texto, para que
                                                       // todo se vea
                                                       // consistente.
          ),
        ),
      ),
    );
  }
}
