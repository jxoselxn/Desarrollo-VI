import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/platform/adaptive.dart';
import '../../models/place_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/circle_provider.dart';
import '../../providers/places_provider.dart';
import '../../services/camera_service.dart';
import '../../services/firestore_service.dart';
import '../../services/location_service.dart';
import '../shared/location_picker_screen.dart';
import 'place_detail_screen.dart';

/// Permite definir y visualizar los lugares importantes del círculo
/// activo (ej. "Casa de Ana", "Universidad", "Trabajo"). El nombre es
/// libre — no se pide categoría — y la ubicación se elige tocando el
/// mapa, no necesariamente donde está parado quien lo crea (así se
/// puede agregar, por ejemplo, la casa de otro integrante del círculo).
class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key});

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final LocationService _locationService = LocationService();
  final CameraService _cameraService = CameraService();

  // Flujo completo de "agregar lugar": primero elegir el punto en el
  // mapa, después pedir nombre/radio/foto.
  Future<void> _addPlace() async {
    LatLng? initial;
    try {
      // Intenta usar la posición GPS actual como punto de partida sugerido
      // en el selector de mapa (el usuario después puede arrastrar el pin
      // a cualquier otro lugar).
      final position = await _locationService.getCurrentPosition();
      initial = LatLng(position.latitude, position.longitude);
    } catch (_) {
      // Sin ubicación disponible todavía: el picker cae a su punto por defecto.
    }

    if (!mounted) return;
    // "Navigator.of(context).push<LatLng>(...)" abre LocationPickerScreen
    // y ESPERA a que esa pantalla se cierre devolviendo un valor. El
    // "<LatLng>" indica qué tipo de dato se espera recibir de vuelta —
    // LocationPickerScreen hace "Navigator.pop(context, latLngElegido)"
    // internamente cuando el usuario confirma su elección.
    final picked = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'Ubicación del lugar',
          initialPosition: initial,
        ),
      ),
    );
    // Si "picked" es null, el usuario canceló sin elegir ningún punto.
    if (picked == null || !mounted) return;

    await _showNameDialog(picked);
  }

  // Segundo paso: diálogo para completar nombre, radio y foto opcional
  // del lugar, ya con la ubicación elegida.
  Future<void> _showNameDialog(LatLng location) async {
    final nameController = TextEditingController();
    // Se le pone "100" como texto inicial, así el radio por defecto
    // queda visible y editable en vez de vacío.
    final radiusController = TextEditingController(text: '100');
    // Variable local (no un TextEditingController) que guarda la foto
    // elegida, si la hay. No es "final" porque su valor cambia dentro del
    // diálogo cuando el usuario elige una foto.
    XFile? photo;

    await showAdaptiveAlert(
      context: context,
      title: 'Nuevo lugar',
      // "StatefulBuilder" es un truco muy común en Flutter: permite tener
      // una porción de UI con su propio estado interno (aquí, poder
      // actualizar visualmente si ya se eligió una foto o no) DENTRO de
      // un diálogo, sin tener que convertir toda la pantalla en un
      // StatefulWidget separado. Su "builder" recibe un "setDialogState"
      // propio (distinto del setState normal) que solo redibuja el
      // contenido de este diálogo.
      content: StatefulBuilder(
        builder: (ctx, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true, // el teclado se abre automáticamente
                                // apuntando a este campo apenas se abre
                                // el diálogo.
              decoration:
                  const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: radiusController,
              keyboardType: TextInputType.number, // teclado numérico.
              decoration:
                  const InputDecoration(labelText: 'Radio de geocerca (m)'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await _cameraService.pickFromGallery();
                // "setDialogState(() => photo = picked)" actualiza la
                // variable Y redibuja el contenido del diálogo (para que
                // el texto del botón cambie a "Foto elegida"), sin
                // afectar el resto de la pantalla de atrás.
                if (picked != null) setDialogState(() => photo = picked);
              },
              icon: Icon(adaptiveIcon(
                material: Icons.image_outlined,
                cupertino: CupertinoIcons.photo,
              )),
              // Cambia el texto del botón según si ya se eligió una foto
              // o no.
              label: Text(
                  photo == null ? 'Agregar foto (opcional)' : 'Foto elegida ✓'),
            ),
          ],
        ),
      ),
      actions: [
        AdaptiveAlertAction(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AdaptiveAlertAction(
          label: 'Guardar',
          isDefault: true,
          onPressed: () async {
            final user = context.read<AuthProvider>().currentUser;
            final circleId = context.read<CircleProvider>().activeCircle?.id;

            if (nameController.text.trim().isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Ponle un nombre al lugar.')),
              );
              return;
            }
            // Sin círculo activo no hay dónde guardar el lugar (todo
            // lugar pertenece a un círculo) — se avisa con un mensaje
            // claro en vez de fallar en silencio.
            if (user == null || circleId == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Primero crea o únete a un círculo (ícono de grupo, arriba) '
                    'antes de agregar un lugar.',
                  ),
                ),
              );
              return;
            }

            // Se genera el ID del lugar ANTES de crear el documento
            // completo, porque hace falta ese ID para nombrar la carpeta
            // de Cloudinary donde se sube su foto (si tiene).
            final placeId = _firestoreService.newId('places');
            String? photoUrl;
            try {
              if (photo != null) {
                photoUrl =
                    await _cameraService.uploadPlacePhoto(photo!, placeId);
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('No se pudo subir la foto: $e')),
                );
              }
              return;
            }

            final place = PlaceModel(
              id: placeId,
              circleId: circleId,
              createdBy: user.uid,
              name: nameController.text.trim(),
              location: GeoPoint(location.latitude, location.longitude),
              // "double.tryParse(...)" intenta convertir el texto escrito
              // a un número decimal; si el usuario escribió algo que no
              // es un número válido, devuelve null, y "?? 100" usa 100
              // como radio de respaldo en ese caso.
              radiusMeters: double.tryParse(radiusController.text) ?? 100,
              photoUrl: photoUrl,
            );

            try {
              await context.read<PlacesProvider>().createPlace(place);
              if (context.mounted) Navigator.pop(context);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('No se pudo guardar el lugar: $e')),
                );
              }
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final places = context.watch<PlacesProvider>().places;
    final currentUid = context.watch<AuthProvider>().currentUser?.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('Lugares importantes')),
      // Operador ternario: si la lista está vacía, muestra un mensaje
      // centrado; si no, muestra la lista real.
      body: places.isEmpty
          ? const Center(child: Text('Aún no hay lugares definidos.'))
          // "ListView.builder" dibuja una lista desplazable de forma
          // eficiente: en vez de crear TODOS los widgets de la lista de
          // una vez, solo construye (llamando a "itemBuilder") los que
          // están actualmente visibles en pantalla (más un pequeño
          // margen), lo cual es mucho más rápido si la lista es larga.
          : ListView.builder(
              itemCount: places.length, // cuántos elementos tiene la
                                         // lista en total.
              itemBuilder: (context, index) {
                final place = places[index];
                final isOwner = place.createdBy == currentUid;
                // "ListTile" es el widget estándar de Material para una
                // fila de lista con un ícono a la izquierda, un título,
                // un subtítulo y algo opcional a la derecha.
                return ListTile(
                  leading: Icon(adaptiveIcon(
                    material: Icons.place_outlined,
                    cupertino: CupertinoIcons.location_solid,
                  )),
                  title: Text(place.name),
                  subtitle: Text('Radio: ${place.radiusMeters.toInt()} m'),
                  // Solo muestra la flechita ">" si el usuario actual es
                  // quien creó este lugar (una pista visual sutil de que
                  // puede editarlo/borrarlo al entrar); si no, no muestra
                  // nada a la derecha.
                  trailing: isOwner
                      ? Icon(adaptiveIcon(
                          material: Icons.chevron_right,
                          cupertino: CupertinoIcons.chevron_forward,
                        ))
                      : null,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => PlaceDetailScreen(place: place)),
                  ),
                );
              },
            ),
      // "FloatingActionButton.extended" es una variante del botón
      // flotante que, en vez de ser solo un círculo con un ícono, es más
      // ancho y muestra también un texto ("label") junto al ícono.
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addPlace,
        icon: Icon(adaptiveIcon(
          material: Icons.add_location_alt_outlined,
          cupertino: CupertinoIcons.add_circled,
        )),
        label: const Text('Agregar lugar'),
      ),
    );
  }
}
