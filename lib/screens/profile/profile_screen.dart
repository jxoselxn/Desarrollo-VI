import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/platform/adaptive.dart';
import '../../providers/auth_provider.dart';
import '../../models/user_model.dart';

// Pantalla del propio perfil: ver/cambiar foto, editar nombre, ver cuántos
// círculos tiene, y cerrar sesión. StatelessWidget porque todo su estado
// (isUpdatingPhoto, el usuario actual) viene de AuthProvider.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  // Diálogo con las opciones de foto: tomar, elegir de galería, o
  // eliminar (esta última solo si ya tiene una foto puesta).
  Future<void> _showPhotoOptions(BuildContext context, UserModel user) async {
    await showAdaptiveAlert(
      context: context,
      title: 'Foto de perfil',
      actions: [
        AdaptiveAlertAction(
          label: 'Tomar foto',
          onPressed: () async {
            Navigator.pop(context);
            await _updatePhoto(context, fromCamera: true);
          },
        ),
        AdaptiveAlertAction(
          label: 'Elegir de galería',
          onPressed: () async {
            Navigator.pop(context);
            await _updatePhoto(context, fromCamera: false);
          },
        ),
        // "if (user.photoUrl != null) AdaptiveAlertAction(...)" dentro de
        // la lista "actions": este botón solo se agrega a la lista si la
        // condición es verdadera — no tendría sentido ofrecer "eliminar
        // foto" si el usuario todavía no tiene ninguna.
        if (user.photoUrl != null)
          AdaptiveAlertAction(
            label: 'Eliminar foto',
            isDestructive: true,
            onPressed: () async {
              Navigator.pop(context);
              await context.read<AuthProvider>().removePhoto();
            },
          ),
        AdaptiveAlertAction(label: 'Cancelar', onPressed: () => Navigator.pop(context)),
      ],
    );
  }

  // Dispara la actualización real de la foto (delega todo el trabajo a
  // AuthProvider.updatePhoto) y muestra el error si algo falla.
  Future<void> _updatePhoto(BuildContext context, {required bool fromCamera}) async {
    final auth = context.read<AuthProvider>();
    final success = await auth.updatePhoto(fromCamera: fromCamera);
    if (!success && context.mounted && auth.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo actualizar la foto: ${auth.errorMessage}')),
      );
    }
  }

  // Diálogo para editar el nombre visible.
  Future<void> _editName(BuildContext context, String currentName) async {
    final controller = TextEditingController(text: currentName);
    await showAdaptiveAlert(
      context: context,
      title: 'Editar nombre',
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Nombre'),
      ),
      actions: [
        AdaptiveAlertAction(label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Guardar',
          isDefault: true,
          onPressed: () async {
            final name = controller.text.trim();
            if (name.isEmpty) return;
            await context.read<AuthProvider>().updateName(name);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      // Si por algún motivo no hay usuario (la sesión se cerró justo en
      // este instante desde otro lado), se muestra un mensaje en vez de
      // intentar leer datos de un "user" nulo y romper la app.
      body: user == null
          ? const Center(child: Text('No hay sesión activa.'))
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // "Stack" apila tres capas sobre el avatar: la foto en
                  // sí, un velo oscuro con spinner mientras se sube una
                  // nueva (si aplica), y el botoncito de cámara en la
                  // esquina inferior derecha.
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        // "CachedNetworkImageProvider" es la versión de
                        // CachedNetworkImage pensada para usarse como
                        // "backgroundImage" de un CircleAvatar (en vez de
                        // como un widget de imagen suelto) — misma idea de
                        // caché en disco.
                        backgroundImage: user.photoUrl != null
                            ? CachedNetworkImageProvider(user.photoUrl!)
                            : null,
                        // Si no tiene foto, muestra la inicial del nombre
                        // como respaldo.
                        child: user.photoUrl == null
                            ? Text(
                                user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                                style: const TextStyle(fontSize: 32),
                              )
                            : null,
                      ),
                      // Mientras se sube una foto nueva, se superpone un
                      // círculo semitransparente oscuro con el spinner de
                      // carga, tapando completamente el avatar de abajo.
                      // "Positioned.fill" hace que este widget ocupe
                      // exactamente el mismo espacio que el Stack
                      // completo (los cuatro bordes a 0).
                      if (auth.isUpdatingPhoto)
                        const Positioned.fill(
                          child: CircleAvatar(
                            radius: 48,
                            backgroundColor: Colors.black45,
                            child: AdaptiveLoadingIndicator(color: Colors.white),
                          ),
                        ),
                      // El botoncito circular de cámara, fijado en la
                      // esquina inferior derecha del avatar.
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          // Se deshabilita (onTap: null) mientras ya se
                          // está subiendo una foto, para evitar toques
                          // duplicados.
                          onTap: auth.isUpdatingPhoto
                              ? null
                              : () => _showPhotoOptions(context, user),
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: Theme.of(context).colorScheme.primary,
                            child: Icon(
                              adaptiveIcon(
                                material: Icons.camera_alt_outlined,
                                cupertino: CupertinoIcons.camera,
                              ),
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // El nombre completo también es tocable: al tocarlo, se
                  // abre el diálogo de editar nombre. Se envuelve en un
                  // GestureDetector (en vez de un botón) para que se vea
                  // como texto normal, sin el estilo visual de un botón.
                  GestureDetector(
                    onTap: () => _editName(context, user.name),
                    child: Row(
                      mainAxisSize: MainAxisSize.min, // la fila ocupa solo
                          // el ancho que necesitan sus hijos (texto +
                          // ícono), no todo el ancho de pantalla — así el
                          // área tocable queda pegada al texto, no
                          // estirada de borde a borde.
                      children: [
                        Text(user.name, style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(width: 6),
                        // El lápiz al lado del nombre es solo una pista
                        // visual de que es editable.
                        Icon(
                          adaptiveIcon(
                            material: Icons.edit_outlined,
                            cupertino: CupertinoIcons.pencil,
                          ),
                          size: 18,
                          color: Colors.grey,
                        ),
                      ],
                    ),
                  ),
                  Text(user.email, style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 8),
                  Text('Círculos: ${user.circleIds.length}'),
                  const SizedBox(height: 32),
                  OutlinedButton.icon(
                    onPressed: () => auth.logout(),
                    icon: Icon(adaptiveIcon(
                      material: Icons.logout,
                      cupertino: CupertinoIcons.square_arrow_right,
                    )),
                    label: const Text('Cerrar sesión'),
                  ),
                ],
              ),
            ),
    );
  }
}
