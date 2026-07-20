# LifeTrack — Proyecto académico (inspirado en Life360)

Plataforma móvil en Flutter + Firebase para seguimiento de ubicación en
tiempo real, círculos sociales, lugares importantes (geofencing) e
instantáneas georreferenciadas (Cloudinary).

UI adaptativa: Cupertino en iOS, Material en Android.
Plataformas objetivo: **Android** y **iOS**. No se usa ni se prueba en
web/Chrome/Windows local (salvo pruebas puntuales de flujo sin mapa).

## 1. Qué se arregló en esta versión y por qué

La v1.0 tenía una base de código sólida (arquitectura por capas) pero
varias funciones no llegaban a funcionar de punta a punta. Esto es lo
que se encontró y se corrigió:

| Síntoma reportado | Causa raíz | Solución |
|---|---|---|
| Había que tocar la pantalla para que se actualizara la ubicación | `LocationProvider` solo escuchaba el stream de GPS con `distanceFilter: 15m` — si no te movías esa distancia, nunca llegaba un evento nuevo. Además el mapa arrancaba `startTracking(uid, [])` con una lista de lugares **vacía y congelada para siempre**, así que el geofencing nunca evaluaba nada real. | Se pide un fix inmediato de posición al iniciar el tracking, se bajó el `distanceFilter` a 8m y se agregó un `Timer` de respaldo cada 12s que refresca la posición aunque el usuario esté quieto. Los lugares ahora se actualizan en caliente vía `LocationProvider.updatePlaces()`, conectado a `PlacesProvider`. |
| No se veía la ubicación propia ni la de otros miembros en el mapa | `CircleProvider.loadCircles` auto-seleccionaba el primer círculo (`_activeCircle ??= circles.first`) pero **nunca llamaba a `_watchMembers`** — solo lo hacía `setActiveCircle`, que solo se dispara si tocas manualmente un círculo en la lista. Además `circleIds` del usuario se leía **una sola vez** al iniciar sesión (`getUser`), así que crear o unirte a un círculo nuevo no se reflejaba sin cerrar sesión y volver a entrar. | `AuthProvider` ahora escucha el documento del usuario en vivo (`FirestoreService.watchUser`), y `CircleProvider.loadCircles` se re-suscribe solo cuando cambian los `circleIds` y sí observa miembros del círculo activo automáticamente. |
| Las instantáneas subían pero solo las veía quien las publicaba | Consecuencia directa del bug anterior: si el círculo "activo" de cada persona no terminaba de sincronizarse en tiempo real, cada quien podía estar mirando datos de un círculo distinto (o ninguno) sin darse cuenta. | Mismo fix de arriba — con el círculo activo sincronizado en tiempo real entre todos los miembros, `SnapshotProvider`/`PlacesProvider` cargan el `circleId` correcto para todos. |
| No se podían crear lugares como "casa de X compañero" | El diálogo de "Agregar lugar" **siempre** usaba tu posición GPS actual como coordenada — no había forma de fijar un punto donde no estabas parado. | Nueva pantalla `LocationPickerScreen` (mapa de pantalla completa, tocas o arrastras el pin a cualquier punto). |
| El diálogo de "Agregar lugar" pedía un tipo (hogar/trabajo/universidad/otro) | No era un requisito real, solo una categoría fija en el modelo. | Se quitó `PlaceType` del modelo y de la UI: ahora solo se pide **nombre** y radio de geocerca. |
| "Guardar" en el diálogo de lugar no hacía nada si no tenías círculo activo | El botón hacía un `return` silencioso sin avisar nada al usuario. | Ahora muestra un `SnackBar` explicando qué falta (nombre vacío o sin círculo activo) y también reporta errores de Firestore si el guardado falla. |
| No se podían guardar instantáneas | Subían a Firebase Storage, que ahora exige activar el plan Blaze (con tarjeta) en proyectos nuevos. | Se migró la subida de imágenes a **Cloudinary** (plan gratuito, sin tarjeta, subida "unsigned" sin backend propio). Ver sección 3. |
| iOS no compilaba/crasheaba con permisos | Faltaban las claves `NSLocationWhenInUseUsageDescription`, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` en `Info.plist`, y faltaba `GMSServices.provideAPIKey(...)` en `AppDelegate.swift` para que Google Maps renderizara. | Se agregaron ambas cosas, con una API key real de "Maps SDK for iOS" ya configurada (sección 4). |
| Sin reglas de seguridad versionadas | No existía `firestore.rules` en el repo. | Se agregó `firestore.rules` con acceso autenticado y escritura acotada al dueño de cada recurso (ver sección 5 para desplegarlas). |
| No se podían eliminar instantáneas | No existía la función. | `SnapshotProvider.deleteSnapshot` + botón "Eliminar" en el detalle (mapa y galería), visible solo para el dueño. |
| La ubicación solo se actualizaba con la app abierta | Sin servicio en primer plano, Android pausa el GPS a los pocos minutos de minimizar la app. | Se agregó `flutter_foreground_task`: notificación persistente + permiso "Siempre" mientras la app sigue en segundo plano (no forzada a cerrar). Ver sección 6. |
| El perfil no se podía editar | No existía la función. | `ProfileScreen` ahora permite cambiar nombre, tomar/elegir foto de perfil (sube a Cloudinary) o eliminarla. |
| Los miembros se veían con un pin genérico | No existía la función pedida. | La foto de perfil se recorta en círculo y se usa como ícono del marcador en el mapa (`MarkerIconService`), con el pin verde por defecto mientras no hay foto o mientras se genera. |

### Nota sobre el alcance: dispositivos de rastreo

La v1.0 incluía una función de "dispositivos GPS externos" (mochilas,
autos, etc. con un GPS vinculado). Se decidió **sacarla del alcance de
esta entrega**: al no existir hardware real detrás, simularla bien
(ubicación independiente del teléfono, tipo AirTag/Bluetooth) agregaba
complejidad y confusión sin aportar al núcleo de la app (seguimiento
de personas + lugares + instantáneas). El código de esa función
(`DeviceProvider`, `DeviceModel`, `DevicesScreen`, colección `devices`
en Firestore) fue eliminado por completo. Si se retoma en el futuro,
lo más fiel a como funcionan los trackers reales sería: GPS+SIM propio
(reporta su ubicación real e independiente) o Bluetooth tipo AirTag
(la ubicación la reporta el teléfono de un tercero que pasa cerca, no
el tuyo) — ninguno de los dos es simulable de forma honesta sin
hardware o una red de dispositivos externos.

## 2. Arquitectura general

```
lib/
├── main.dart                        # Punto de entrada, inicializa Firebase
├── app.dart                         # MultiProvider + enrutamiento raíz (AuthGate)
├── firebase_options.dart            # Generado por flutterfire configure
├── core/
│   ├── theme/app_theme.dart         # Tema visual centralizado (Material 3)
│   ├── config/cloudinary_config.dart# Credenciales de Cloudinary
│   └── platform/adaptive.dart       # Widgets Cupertino (iOS) / Material (Android)
├── models/
│   ├── user_model.dart
│   ├── circle_model.dart            # "círculo social"
│   ├── place_model.dart             # lugar importante + geofencing (sin tipo)
│   └── snapshot_model.dart          # instantánea (foto + ubicación)
├── services/
│   ├── auth_service.dart            # Firebase Auth
│   ├── firestore_service.dart       # CRUD de todas las colecciones
│   ├── location_service.dart        # GPS (geolocator)
│   ├── geofence_service.dart        # Lógica de llegada/salida
│   ├── camera_service.dart          # Cámara + subida a Cloudinary
│   ├── background_location_service.dart # Servicio en primer plano (Android)
│   └── marker_icon_service.dart     # Foto de perfil → ícono circular de marcador
├── providers/
│   ├── auth_provider.dart           # sesión + doc del usuario en vivo
│   ├── location_provider.dart       # tracking en tiempo real + geofencing
│   ├── circle_provider.dart         # círculos y miembros del activo, en vivo
│   ├── places_provider.dart         # lugares del círculo activo, en vivo
│   └── snapshot_provider.dart
└── screens/
    ├── auth/                        # login, registro
    ├── map/                         # mapa principal (Google Maps)
    ├── circles/                     # crear/unirse a círculos
    ├── places/                      # lugares importantes
    ├── snapshots/                   # captura y galería de instantáneas
    ├── shared/location_picker_screen.dart  # elegir un punto en el mapa
    └── profile/                     # perfil de usuario
