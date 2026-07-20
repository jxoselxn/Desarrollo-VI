import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/platform/adaptive.dart';
import '../../models/comment_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/firestore_service.dart';

/// Sección de comentarios públicos, reutilizada tanto en el detalle
/// de una instantánea como en el de un lugar: lista de comentarios
/// (cada quien puede borrar los propios) + campo para escribir uno
/// nuevo. Es la "conversación" del círculo alrededor de ese contenido.
// Este widget se "inserta" dentro de otras pantallas (PlaceDetailScreen,
// el bottom sheet de instantáneas) en vez de ser una pantalla completa
// por sí mismo — un ejemplo de reutilizar UI común entre distintos
// lugares de la app en vez de copiar y pegar el mismo código dos veces.
class CommentsSection extends StatefulWidget {
  final String targetId; // id de la instantánea o el lugar que se está
                          // comentando.
  final String targetType; // 'snapshot' | 'place', solo metadata

  const CommentsSection(
      {super.key, required this.targetId, required this.targetType});

  @override
  State<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<CommentsSection> {
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _controller = TextEditingController();
  bool _sending = false; // true mientras se está publicando un comentario.
  // Se crea una sola vez (no en cada build()): si no, cada rebuild
  // (ej. al escribir en el campo de texto) abría una suscripción
  // nueva a Firestore, lo que hacía parpadear la lista de comentarios
  // entre "cargando"/error viejo y el resultado real.
  //
  // "late final" = se asigna una sola vez, pero no en el mismo instante en
  // que se declara la variable (Dart permite que la expresión de la
  // derecha se calcule la primera vez que se USA esta variable, en vez de
  // al crear el objeto) — en la práctica, aquí se comporta como si se
  // hubiera puesto en initState(), pero con una sintaxis más corta. Este
  // es justamente el fix del bug de "parpadeo" documentado en el informe
  // técnico: antes, este stream se creaba de nuevo dentro de build(), lo
  // que abría una suscripción nueva a Firestore cada vez que el usuario
  // tecleaba algo.
  late final Stream<List<CommentModel>> _commentsStream =
      _firestoreService.watchComments(widget.targetId);

  // Publica un comentario nuevo.
  Future<void> _send() async {
    final text = _controller.text.trim();
    final user = context.read<AuthProvider>().currentUser;
    if (text.isEmpty || user == null) return;

    setState(() => _sending = true);
    try {
      final comment = CommentModel(
        id: _firestoreService.newId('comments'),
        targetType: widget.targetType,
        targetId: widget.targetId,
        userId: user.uid,
        userName: user.name,
        text: text,
        createdAt: DateTime.now(),
      );
      await _firestoreService.createComment(comment);
      _controller.clear(); // vacía el campo de texto tras publicar con
                            // éxito.
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo publicar el comentario: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // "dispose()" en un StatefulWidget se ejecuta cuando ese widget se
  // elimina definitivamente del árbol (por ejemplo, al cerrar la
  // pantalla que lo contiene). Los TextEditingController deben
  // "liberarse" manualmente aquí — si no se hace, quedan ocupando memoria
  // sin necesidad incluso después de que la pantalla ya no existe.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = context.watch<AuthProvider>().currentUser?.uid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Comentarios', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        // "StreamBuilder" conecta el stream de comentarios (creado una
        // sola vez arriba) con la interfaz: se reconstruye automáticamente
        // cada vez que Firestore manda una lista nueva (alguien comentó, o
        // se borró un comentario, en cualquier dispositivo del círculo).
        StreamBuilder<List<CommentModel>>(
          stream: _commentsStream,
          builder: (context, snapshot) {
            // Si el stream falló (por ejemplo, falta el índice compuesto
            // targetId+createdAt en Firestore), se muestra el error en
            // rojo en vez de dejarlo como una excepción invisible.
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No se pudieron cargar los comentarios: ${snapshot.error}',
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              );
            }
            // Mientras todavía no llegó el primer valor del stream, se
            // muestra un indicador de carga.
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: AdaptiveLoadingIndicator()),
              );
            }
            final comments = snapshot.data!;
            if (comments.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Sé el primero en comentar.',
                    style: TextStyle(color: Colors.grey)),
              );
            }
            // Convierte la lista de CommentModel en una lista de
            // widgets ListTile, una fila por comentario.
            return Column(
              children: comments.map((c) {
                final isOwn = c.userId == currentUid;
                return ListTile(
                  contentPadding: EdgeInsets.zero, // sin el margen interno
                                                    // por defecto de
                                                    // ListTile, para que
                                                    // se vea más compacto
                                                    // dentro de esta
                                                    // sección.
                  dense: true, // versión más compacta/baja de ListTile.
                  title: Text(c.userName,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(c.text),
                  // Si el comentario es propio, se muestra un botón de
                  // borrar a la derecha; si es de otra persona, se
                  // muestra la fecha en su lugar (no se puede borrar el
                  // comentario ajeno, ni la interfaz ni las reglas de
                  // Firestore lo permiten).
                  trailing: isOwn
                      ? IconButton(
                          icon: Icon(
                            adaptiveIcon(
                                material: Icons.delete_outline,
                                cupertino: CupertinoIcons.delete),
                            size: 18,
                          ),
                          onPressed: () =>
                              _firestoreService.deleteComment(c.id),
                        )
                      : Text(
                          DateFormat('dd/MM HH:mm').format(c.createdAt),
                          style:
                              const TextStyle(color: Colors.grey, fontSize: 11),
                        ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 4),
        // Fila con el campo de texto para escribir un comentario nuevo y
        // el botón de enviar.
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                decoration:
                    const InputDecoration(hintText: 'Escribe un comentario…'),
                // Cambia la tecla de "enter" del teclado en pantalla para
                // que diga/actúe como "enviar" en vez de "salto de línea".
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(), // se dispara al presionar esa
                                              // tecla de enviar.
              ),
            ),
            IconButton(
              icon: _sending
                  ? const AdaptiveLoadingIndicator(size: 18)
                  : Icon(adaptiveIcon(
                      material: Icons.send_outlined,
                      cupertino: CupertinoIcons.paperplane,
                    )),
              onPressed: _sending ? null : _send,
            ),
          ],
        ),
      ],
    );
  }
}
