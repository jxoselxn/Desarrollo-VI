import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/platform/adaptive.dart';
import '../../providers/auth_provider.dart';

// Mismo patrón StatefulWidget + State explicado en login_screen.dart:
// esta pantalla necesita guardar el texto de tres campos propios (nombre,
// correo, contraseña), así que no puede ser un simple StatelessWidget.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  Future<void> _handleRegister() async {
    // Valida los tres campos según sus reglas "validator" antes de seguir.
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final success = await auth.register(
      _nameController.text.trim(),
      _emailController.text.trim(),
      _passwordController.text,
    );
    if (success && mounted) {
      // "Navigator.of(context).pop()" cierra esta pantalla y vuelve a la
      // anterior (LoginScreen, desde donde se llegó aquí) — como el
      // registro ya dejó al usuario con sesión iniciada (ver
      // AuthProvider.register), al volver atrás AuthGate en app.dart
      // detecta automáticamente que ya hay sesión y muestra el mapa en
      // vez de mostrar el login de nuevo.
      Navigator.of(context).pop();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? 'Error al registrarse')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      // A diferencia de LoginScreen, aquí sí hay una barra superior
      // (AppBar) con título "Crear cuenta" y, automáticamente, una
      // flecha de "volver" (Flutter la agrega sola porque esta pantalla
      // fue abierta con Navigator.push, así que sabe que hay una pantalla
      // anterior a la que volver).
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: SafeArea(
        child: Padding(
          // "EdgeInsets.all(24)" pone el mismo margen (24) en los cuatro
          // lados, a diferencia de LoginScreen que solo usaba márgenes
          // horizontales.
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Nombre completo'),
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Campo requerido' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Correo electrónico'),
                  validator: (v) =>
                      (v == null || !v.contains('@')) ? 'Correo inválido' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Contraseña'),
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Mínimo 6 caracteres'
                      : null,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: auth.isLoading ? null : _handleRegister,
                  child: auth.isLoading
                      ? const AdaptiveLoadingIndicator(color: Colors.white)
                      : const Text('Registrarme'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
