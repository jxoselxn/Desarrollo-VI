import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/platform/adaptive.dart';
import '../../providers/auth_provider.dart';
import '../../providers/circle_provider.dart';
import '../../models/circle_model.dart';
import 'circle_detail_screen.dart';

// Esta pantalla SÍ puede ser un StatelessWidget (a diferencia de otras
// pantallas con formularios) porque no guarda ningún dato propio que
// cambie: toda la lista de círculos viene de CircleProvider, y los
// diálogos de crear/unirse manejan su propio TextEditingController de
// forma local dentro de cada método, sin necesidad de guardarlo como
// campo de esta clase.
class CirclesScreen extends StatelessWidget {
  const CirclesScreen({super.key});

  // Diálogo para crear un círculo nuevo.
  void _showCreateDialog(BuildContext context) {
    final controller = TextEditingController();
    showAdaptiveAlert(
      context: context,
      title: 'Nuevo círculo',
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Nombre del círculo'),
      ),
      actions: [
        AdaptiveAlertAction(label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Crear',
          isDefault: true,
          onPressed: () async {
            final user = context.read<AuthProvider>().currentUser;
            if (user == null || controller.text.trim().isEmpty) return;
            await context
                .read<CircleProvider>()
                .createCircle(controller.text.trim(), user.uid);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ],
    );
  }

  // Diálogo para unirse a un círculo existente con su código de
  // invitación.
  void _showJoinDialog(BuildContext context) {
    final controller = TextEditingController();
    showAdaptiveAlert(
      context: context,
      title: 'Unirse a un círculo',
      content: TextField(
        controller: controller,
        autofocus: true,
        // Convierte automáticamente cada letra escrita a mayúscula
        // mientras se escribe — los códigos de invitación se generan
        // siempre en mayúsculas (ver FirestoreService.createCircle), así
        // se evita que el usuario tenga que preocuparse por mayúsculas y
        // minúsculas al escribirlo a mano.
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: 'Código de invitación'),
      ),
      actions: [
        AdaptiveAlertAction(label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Unirme',
          isDefault: true,
          onPressed: () async {
            final user = context.read<AuthProvider>().currentUser;
            if (user == null || controller.text.trim().isEmpty) return;
            try {
              await context
                  .read<CircleProvider>()
                  .joinCircle(controller.text.trim(), user.uid);
              if (context.mounted) Navigator.pop(context);
            } catch (e) {
              // Si el código no existe, FirestoreService.joinCircleByInviteCode
              // lanza una excepción con un mensaje claro ("Código de
              // invitación no válido"), que se muestra tal cual en un
              // SnackBar.
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(e.toString())));
              }
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final circleProvider = context.watch<CircleProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis círculos'),
        actions: [
          IconButton(
            icon: Icon(adaptiveIcon(
              material: Icons.group_add_outlined,
              cupertino: CupertinoIcons.person_add,
            )),
            tooltip: 'Unirse con código',
            onPressed: () => _showJoinDialog(context),
          ),
        ],
      ),
      body: circleProvider.circles.isEmpty
          ? const Center(child: Text('Aún no perteneces a ningún círculo.'))
          : ListView.builder(
              itemCount: circleProvider.circles.length,
              itemBuilder: (context, index) {
                final CircleModel circle = circleProvider.circles[index];
                final isActive = circleProvider.activeCircle?.id == circle.id;
                return ListTile(
                  leading: Icon(adaptiveIcon(
                    material: Icons.groups,
                    cupertino: CupertinoIcons.person_3_fill,
                  )),
                  title: Text(circle.name),
                  subtitle: Text('Código: ${circle.inviteCode}'),
                  // Muestra una marca de verificación verde en el círculo
                  // que está activo actualmente (el que se ve en el
                  // mapa); en los demás, no muestra nada a la derecha.
                  trailing: isActive
                      ? Icon(
                          adaptiveIcon(
                            material: Icons.check_circle,
                            cupertino: CupertinoIcons.check_mark_circled_solid,
                          ),
                          color: Colors.green,
                        )
                      : null,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => CircleDetailScreen(circle: circle)),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateDialog(context),
        icon: Icon(adaptiveIcon(material: Icons.add, cupertino: CupertinoIcons.add)),
        label: const Text('Crear círculo'),
      ),
    );
  }
}
