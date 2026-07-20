/// Credenciales de Cloudinary usadas para subir las instantáneas sin
/// depender de Firebase Storage (que exige plan Blaze).
///
/// Cómo obtenerlas (gratis, sin tarjeta):
/// 1. Crea una cuenta en https://cloudinary.com/users/register/free
/// 2. En el Dashboard copia el "Cloud name" y pégalo en [cloudName].
/// 3. Ve a Settings → Upload → Upload presets → Add upload preset,
///    ponle "Signing Mode" en "Unsigned", guarda y copia su nombre
///    en [uploadPreset].
///
/// Ver README.md, sección "Configurar Cloudinary" para más detalle.
// Esta clase no representa un objeto que se "cree" e instancie (nunca se
// escribe "CloudinaryConfig()"): es solo una forma de agrupar constantes
// relacionadas bajo un mismo nombre, para no tener variables sueltas
// flotando por el proyecto. Todo son miembros "static" (pertenecen a la
// clase, se leen como CloudinaryConfig.cloudName).
class CloudinaryConfig {
  // Identificador público de la cuenta de Cloudinary del proyecto. NO es
  // un secreto: es solo el "nombre" con el que se arma la URL a la que se
  // suben las imágenes; cualquiera que instale la app puede verlo (viene
  // dentro del código de la app), y eso está bien porque el modo de subida
  // usado (unsigned, ver más abajo) está pensado justamente para no
  // necesitar nada secreto en el cliente.
  static const String cloudName = 'bte2wquu';
  // Nombre del "upload preset" (perfil de subida) creado en el panel de
  // Cloudinary con el modo "Unsigned": permite subir imágenes desde la app
  // sin firmar la petición con una clave secreta. Cloudinary valida del
  // lado del servidor que solo se puedan subir imágenes usando este
  // preset específico, que puede tener reglas propias (tamaño máximo,
  // carpeta destino, formatos permitidos) configuradas en su panel.
  static const String uploadPreset = 'lifetrack';

  // Otro getter (propiedad calculada): arma, en el momento en que se
  // consulta, la URL completa del endpoint de subida de Cloudinary,
  // insertando el cloudName dentro de la plantilla de URL mediante
  // interpolación de strings ("$cloudName" inserta el valor de esa
  // variable directamente dentro del texto). Uri.parse() convierte ese
  // texto en un objeto Uri, el tipo de dato que espera el paquete http
  // para hacer la petición.
  static Uri get uploadUrl =>
      Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');

  // Getter de comprobación: devuelve true solo si alguien todavía no ha
  // reemplazado los valores de ejemplo por sus credenciales reales (esos
  // placeholders 'TU_CLOUD_NAME'/'TU_UPLOAD_PRESET' quedan como
  // referencia de qué pasaría si no se hubiera configurado nada). En este
  // proyecto ya está configurado con valores reales, así que este getter
  // siempre da true, pero sirve como salvaguarda si alguien clona el
  // proyecto sin completar su propia cuenta de Cloudinary.
  static bool get isConfigured =>
      cloudName != 'TU_CLOUD_NAME' && uploadPreset != 'TU_UPLOAD_PRESET';
}