```

## 3. Configurar Cloudinary (gratis, sin tarjeta)

1. Crea una cuenta en <https://cloudinary.com/users/register/free>.
2. En el **Dashboard** copia tu **Cloud name**.
3. Ve a **Settings → Upload → Upload presets → Add upload preset**:
   pon **Signing Mode = Unsigned**, guarda y copia el nombre del preset.
4. Edita `lib/core/config/cloudinary_config.dart` y reemplaza `cloudName`
   y `uploadPreset` por tus valores reales.

Ya está configurado en este repo (`cloudName: bte2wquu`,
`uploadPreset: lifetrack`). El API key/secret de Cloudinary **no** se
usa en la app — solo el `cloudName` (público) y el `uploadPreset`
"unsigned", justamente para no exponer credenciales sensibles en un
cliente móvil compilado.

## 4. Configurar Google Maps

- **Android**: ya está configurado en `android/app/src/main/AndroidManifest.xml`
  con una API key funcional, restringida a esa app y a "Maps SDK for Android".
- **iOS**: `ios/Runner/AppDelegate.swift` ya tiene una key real de
  **"Maps SDK for iOS"** (Google Cloud Console, proyecto
  `proyecto-semestral-c024b`), restringida al Bundle ID
  `com.example.semestralProyecto` y a esa sola API. La compilación
  final de iOS (Xcode, `pod install`, firma) debe hacerse en macOS —
  no es posible desde este entorno Windows.

## 5. Desplegar las reglas de Firestore

El archivo `firestore.rules` ya está en el repo y referenciado desde
`firebase.json`. Para publicarlo al proyecto real (**esto lo debes
ejecutar tú**, modifica el proyecto de Firebase en producción):

```bash
firebase login                              # requiere Firebase CLI instalado
firebase deploy --only firestore:rules
```

Nivel de seguridad actual: cualquier usuario autenticado puede leer
(necesario para ver ubicaciones de los demás miembros del círculo en
el mapa), pero solo el dueño de cada documento (`createdBy`/`userId`)
puede editarlo o borrarlo. Mejora pendiente: validar membresía real de
círculo con `get()` en vez de solo "estar autenticado" — ver
comentarios en el propio archivo `firestore.rules`.

## 6. Ubicación en segundo plano

Al iniciar el rastreo, la app pide permiso de ubicación "Siempre" (no
solo "mientras se usa") y arranca un servicio en primer plano de
Android (`flutter_foreground_task`) que muestra una notificación
persistente ("LifeTrack está activo"). Esto es lo que permite que la
posición se siga actualizando aunque minimices la app — es un
requisito de Android, no se puede tener rastreo en segundo plano sin
esa notificación visible.

Alcance real de esto (para no prometer de más):

- **Funciona** con la app minimizada/en segundo plano, mientras el
  proceso siga vivo.
- **No sobrevive** a que el usuario deslice la app para cerrarla del
  todo, ni a un reinicio del teléfono (`autoRunOnBoot` está
  deliberadamente desactivado).
- **Samsung y otros fabricantes** tienen su propia capa de ahorro de
  batería (ej. "Poner la app en reposo") que puede matar el servicio
  igual, aunque Android en teoría lo proteja. Si el rastreo se corta
  solo, revisa Ajustes → Batería → LifeTrack → que no esté restringida
  ni en la lista de apps "dormidas"/optimizadas.
- **iOS**: el mismo plugin es mucho más limitado ahí (se ejecuta ~30s
  cada ~15 min, y se destruye si se fuerza el cierre de la app), así
  que en este proyecto solo se activa en Android.

## 7. Cómo ejecutar el proyecto

```bash
flutter pub get
flutter run   # con un emulador/dispositivo Android conectado
```

Todo lo necesario ya está configurado en el código (permisos de
Android/iOS, Cloudinary, Maps Android/iOS). Lo único pendiente de que
ejecutes tú es desplegar `firestore.rules` (sección 5), porque toca el
proyecto de Firebase en producción.

## 8. Flujo funcional principal

1. El usuario se registra/inicia sesión (`AuthProvider` + `AuthService`,
   con el documento del usuario observado en vivo).
2. Se cargan sus círculos sociales (`CircleProvider`) en tiempo real; si
   no tiene, puede crear uno o unirse con un código de invitación — en
   cuanto lo hace, se vuelve su círculo activo automáticamente para él
   y sigue viendo el mismo círculo el resto de los miembros.
3. `LocationProvider` inicia el rastreo GPS en tiempo real (fix
   inmediato + stream + respaldo por tiempo cada 12s, protegido por el
   servicio en primer plano de la sección 6), actualiza la posición en
   Firestore y evalúa las geocercas de los lugares del círculo activo
   (`GeofenceService`), que `PlacesProvider` mantiene siempre actualizados.
4. El mapa principal (`MapScreen`) dibuja en tiempo real los
   marcadores de miembros del círculo (su foto de perfil recortada en
   círculo, o un pin verde si no tienen), lugares importantes (azul) e
   instantáneas (violeta).
5. Para agregar un lugar, el usuario elige cualquier punto del mapa
   (`LocationPickerScreen`) — no necesita estar parado ahí — y le pone
   nombre y radio de geocerca.
6. El usuario puede capturar una instantánea (`CameraService` +
   `SnapshotProvider`): se toma la foto, se obtiene la ubicación
   actual, se sube la imagen a Cloudinary y se guarda el documento en
   Firestore, visible para todo el círculo. El dueño puede borrarla
   después desde el mapa o la galería.
7. Desde `ProfileScreen` el usuario edita su nombre y su foto de perfil
   (tomar, elegir de galería o eliminar) — esa misma foto es la que se
   usa como ícono de su marcador en el mapa.

## 9. Limitaciones conocidas

- **iOS**: todo el código y la configuración están listos, pero la
  compilación final (Xcode, CocoaPods, firma de la app) requiere
  macOS, no disponible en este entorno de desarrollo (Windows).
- **Reglas de Firestore simplificadas**: cualquier usuario autenticado
  puede leer lugares/instantáneas/perfiles de cualquier círculo (no
  solo del suyo). Suficiente para una entrega académica; para producción
  habría que validar membresía real de círculo en las reglas.
- **Fotos borradas quedan en Cloudinary**: al eliminar una instantánea
  o cambiar/quitar la foto de perfil, solo se borra la referencia en
  Firestore — el archivo en Cloudinary no se borra, porque eso requiere
  una subida "firmada" con el API secret, que deliberadamente no está
  en la app (ver sección 3). Con el uso normal de un proyecto
  académico no se acerca al límite gratuito de Cloudinary.
- **Ubicación en segundo plano**: ver limitaciones específicas en la
  sección 6 (no sobrevive a cierre forzado/reinicio, fabricantes como
  Samsung pueden matarla igual si no excluyes la app de ahorro de batería).
- **Web/Windows/Linux**: las carpetas quedan generadas por Flutter por
  defecto pero no se prueban ni se mantienen — el alcance del proyecto
  es Android/iOS.

## 10. Próximos pasos sugeridos

- Reglas de Firestore que validen membresía real de círculo (`get()`).
- Notificaciones push cuando un miembro llega/sale de un lugar.
- Historial de recorrido (polyline) en el mapa.
- Pruebas unitarias de `GeofenceService` (es la lógica más fácil de
  testear de forma aislada, sin dependencias de Firebase).
