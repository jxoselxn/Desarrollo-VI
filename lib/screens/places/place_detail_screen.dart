// Widget que muestra imágenes de red con caché automática en disco (no
// hay que volver a descargar la misma foto cada vez que se abre esta
// pantalla).
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/platform/adaptive.dart';
import '../../models/place_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/places_provider.dart';
import '../../services/camera_service.dart';
import '../shared/comments_section.dart';

/// Detalle de un lugar: foto (agregarla/cambiarla si eres quien lo
/// creó), datos de la geocerca y comentarios públicos del círculo.
/// Solo quien lo creó puede editar la foto o eliminar el lugar — el
/// resto de los miembros pueden verlo y comentar.
class PlaceDetailScreen extends StatefulWidget {
  // "final PlaceModel place" es el dato que esta pantalla recibe desde
  // quien la abre (PlacesScreen o MapScreen) — la "instantánea" del lugar
  // en el momento en que se tocó, que build() más abajo refresca contra
  // el estado más actual del provider.
  final PlaceModel place;

  const PlaceDetailScreen({super.key, required this.place});

  @override
  State<PlaceDetailScreen> createState() => _PlaceDetailScreenState();
}

class _PlaceDetailScreenState extends State<PlaceDetailScreen> {
  final CameraService _cameraService = CameraService();
  bool _uploadingPhoto = false; // true mientras se sube una foto nueva.

  // Muestra un diálogo con dos opciones (cámara o galería) para elegir de
  // dónde sacar la nueva foto del lugar.
  Future<void> _changePhoto(BuildContext context) async {
    await showAdaptiveAlert(
      context: context,
      title: 'Foto del lugar',
      actions: [
        AdaptiveAlertAction(
          label: 'Tomar foto',
          onPressed: () {
            Navigator.pop(context); // cierra el diálogo de elección...
            _uploadPhoto(fromCamera: true); // ...y arranca la subida.
          },
        ),
        AdaptiveAlertAction(
          label: 'Elegir de galería',
          onPressed: () {
            Navigator.pop(context);
            _uploadPhoto(fromCamera: false);
          },
        ),
        AdaptiveAlertAction(
            label: 'Cancelar', onPressed: () => Navigator.pop(context)),
      ],
    );
  }

  // Toma/elige la foto, la sube a Cloudinary y actualiza el lugar en
  // Firestore con la nueva URL.
  Future<void> _uploadPhoto({required bool fromCamera}) async {
    setState(() => _uploadingPhoto = true);
    try {
      final photo = fromCamera
          ? await _cameraService.capturePhoto()
          : await _cameraService.pickFromGallery();
      if (photo == null) return; // el usuario canceló.

      final url = await _cameraService.uploadPlacePhoto(photo, widget.place.id);
      if (!mounted) return;
      await context
          .read<PlacesProvider>()
          .updatePlacePhoto(widget.place.id, url);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo subir la foto: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  // Diálogo de confirmación antes de borrar el lugar por completo.
  Future<void> _confirmDelete(BuildContext context) async {
    await showAdaptiveAlert(
      context: context,
      title: 'Eliminar lugar',
      content: Text(
          '¿Eliminar "${widget.place.name}"? Esta acción no se puede deshacer.'),
      actions: [
        AdaptiveAlertAction(
            label: 'Cancelar', onPressed: () => Navigator.pop(context)),
        AdaptiveAlertAction(
          label: 'Eliminar',
          isDestructive: true,
          onPressed: () async {
            await context.read<PlacesProvider>().deletePlace(widget.place.id);
            if (context.mounted) {
              Navigator.pop(context); // cierra el diálogo
              Navigator.pop(context); // vuelve a la lista de lugares
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final placesProvider = context.watch<PlacesProvider>();
    // Toma la versión más reciente (por si le cambiaron la foto)
    // en vez de la instantánea que se pasó al navegar.
    // "firstWhere" busca, dentro de la lista actual de lugares del
    // provider, el que tenga el mismo id que "widget.place" — así, si
    // otro miembro del círculo (o este mismo usuario, hace un segundo)
    // cambió la foto del lugar, esta pantalla ve el dato actualizado en
    // tiempo real en vez de quedarse con los datos "congelados" del
    // momento en que se abrió. "orElse" da un valor de respaldo (el
    // original) por si, por algún motivo, ya no se encuentra en la lista.
    final place = placesProvider.places.firstWhere(
      (p) => p.id == widget.place.id,
      orElse: () => widget.place,
    );
    final isOwner =
        context.watch<AuthProvider>().currentUser?.uid == place.createdBy;

    return Scaffold(
      appBar: AppBar(
        title: Text(place.name),
        actions: [
          // El botón de eliminar solo aparece en la barra superior si el
          // usuario actual es quien creó este lugar.
          if (isOwner)
            IconButton(
              icon: Icon(adaptiveIcon(
                  material: Icons.delete_outline,
                  cupertino: CupertinoIcons.delete)),
              tooltip: 'Eliminar lugar',
              onPressed: () => _confirmDelete(context),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: double.infinity,
                height: 200,
                // Si el lugar tiene foto, se muestra con
                // CachedNetworkImage (con caché); si no, se muestra un
                // ícono de imagen genérico sobre un fondo gris.
                child: place.photoUrl != null
                    ? CachedNetworkImage(
                        imageUrl: place.photoUrl!, fit: BoxFit.cover)
                    : Container(
                        // "Container" es el widget "todo en uno" de
                        // Flutter para dar color de fondo, tamaño,
                        // bordes, etc. a algo — aquí se usa solo para
                        // pintar el fondo gris detrás del ícono.
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: Icon(
                          adaptiveIcon(
                              material: Icons.image_outlined,
                              cupertino: CupertinoIcons.photo),
                          size: 48,
                          color: Colors.grey,
                        ),
                      ),
              ),
            ),
            // El botón de agregar/cambiar foto solo se muestra al dueño.
            if (isOwner) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _uploadingPhoto ? null : () => _changePhoto(context),
                icon: _uploadingPhoto
                    ? const AdaptiveLoadingIndicator(size: 16)
                    : Icon(adaptiveIcon(
                        material: Icons.camera_alt_outlined,
                        cupertino: CupertinoIcons.camera,
                      )),
                label: Text(
                    place.photoUrl == null ? 'Agregar foto' : 'Cambiar foto'),
              ),
            ],
            const SizedBox(height: 16),
            Text('Radio de geocerca: ${place.radiusMeters.toInt()} m'),
            if (!isOwner) ...[
              const SizedBox(height: 4),
              const Text(
                'Solo quien creó este lugar puede editarlo o eliminarlo.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
            const Divider(height: 32),
            // Sección de comentarios públicos, compartida con las
            // instantáneas (ver comments_section.dart), pasándole el id
            // de este lugar.
            CommentsSection(targetId: place.id, targetType: 'place'),
          ],
        ),
      ),
    );
  }
}
