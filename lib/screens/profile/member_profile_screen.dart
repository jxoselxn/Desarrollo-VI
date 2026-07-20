import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/user_model.dart';

/// Vista de solo lectura del perfil de otro miembro del círculo
/// (nombre, foto y última vez que se le vio en el mapa). Para editar
/// el propio perfil se usa [ProfileScreen].
// A diferencia de ProfileScreen (el perfil PROPIO, editable), esta
// pantalla es de solo lectura: no tiene botones de editar nombre/foto, y
// no depende de ningún provider — recibe directamente el UserModel del
// otro miembro como dato fijo (no cambia mientras la pantalla está
// abierta, así que no hace falta observarlo en tiempo real).
class MemberProfileScreen extends StatelessWidget {
  final UserModel user;

  const MemberProfileScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(user.name)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            CircleAvatar(
              radius: 48,
              backgroundImage:
                  user.photoUrl != null ? CachedNetworkImageProvider(user.photoUrl!) : null,
              child: user.photoUrl == null
                  ? Text(
                      user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                      style: const TextStyle(fontSize: 32),
                    )
                  : null,
            ),
            const SizedBox(height: 16),
            Text(user.name, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            // Operador ternario: si el usuario tiene una fecha de última
            // ubicación registrada, se muestra formateada; si no (nunca
            // compartió su ubicación, por ejemplo porque nunca inició
            // sesión desde un dispositivo con GPS), se muestra un mensaje
            // explicativo en su lugar.
            Text(
              user.lastLocationUpdate != null
                  ? 'Última ubicación conocida: '
                      '${DateFormat('dd/MM/yyyy HH:mm').format(user.lastLocationUpdate!)}'
                  : 'Todavía no ha compartido su ubicación.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
