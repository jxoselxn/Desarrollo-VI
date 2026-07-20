import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/platform/adaptive.dart';
import '../../providers/auth_provider.dart';
import '../../providers/circle_provider.dart';
import '../../providers/snapshot_provider.dart';
import '../../models/snapshot_model.dart';
import '../shared/comments_section.dart';

/// Permite capturar una foto con la cámara, asociarla a la ubicación
/// actual y publicarla en el círculo activo. También muestra el
/// historial de instantáneas del círculo (galería tipo "mapa social").
class SnapshotsScreen extends StatefulWidget {
  const SnapshotsScreen({super.key});

  @override
  State<SnapshotsScreen> createState() => _SnapshotsScreenState();
}

class _SnapshotsScreenState extends State<SnapshotsScreen> {
  @override
  void initState() {
    super.initState();
    // A diferencia de MapScreen (que necesita esperar al siguiente frame
    // con addPostFrameCallback porque también arranca el GPS), aquí basta
    // con leer el círculo activo directamente: MapScreen ya se aseguró de
    // que exista antes de que se pudiera llegar a esta pantalla.
    final circleId = context.read<CircleProvider>().activeCircle?.id;
    if (circleId != null) {
      context.read<SnapshotProvider>().loadSnapshots(circleId);
    }
  }

  // Flujo de "capturar y publicar": primero pide una descripción
  // opcional, luego dispara la captura+subida real.
  Future<void> _captureSnapshot() async {
    final user = context.read<AuthProvider>().currentUser;
    final circleId = context.read<CircleProvider>().activeCircle?.id;

    if (user == null || circleId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Selecciona un círculo activo antes de publicar.')),
      );
      return;
    }

    final caption = await _askCaption();
    if (caption == null) return; // el usuario canceló

    final snapshotProvider = context.read<SnapshotProvider>();
    final success = await snapshotProvider.captureAndPublishSnapshot(
      userId: user.uid,
      circleId: circleId,
      // Si el usuario dejó el campo de descripción vacío, se guarda como
      // null en vez de un texto vacío.
      caption: caption.isEmpty ? null : caption,
    );

