import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
// Paquete oficial que da el widget "GoogleMap" y todos los tipos
// relacionados (Marker, LatLng, CameraPosition, etc.).
import 'package:google_maps_flutter/google_maps_flutter.dart';
// Paquete externo para formatear fechas de forma legible (ej.
// "19/07/2026 08:30" en vez del formato crudo de DateTime).
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/platform/adaptive.dart';
import '../../providers/auth_provider.dart';
import '../../providers/location_provider.dart';
import '../../providers/circle_provider.dart';
import '../../providers/places_provider.dart';
import '../../providers/snapshot_provider.dart';
import '../../models/snapshot_model.dart';
import '../../models/place_model.dart';
import '../../services/marker_icon_service.dart';
import '../circles/circles_screen.dart';
import '../places/places_screen.dart';
import '../places/place_detail_screen.dart';
import '../shared/comments_section.dart';
import '../snapshots/snapshots_screen.dart';
import '../profile/profile_screen.dart';

/// Pantalla central de la app: mapa con ubicaciones de los miembros
/// del círculo activo, lugares importantes e instantáneas.
// Es un StatefulWidget porque necesita guardar el controlador del mapa,
// qué pestaña de la barra inferior está seleccionada, etc. — datos que
// cambian con el tiempo y son propios de esta pantalla, no vienen de
// ningún provider.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  // Objeto que representa el mapa de Google ya "vivo" en pantalla, una
  // vez que terminó de crearse (antes de eso es null). Permite controlarlo
  // desde código: mover la cámara, animarla, etc.
  GoogleMapController? _mapController;
  int _selectedTab = 0; // qué pestaña de la barra de navegación inferior
                         // está resaltada.
  String? _loadedCircleId; // último círculo para el que ya se pidió
                            // cargar lugares/instantáneas (evita
                            // repetirlo en cada build).
  bool _cameraCentered = false; // si ya se centró la cámara del mapa en
                                 // la posición real del usuario (solo se
                                 // hace una vez).
  // "Set<String>" es como una List pero sin duplicados ni orden
  // garantizado — aquí guarda qué URLs de foto de perfil ya se mandaron a
  // procesar como ícono circular, para no pedirlo dos veces mientras se
  // está generando.
  final Set<String> _pendingAvatarUrls = {};

  // "initState()" es un método especial de State que Flutter llama UNA
  // SOLA VEZ, apenas se crea este widget (antes del primer build()) — es
  // el lugar típico para arrancar cosas que deben pasar una sola vez,
  // como iniciar el rastreo de ubicación.
  @override
  void initState() {
    super.initState(); // siempre hay que llamar a la versión del padre
                        // primero.
    // "WidgetsBinding.instance.addPostFrameCallback(...)" programa una
    // función para que se ejecute justo DESPUÉS de que Flutter termine de
    // dibujar el primer frame de esta pantalla. Se usa porque _initData()
    // necesita usar "context" para leer providers, y eso no es seguro
    // hacerlo todavía dentro de initState() en el mismo instante en que
    // se crea el widget.
    WidgetsBinding.instance.addPostFrameCallback((_) => _initData());
  }

  // Arranca el seguimiento de ubicación del usuario actual.
  void _initData() {
    final auth = context.read<AuthProvider>();
    final locationProvider = context.read<LocationProvider>();

    final user = auth.currentUser;
    if (user == null) return;

    // El tracking arranca ya (con la lista de lugares que haya en ese
    // momento); en cuanto el círculo activo y sus lugares carguen, se
    // reflejan solos vía PlacesProvider (ver build()).
    locationProvider.startTracking(user.uid, []);
  }

  /// Cada vez que build() corre, revisa si el círculo activo cambió
  /// y, de ser así, dispara la carga de sus lugares/instantáneas.
  void _syncActiveCircle(String? activeCircleId) {
    // Si no hay círculo activo, o es el mismo que ya se había cargado, no
    // hay nada nuevo que hacer.
    if (activeCircleId == null || activeCircleId == _loadedCircleId) return;
    _loadedCircleId = activeCircleId;
    // Igual que en initState, se pospone la llamada a después de que
    // termine de dibujarse el frame actual — llamar a
    // "context.read<...>().algo()" que internamente hace
    // "notifyListeners()" DURANTE un build() en curso causaría un error
    // de Flutter ("no se puede notificar mientras se está construyendo").
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return; // por si el usuario ya salió de esta pantalla.
      context.read<PlacesProvider>().loadPlaces(activeCircleId);
      context.read<SnapshotProvider>().loadSnapshots(activeCircleId);
    });
  }

  /// Devuelve el ícono circular ya generado a partir de la foto de
  /// perfil, si está en caché. Si no, dispara la descarga/generación
  /// en segundo plano (una sola vez por URL) y hace `setState` cuando
  /// esté lista; mientras tanto se usa el pin verde por defecto.
  BitmapDescriptor? _avatarIconFor(String? photoUrl) {
    if (photoUrl == null) return null;

    // Si ya se generó antes el ícono circular para esta foto, se
    // devuelve directamente.
    final cached = MarkerIconService.cached(photoUrl);
    if (cached != null) return cached;

    // "_pendingAvatarUrls.add(photoUrl)" agrega la URL al set y devuelve
    // true SOLO si no estaba ya adentro (así se evita lanzar la
    // generación del ícono más de una vez para la misma URL mientras
    // todavía está en proceso).
    if (_pendingAvatarUrls.add(photoUrl)) {
      // Dispara la descarga/recorte en segundo plano; cuando termine
      // (".then(...)"), si el widget sigue existiendo, se llama a
      // "setState(() {})" — un setState "vacío" que no cambia ningún
      // dato pero le dice a Flutter "vuelve a ejecutar build()", lo que
      // permite que esta vez _avatarIconFor encuentre el ícono ya en
      // caché y lo use.
      MarkerIconService.circularFromUrl(photoUrl).then((_) {
        if (mounted) setState(() {});
      });
    }
    // Mientras se genera, se devuelve null (build() usará el pin verde
    // por defecto como respaldo temporal).
    return null;
  }

  // Arma el conjunto completo de marcadores a dibujar en el mapa:
  // miembros del círculo, lugares e instantáneas, todos juntos.
  Set<Marker> _buildMarkers(
    CircleProvider circleProvider,
    PlacesProvider placesProvider,
    SnapshotProvider snapshotProvider,
  ) {
    // "<Marker>{}" crea un Set vacío de marcadores (Google Maps espera un
    // Set, no una List, para sus marcadores).
    final markers = <Marker>{};

    // Un marcador por cada miembro del círculo que ya haya compartido su
    // ubicación al menos una vez.
    for (final member in circleProvider.membersLocations) {
      if (member.lastLocation == null) continue; // "continue" salta a la
                                                   // siguiente vuelta del
                                                   // for sin agregar
                                                   // marcador para este
                                                   // miembro.
      markers.add(
        Marker(
          // "MarkerId" debe ser único por marcador; se arma con un
          // prefijo ("user_") + el uid, para no chocar con los ids de
          // lugares o instantáneas.
          markerId: MarkerId('user_${member.uid}'),
          position: LatLng(
            member.lastLocation!.latitude,
            member.lastLocation!.longitude,
          ),
          // Texto que aparece si se toca el marcador (un pequeño globo
          // con el nombre).
          infoWindow: InfoWindow(title: member.name),
          // Usa el ícono circular con su foto si ya está listo; si no
          // (todavía generándose, o no tiene foto), cae en el pin verde
          // estándar de Google Maps ("??" es el operador de respaldo ya
          // explicado en otros archivos).
          icon: _avatarIconFor(member.photoUrl) ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        ),
      );
    }

    // Un marcador azul por cada lugar del círculo.
    for (final place in placesProvider.places) {
      markers.add(
        Marker(
          markerId: MarkerId('place_${place.id}'),
          position: LatLng(place.location.latitude, place.location.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure,
          ),
          // "onTap" es el evento de Google Maps que se dispara al tocar
          // este marcador específico; abre el detalle de ese lugar.
          onTap: () => _openPlaceDetail(place),
        ),
      );
    }

    // Un marcador violeta por cada instantánea del círculo.
    for (final snap in snapshotProvider.snapshots) {
      markers.add(
        Marker(
          markerId: MarkerId('snapshot_${snap.id}'),
          position: LatLng(snap.location.latitude, snap.location.longitude),
          infoWindow: InfoWindow(
            title: snap.caption ?? 'Instantánea',
            // "DateFormat('dd/MM/yyyy HH:mm').format(...)" convierte la
            // fecha interna de Dart al formato legible día/mes/año
            // hora:minuto.
            snippet: DateFormat('dd/MM/yyyy HH:mm').format(snap.createdAt),
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueViolet,
          ),
          onTap: () => _showSnapshotSheet(snap),
        ),
      );
    }

    return markers;
  }

  // Abre la pantalla de detalle de un lugar.
  void _openPlaceDetail(PlaceModel place) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlaceDetailScreen(place: place)),
    );
  }

  // Muestra un panel deslizable desde abajo (bottom sheet) con el
  // detalle de una instantánea: foto, descripción, fecha, botón de
  // borrar (si es el dueño) y sus comentarios.
  void _showSnapshotSheet(SnapshotModel snap) {
    final isOwner =
        context.read<AuthProvider>().currentUser?.uid == snap.userId;

    // "showModalBottomSheet" abre un panel que sube desde el borde
    // inferior de la pantalla, oscureciendo el resto (modal = bloquea la
    // interacción con lo de atrás hasta cerrarlo).
    showModalBottomSheet(
      context: context,
      // "isScrollControlled: true" permite que el panel pueda crecer más
      // allá de la mitad de la pantalla (necesario porque adentro hay una
      // imagen + texto + comentarios, que puede ser bastante contenido).
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          // Cuando aparece el teclado (por ejemplo al escribir un
          // comentario dentro de este panel), "MediaQuery.of(ctx).
          // viewInsets.bottom" mide cuánto espacio ocupa el teclado en
          // ese momento, y se agrega como margen inferior — así el
          // teclado no tapa el campo de texto de los comentarios.
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          // "SingleChildScrollView" permite que todo su contenido se
          // pueda desplazar verticalmente si no entra completo en la
          // pantalla (necesario aquí porque el contenido, imagen +
          // comentarios, puede ser más alto que el panel visible).
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              // "MainAxisSize.min" le dice a la Column que ocupe solo el
              // alto que necesitan sus hijos, no todo el espacio
              // disponible (importante dentro de un bottom sheet, para
              // que no quede con un hueco vacío enorme).
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // "ClipRRect" recorta a su hijo con esquinas redondeadas.
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: double.infinity, // ocupa todo el ancho
                                             // disponible.
                    // Altura fija basada en el 40% del alto de la
                    // pantalla — esto es justo lo que arregló el bug de
                    // "desbordamiento visual" (franjas amarillas/negras)
                    // descrito en el documento técnico: sin un límite de
                    // tamaño, una imagen podía romper el layout del panel.
                    height: MediaQuery.of(ctx).size.height * 0.4,
                    child: Image.network(snap.imageUrl, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 12),
                // Solo se muestra el texto de descripción si existe
                // (snap.caption no es null).
                if (snap.caption != null) Text(snap.caption!),
                const SizedBox(height: 4),
                Text(
                  DateFormat('dd/MM/yyyy HH:mm').format(snap.createdAt),
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                // "if (isOwner) [...]" dentro de una lista de widgets es
                // una construcción especial de Dart: si la condición es
                // falsa, esos widgets simplemente no se agregan a la
                // lista final (no ocupan espacio ni existen).
                if (isOwner) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx); // cierra el bottom sheet antes
                                             // de mostrar el diálogo de
                                             // confirmación.
                        await showAdaptiveAlert(
                          context: context,
                          title: 'Eliminar instantánea',
                          content:
                              const Text('Esta acción no se puede deshacer.'),
                          actions: [
                            AdaptiveAlertAction(
                                label: 'Cancelar',
                                onPressed: () => Navigator.pop(context)),
                            AdaptiveAlertAction(
                              label: 'Eliminar',
                              isDestructive: true,
                              onPressed: () async {
                                await context
                                    .read<SnapshotProvider>()
                                    .deleteSnapshot(snap.id);
                                if (context.mounted) Navigator.pop(context);
                              },
                            ),
                          ],
                        );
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
                const Divider(height: 32), // línea horizontal separadora.
                // Reutiliza el mismo widget de comentarios que se usa en
                // el detalle de un lugar (ver comments_section.dart),
                // pasándole el id de esta instantánea.
                CommentsSection(targetId: snap.id, targetType: 'snapshot'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Se observan (context.watch) todos los providers cuyos cambios deben
    // redibujar esta pantalla: usuario actual, círculo activo y sus
    // miembros, lugares, instantáneas, y posición GPS propia.
    final authUser = context.watch<AuthProvider>().currentUser;
    final circleProvider = context.watch<CircleProvider>();
    final placesProvider = context.watch<PlacesProvider>();
    final snapshotProvider = context.watch<SnapshotProvider>();
    final locationProvider = context.watch<LocationProvider>();

    // circleIds ahora llega en vivo desde AuthProvider (ver
    // FirestoreService.watchUser): en cuanto el usuario crea o se une
    // a un círculo, esto lo detecta sin reiniciar la app.
    if (authUser != null) {
      circleProvider.loadCircles(authUser.circleIds);
    }
    _syncActiveCircle(circleProvider.activeCircle?.id);
    // Mantiene el geofencing al día con los lugares vigentes, sin
    // reiniciar el tracking (ver LocationProvider.updatePlaces).
    locationProvider.updatePlaces(placesProvider.places);

    final currentPosition = locationProvider.currentPosition;
    // Si todavía no hay ninguna posición GPS real, el mapa arranca
    // centrado en una coordenada fija de respaldo (David, Chiriquí) en
    // vez de mostrar un mapa vacío del océano (0,0).
    final initialTarget = currentPosition != null
        ? LatLng(currentPosition.latitude, currentPosition.longitude)
        : const LatLng(8.4333, -82.4333); // David, Chiriquí, por defecto

    // Centra la cámara una sola vez apenas llega el primer fix real
    // del GPS (antes de eso el mapa arranca en el punto por defecto).
    if (!_cameraCentered && currentPosition != null && _mapController != null) {
      _cameraCentered = true;
      // "animateCamera" mueve la cámara del mapa con una transición
      // suave (en vez de saltar de golpe) hacia la nueva coordenada.
      _mapController!.animateCamera(CameraUpdate.newLatLng(initialTarget));
    }

    return Scaffold(
      appBar: AppBar(
        // Muestra el nombre del círculo activo, o "LifeTrack" si todavía
        // no hay ninguno seleccionado.
        title: Text(circleProvider.activeCircle?.name ?? 'LifeTrack'),
        // "actions" son los botones que aparecen a la derecha de la barra
        // superior.
        actions: [
          IconButton(
            icon: Icon(adaptiveIcon(
              material: Icons.groups_outlined,
              cupertino: CupertinoIcons.person_3,
            )),
            tooltip: 'Círculos', // texto que aparece al mantener
                                  // presionado el botón (accesibilidad).
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CirclesScreen()),
            ),
          ),
          IconButton(
            icon: Icon(adaptiveIcon(
              material: Icons.account_circle_outlined,
              cupertino: CupertinoIcons.person_crop_circle,
            )),
            tooltip: 'Perfil',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
          ),
        ],
      ),
      // El cuerpo principal de la pantalla es directamente el widget del
      // mapa de Google.
      body: GoogleMap(
        initialCameraPosition: CameraPosition(
          target: initialTarget,
          zoom: 14, // nivel de acercamiento inicial (números más altos =
                     // más cerca).
        ),
        // Se ejecuta una vez que el mapa nativo terminó de crearse;
        // guarda su controlador para poder manipularlo después (por
        // ejemplo, para animar la cámara más arriba).
        onMapCreated: (controller) => _mapController = controller,
        markers: _buildMarkers(
          circleProvider,
          placesProvider,
          snapshotProvider,
        ),
        myLocationEnabled: true, // muestra el puntito azul nativo de "mi
                                  // ubicación" de Google Maps.
        myLocationButtonEnabled: true, // muestra el botón nativo que
                                        // centra el mapa en esa ubicación.
      ),
      // Botón flotante circular (FAB) para ir a la galería de
      // instantáneas / tomar una nueva.
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SnapshotsScreen()),
        ),
        tooltip: 'Instantáneas',
        child: Icon(adaptiveIcon(
          material: Icons.camera_alt_outlined,
          cupertino: CupertinoIcons.camera,
        )),
      ),
      // Del lado izquierdo: a la derecha choca con los controles
      // nativos de zoom (+/-) y el botón de "mi ubicación" de Google Maps.
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      // Barra de navegación inferior con dos pestañas.
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) {
          // "setState(...)" avisa a Flutter que un dato interno de este
          // State cambió (_selectedTab), para que vuelva a ejecutar
          // build() y se refleje visualmente cuál pestaña quedó
          // seleccionada.
          setState(() => _selectedTab = index);
          if (index == 1) {
            // La pestaña "Lugares" no reemplaza el contenido de esta
            // misma pantalla (el mapa sigue siendo la pantalla base):
            // simplemente abre PlacesScreen encima, como cualquier otra
            // navegación.
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PlacesScreen()),
            );
          }
        },
        destinations: [
          NavigationDestination(
            icon: Icon(adaptiveIcon(
                material: Icons.map_outlined, cupertino: CupertinoIcons.map)),
            label: 'Mapa',
          ),
          NavigationDestination(
            icon: Icon(adaptiveIcon(
                material: Icons.place_outlined,
                cupertino: CupertinoIcons.location)),
            label: 'Lugares',
          ),
        ],
      ),
    );
  }

  // Se ejecuta cuando esta pantalla se destruye por completo (lo cual,
  // en la práctica, casi nunca pasa mientras la sesión sigue iniciada,
  // ya que MapScreen es la pantalla base de toda la app logueada).
  @override
  void dispose() {
    // Detiene el rastreo de ubicación (cancela streams/timers/servicio en
    // segundo plano) para no dejarlo corriendo sin sentido.
    context.read<LocationProvider>().stopTracking();
    // MapScreen solo se destruye cuando AuthGate deja de mostrarla — es
    // decir, al cerrar sesión. CircleProvider/PlacesProvider/
    // SnapshotProvider viven durante toda la vida de la app (se crean
    // una sola vez en el MultiProvider de app.dart), así que sin este
    // paso seguirían mostrando los círculos/lugares/instantáneas de la
    // cuenta que acaba de cerrar sesión si alguien inicia sesión con una
    // cuenta distinta a continuación, sin reiniciar la app por completo.
    context.read<CircleProvider>().clear();
    context.read<PlacesProvider>().clear();
    context.read<SnapshotProvider>().clear();
    super.dispose();
  }
}
