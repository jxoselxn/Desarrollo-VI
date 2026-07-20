import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/platform/adaptive.dart';
import '../../services/location_service.dart';

/// Pantalla para elegir un punto en el mapa: toca (o arrastra) el pin
/// para fijar la ubicación y confirma. La usa [PlacesScreen] para
/// crear un lugar en cualquier sitio, no solo donde estás parado.
/// Devuelve el [LatLng] elegido o `null` si se cancela.
// Esta es la pantalla que resolvió el bug original de "solo se pueden
// crear lugares en la ubicación actual": en vez de tomar el GPS
// directamente, deja al usuario tocar o arrastrar un pin a cualquier
// punto del mapa.
class LocationPickerScreen extends StatefulWidget {
  final String title; // texto de la barra superior (personalizable según
                       // quién la use).
  final LatLng? initialPosition; // punto donde arranca el pin, si se
                                  // conoce de antemano (por ejemplo, la
                                  // posición GPS actual).

  const LocationPickerScreen({
    super.key,
    required this.title,
    this.initialPosition,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final LocationService _locationService = LocationService();
  GoogleMapController? _mapController;
  LatLng? _picked; // el punto actualmente elegido (null hasta que se
                    // toque el mapa o se use la ubicación actual).
  bool _locating = false; // true mientras se está pidiendo la ubicación
                           // GPS actual.

  // "static const" = una constante compartida por la clase, calculada una
  // sola vez en todo el programa (no en cada instancia). Punto de
  // respaldo si no hay ninguna posición inicial disponible.
  static const LatLng _fallbackTarget = LatLng(8.4333, -82.4333); // David, Chiriquí

  @override
  void initState() {
    super.initState();
    _picked = widget.initialPosition;
    // Si no se recibió ninguna posición inicial, se intenta obtener la
    // ubicación GPS actual automáticamente apenas se abre la pantalla
    // (sin mover la cámara todavía, "moveCamera: false", porque el mapa
    // ni siquiera terminó de crearse en este punto).
    if (_picked == null) {
      _useCurrentLocation(moveCamera: false);
    }
  }

  // Obtiene la posición GPS actual y la fija como el punto elegido
  // (además de, opcionalmente, mover la cámara del mapa hacia allá).
  Future<void> _useCurrentLocation({bool moveCamera = true}) async {
    setState(() => _locating = true);
    try {
      final granted = await _locationService.ensurePermission();
      if (!granted) return;
      final position = await _locationService.getCurrentPosition();
      final target = LatLng(position.latitude, position.longitude);
      setState(() => _picked = target);
      if (moveCamera) {
        _mapController?.animateCamera(CameraUpdate.newLatLng(target));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo obtener tu ubicación actual.')),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  // Alto reservado para el panel de botones de abajo (tarjeta de
  // instrucciones opcional + fila de botones + márgenes) — se usa tanto
  // para levantar el panel sobre la barra de gestos del teléfono como
  // para empujar hacia arriba los controles nativos (+/-) de Google Maps,
  // así ninguno de los dos queda tapado por el otro.
  static const double _panelReservedHeight = 130;

  @override
  Widget build(BuildContext context) {
    final initialTarget = widget.initialPosition ?? _fallbackTarget;
    // Alto de la barra de navegación/gestos del sistema (0 en teléfonos
    // con botones físicos, varios píxeles en los que usan gestos) — se
    // suma al margen del panel para que nunca quede tapado por ella.
    final bottomSafeInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      // Stack: el mapa ocupa toda la pantalla de fondo, y encima (más
      // abajo en el código) se superpone un panel flotante con los
      // botones de acción.
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(target: initialTarget, zoom: 15),
            onMapCreated: (controller) => _mapController = controller,
            // "padding" no recorta el mapa: solo le dice a Google Maps
            // que reserve ese espacio y dibuje sus propios controles
            // (el +/- de zoom, la brújula) por fuera de esa franja — así
            // el zoom sube automáticamente por encima de nuestro panel
            // de botones en vez de quedar tapado por él.
            padding: EdgeInsets.only(
              bottom: _panelReservedHeight + bottomSafeInset,
            ),
            // Al tocar cualquier punto del mapa (que no sea un marcador
            // existente), se fija ese punto como el elegido — esto es lo
            // que permite "crear un lugar donde uno quiera", no solo
            // donde está parado.
            onTap: (latLng) => setState(() => _picked = latLng),
            // Si todavía no hay ningún punto elegido, no se dibuja
            // ningún marcador ("{}" es un Set vacío); si ya hay uno, se
            // dibuja un único marcador arrastrable en esa posición.
            markers: _picked == null
                ? {}
                : {
                    Marker(
                      markerId: const MarkerId('picked'),
                      position: _picked!,
                      draggable: true, // permite arrastrar el pin con el
                                        // dedo para ajustar la posición
                                        // exacta.
                      // Se actualiza el punto elegido cuando el usuario
                      // suelta el pin después de arrastrarlo.
                      onDragEnd: (latLng) => setState(() => _picked = latLng),
                    ),
                  },
            myLocationEnabled: true,
            // Se desactiva el botón nativo de "mi ubicación" de Google
            // Maps porque esta pantalla ya tiene su propio botón
            // "Mi ubicación" personalizado más abajo, con su propia
            // lógica (fijar el pin, no solo centrar la cámara).
            myLocationButtonEnabled: false,
          ),
          // Panel flotante anclado cerca del borde inferior, con 16px de
          // margen a cada lado. El margen inferior suma el alto de la
          // barra de gestos del teléfono (bottomSafeInset), para que los
          // botones nunca queden debajo de ella.
          Positioned(
            left: 16,
            right: 16,
            bottom: 16 + bottomSafeInset,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Mientras no se haya elegido ningún punto, se muestra
                // una tarjeta con instrucciones.
                if (_picked == null)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Toca el mapa para elegir el punto exacto.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    // "Expanded" dentro de una Row hace que ese hijo
                    // ocupe una porción del ancho disponible (aquí, cada
                    // botón toma la mitad del ancho, ya que hay dos
                    // Expanded en la misma Row).
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _locating ? null : () => _useCurrentLocation(),
                        icon: _locating
                            ? const AdaptiveLoadingIndicator(size: 16)
                            : Icon(adaptiveIcon(
                                material: Icons.my_location,
                                cupertino: CupertinoIcons.location_fill,
                              )),
                        label: const Text('Mi ubicación'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        // El botón "Confirmar" queda deshabilitado hasta
                        // que haya un punto elegido.
                        onPressed:
                            _picked == null ? null : () => Navigator.pop(context, _picked),
                        icon: Icon(adaptiveIcon(
                          material: Icons.check,
                          cupertino: CupertinoIcons.check_mark,
                        )),
                        label: const Text('Confirmar'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