    // Solo muestra el mensaje de error si de verdad hubo un error
    // específico (publishError != null) — si el usuario simplemente
    // canceló la cámara, "success" es false pero publishError queda en
    // null, y no se muestra ningún SnackBar (ver SnapshotProvider).
    if (!success && mounted && snapshotProvider.publishError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(snapshotProvider.publishError!)),
      );
    }
  }

  // Pequeño diálogo que pide una descripción de texto opcional antes de
  // abrir la cámara. Devuelve el texto escrito, o null si se canceló.
  Future<String?> _askCaption() async {
    final controller = TextEditingController();
    // "showAdaptiveAlert<String>" — el "<String>" indica que este diálogo
    // en particular va a devolver un texto (via Navigator.pop(context,
    // valor) dentro de sus acciones).
    return showAdaptiveAlert<String>(
      context: context,
      title: 'Nueva instantánea',
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Descripción (opcional)'),
      ),
      actions: [
        AdaptiveAlertAction(
            label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Tomar foto',
          isDefault: true,
          // Cierra el diálogo devolviendo el texto escrito como
          // resultado de showAdaptiveAlert.
          onPressed: () => Navigator.pop(context, controller.text.trim()),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshotProvider = context.watch<SnapshotProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Instantáneas')),
      // Tres estados posibles del cuerpo de la pantalla, evaluados en
      // orden con operadores ternarios anidados: (1) hubo un error al
      // cargar, (2) no hay ninguna instantánea todavía, (3) hay una
      // lista para mostrar.
      body: snapshotProvider.loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudieron cargar las instantáneas del círculo:\n'
                  '${snapshotProvider.loadError}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            )
          : snapshotProvider.snapshots.isEmpty
              ? const Center(child: Text('Aún no hay instantáneas publicadas.'))
              // "GridView.builder" es como ListView.builder pero organiza
              // los elementos en una cuadrícula (varias columnas) en vez
              // de una sola columna vertical.
              : GridView.builder(
                  padding: const EdgeInsets.all(8),
                  // "SliverGridDelegateWithFixedCrossAxisCount" define
                  // cómo se acomoda la cuadrícula: "crossAxisCount: 2"
                  // fuerza siempre 2 columnas, con 8px de espacio entre
                  // columnas y entre filas.
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: snapshotProvider.snapshots.length,
                  itemBuilder: (context, index) {
                    final SnapshotModel snap =
                        snapshotProvider.snapshots[index];
                    // "GestureDetector" envuelve cualquier widget para
                    // detectarle toques/gestos (aquí, "onTap") — se usa
                    // en vez de un botón porque queremos que TODA la
                    // celda (la imagen completa) sea tocable, no solo un
                    // botón dentro de ella.
                    return GestureDetector(
                      onTap: () => _showDetail(context, snap),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        // "Stack" apila widgets uno ENCIMA del otro (a
                        // diferencia de Column/Row, que los ponen uno al
                        // lado del otro) — aquí se usa para poner el
                        // texto de la descripción flotando sobre la
                        // esquina inferior de la foto.
                        child: Stack(
                          fit: StackFit.expand, // todos los hijos del
                                                 // Stack ocupan el mismo
                                                 // tamaño que el Stack
                                                 // completo.
                          children: [
                            CachedNetworkImage(
                              imageUrl: snap.imageUrl,
                              fit: BoxFit.cover,
                              // Mientras la imagen se descarga, muestra
                              // un círculo de carga en su lugar.
                              placeholder: (context, url) => const Center(
                                  child: CircularProgressIndicator()),
                              // Si la imagen falla al cargar (por
                              // ejemplo, sin conexión), muestra un ícono
                              // de "imagen rota" en vez de dejar un
                              // espacio en blanco sin explicación.
                              errorWidget: (context, url, error) =>
                                  const Icon(Icons.broken_image_outlined),
                            ),
                            // Solo se agrega esta franja de texto si la
                            // instantánea tiene descripción.
                            if (snap.caption != null)
                              // "Positioned" solo funciona dentro de un
                              // Stack: fija a su hijo en una posición
                              // exacta relativa al Stack (aquí, pegado a
                              // los tres bordes bottom/left/right, es
                              // decir, una franja horizontal abajo del
                              // todo).
                              Positioned(
                                bottom: 0,
                                left: 0,
                                right: 0,
                                child: Container(
                                  color: Colors.black54, // negro
                                                          // semitransparente,
                                                          // para que el
                                                          // texto blanco
                                                          // resalte sobre
                                                          // cualquier
                                                          // foto.
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 4),
                                  child: Text(
                                    snap.caption!,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 12),
                                    maxLines: 1, // nunca más de una línea.
                                    // Si el texto no cabe, lo corta y
                                    // agrega "..." al final en vez de
                                    // desbordar.
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed:
            snapshotProvider.isUploading ? null : () => _captureSnapshot(),
        icon: snapshotProvider.isUploading
            ? const AdaptiveLoadingIndicator(size: 16, color: Colors.white)
            : Icon(adaptiveIcon(
                material: Icons.camera_alt_outlined,
                cupertino: CupertinoIcons.camera,
              )),
        label: Text(snapshotProvider.isUploading ? 'Subiendo…' : 'Capturar'),
      ),
    );
  }

  // Panel deslizable con el detalle completo de una instantánea: foto
  // grande, descripción, fecha, coordenadas, botón de borrar (si es el
  // dueño) y sus comentarios. Prácticamente idéntico al que existe en
  // map_screen.dart (se muestra desde dos lugares distintos de la app:
  // la galería y el mapa).
  void _showDetail(BuildContext context, SnapshotModel snap) {
    final isOwner =
        context.read<AuthProvider>().currentUser?.uid == snap.userId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: double.infinity,
                    height: MediaQuery.of(ctx).size.height * 0.4,
                    child: CachedNetworkImage(
                        imageUrl: snap.imageUrl, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 12),
                if (snap.caption != null) Text(snap.caption!),
                const SizedBox(height: 4),
                Text(
                  DateFormat('dd/MM/yyyy HH:mm').format(snap.createdAt),
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                Text(
                  // "toStringAsFixed(5)" redondea el número decimal a 5
                  // posiciones después del punto — suficiente precisión
                  // para ubicar el punto casi exacto (~1 metro), sin
                  // mostrar los muchos decimales "de más" que trae el
                  // GPS crudo.
                  'Ubicación: ${snap.location.latitude.toStringAsFixed(5)}, '
                  '${snap.location.longitude.toStringAsFixed(5)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                if (isOwner) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _confirmDeleteSnapshot(snap);
                      },
                      icon: Icon(adaptiveIcon(
                        material: Icons.delete_outline,
                        cupertino: CupertinoIcons.delete,
                      )),
                      label: const Text('Eliminar instantánea'),
                      style:
                          OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    ),
                  ),
                ],
                const Divider(height: 32),
                CommentsSection(targetId: snap.id, targetType: 'snapshot'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Diálogo de confirmación antes de borrar una instantánea.
  Future<void> _confirmDeleteSnapshot(SnapshotModel snap) async {
    await showAdaptiveAlert(
      context: context,
      title: 'Eliminar instantánea',
      content: const Text('Esta acción no se puede deshacer.'),
      actions: [
        AdaptiveAlertAction(
            label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Eliminar',
          isDestructive: true,
          onPressed: () async {
            await context.read<SnapshotProvider>().deleteSnapshot(snap.id);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ],
    );
  }
}
