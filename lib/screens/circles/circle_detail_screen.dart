import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
// De aquí se usa "Clipboard", la clase que permite copiar texto al
// portapapeles del sistema operativo (para el botón de "copiar código").
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/platform/adaptive.dart';
import '../../models/circle_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/circle_provider.dart';
import '../profile/member_profile_screen.dart';

/// Detalle de un círculo: nombre (editable), código de invitación,
/// lista de miembros (con acceso a su perfil de solo lectura) y la
/// opción de activarlo como círculo actual del mapa.
// StatelessWidget: no necesita guardar ningún dato propio — todo lo que
// muestra (nombre actualizado, lista de miembros) viene en tiempo real de
// CircleProvider.
class CircleDetailScreen extends StatelessWidget {
  // El círculo que se pasó al abrir esta pantalla (una "foto" del momento
  // en que se tocó en la lista); build() la contrasta contra la versión
  // más actual del provider, por si cambió mientras tanto (ver más abajo).
  final CircleModel circle;

  const CircleDetailScreen({super.key, required this.circle});

  // Diálogo para cambiar el nombre del círculo.
  Future<void> _editName(BuildContext context, CircleModel current) async {
    // Se inicializa el controlador CON el nombre actual ya escrito, para
    // que el usuario solo tenga que editarlo en vez de escribirlo desde
    // cero.
    final controller = TextEditingController(text: current.name);
    await showAdaptiveAlert(
      context: context,
      title: 'Renombrar círculo',
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Nombre del círculo'),
      ),
      actions: [
        AdaptiveAlertAction(
            label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Guardar',
          isDefault: true,
          onPressed: () async {
            final name = controller.text.trim();
            if (name.isEmpty) return;
            await context
                .read<CircleProvider>()
                .updateCircleName(current.id, name);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ],
    );
  }

  // Diálogo de confirmación antes de salir del círculo, con un mensaje
  // distinto si el usuario es el último miembro (el círculo se borraría
  // por completo).
  Future<void> _confirmLeave(BuildContext context, CircleModel current) async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return;

    // "current.memberIds.length <= 1 && ...contains(user.uid)" comprueba
    // que el círculo tenga como máximo un miembro Y que ese miembro sea
    // justamente el usuario actual — es decir, "soy la única persona que
    // queda en este círculo".
    final isLastMember =
        current.memberIds.length <= 1 && current.memberIds.contains(user.uid);

    await showAdaptiveAlert(
      context: context,
      title: 'Salir del círculo',
      // El texto del diálogo cambia según sea o no el último miembro,
      // para avisar claramente la consecuencia real de la acción.
      content: Text(
        isLastMember
            ? 'Eres el único miembro — al salir, "${current.name}" se elimina por completo.'
            : '¿Seguro que quieres salir de "${current.name}"? Ya no verás ni compartirás '
                'ubicación con este círculo.',
      ),
      actions: [
        AdaptiveAlertAction(
            label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Salir',
          isDestructive: true,
          onPressed: () async {
            await context
                .read<CircleProvider>()
                .leaveCircle(current.id, user.uid);
            if (context.mounted) {
              Navigator.pop(context); // cierra el diálogo
              Navigator.pop(context); // vuelve a la lista de círculos
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final circleProvider = context.watch<CircleProvider>();
    // Toma la versión más reciente del círculo (por si se renombró)
    // en vez de quedarse con la instantánea que se pasó al navegar.
    final liveCircle = circleProvider.circles.firstWhere(
      (c) => c.id == circle.id,
      orElse: () => circle,
    );
    final isActive = circleProvider.activeCircle?.id == liveCircle.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(liveCircle.name),
        actions: [
          IconButton(
            icon: Icon(adaptiveIcon(
                material: Icons.edit_outlined,
                cupertino: CupertinoIcons.pencil)),
            tooltip: 'Renombrar',
            onPressed: () => _editName(context, liveCircle),
          ),
        ],
      ),
      body: Column(
        children: [
          ListTile(
            leading: Icon(adaptiveIcon(
              material: Icons.confirmation_number_outlined,
              cupertino: CupertinoIcons.number,
            )),
            title: const Text('Código de invitación'),
            subtitle: Text(liveCircle.inviteCode),
            trailing: IconButton(
              icon: Icon(adaptiveIcon(
                  material: Icons.copy_outlined,
                  cupertino: CupertinoIcons.doc_on_doc)),
              tooltip: 'Copiar código',
              onPressed: () {
                // "Clipboard.setData(ClipboardData(text: ...))" copia ese
                // texto al portapapeles del sistema, para que el usuario
                // pueda pegarlo directamente en un chat y compartirlo con
                // sus amigos/familia.
                Clipboard.setData(ClipboardData(text: liveCircle.inviteCode));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Código copiado.')),
                );
              },
            ),
          ),
          // El botón "Usar este círculo" solo se muestra si este NO es ya
          // el círculo activo (no tiene sentido mostrarlo si ya lo es).
          if (!isActive)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    circleProvider.setActiveCircle(liveCircle);
                    // "Navigator.of(context).popUntil((route) =>
                    // route.isFirst)" cierra TODAS las pantallas
                    // apiladas encima de la primera (el mapa), de un
                    // solo golpe — así, al cambiar de círculo activo, el
                    // usuario vuelve directo al mapa (ya mostrando el
                    // círculo recién elegido) en vez de tener que
                    // presionar "atrás" varias veces manualmente.
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  icon: Icon(adaptiveIcon(
                    material: Icons.check_circle_outline,
                    cupertino: CupertinoIcons.check_mark_circled,
                  )),
                  label: const Text('Usar este círculo'),
                ),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Este es tu círculo activo',
                  style: TextStyle(color: Colors.green)),
            ),
          const Divider(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Miembros',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          // "Expanded" hace que este widget ocupe TODO el espacio
          // vertical restante dentro de la Column (necesario para que la
          // lista de miembros, que puede ser larga, tenga un alto
          // definido y pueda desplazarse en vez de intentar crecer
          // infinitamente y romper el layout).
          Expanded(
            // "StreamBuilder" es el widget que conecta un Stream
            // directamente con la interfaz: cada vez que el stream emite
            // un valor nuevo, reconstruye automáticamente lo que devuelva
            // "builder", sin necesidad de un provider intermedio para
            // este caso puntual (la lista de miembros de un círculo que
            // ni siquiera tiene que ser el activo).
            child: StreamBuilder<List<UserModel>>(
              stream: circleProvider.watchMembersOf(liveCircle.id),
              builder: (context, snapshot) {
                // "snapshot.data" es el último valor recibido del stream
                // (puede ser null al principio, antes de que llegue el
                // primer dato); "?? []" usa una lista vacía como
                // respaldo.
                final members = snapshot.data ?? [];
                // "snapshot.hasData" indica si YA llegó al menos un valor
                // del stream (distinto de que la lista esté vacía: una
                // lista vacía real también "hasData").
                if (!snapshot.hasData) {
                  return const Center(child: AdaptiveLoadingIndicator());
                }
                if (members.isEmpty) {
                  return const Center(child: Text('Todavía no hay miembros.'));
                }
                return ListView.builder(
                  itemCount: members.length,
                  itemBuilder: (context, index) {
                    final member = members[index];
                    return ListTile(
                      // "CircleAvatar" es el widget estándar de Material
                      // para un avatar circular: si se le da
                      // "backgroundImage", muestra esa imagen recortada
                      // en círculo; si no, muestra su "child" (aquí, la
                      // inicial del nombre) sobre un círculo de color
                      // plano.
                      leading: CircleAvatar(
                        backgroundImage: member.photoUrl != null
                            ? NetworkImage(member.photoUrl!)
                            : null,
                        child: member.photoUrl == null
                            ? Text(member.name.isNotEmpty
                                ? member.name[0].toUpperCase()
                                : '?')
                            : null,
                      ),
                      title: Text(member.name),
                      // Solo el dueño del círculo tiene esta etiqueta
                      // extra debajo de su nombre.
                      subtitle: member.uid == liveCircle.ownerId
                          ? const Text('Dueño del círculo')
                          : null,
                      trailing: Icon(adaptiveIcon(
                        material: Icons.chevron_right,
                        cupertino: CupertinoIcons.chevron_forward,
                      )),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => MemberProfileScreen(user: member)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          // "SafeArea" aquí evita que el botón de "Salir del círculo"
          // quede tapado por la barra de navegación gestual de Android
          // (la franja del borde inferior en teléfonos sin botones
          // físicos). "top: false" indica que no hace falta aplicar el
          // margen de seguridad arriba (ya lo puso el SafeArea de más
          // arriba en el árbol, si lo hubiera).
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmLeave(context, liveCircle),
                  icon: Icon(adaptiveIcon(
                    material: Icons.logout,
                    cupertino: CupertinoIcons.square_arrow_right,
                  )),
                  label: const Text('Salir del círculo'),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
