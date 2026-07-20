// Smoke test mínimo: no depende de Firebase (que no está inicializado
// en el entorno de pruebas), solo verifica que el tema de la app
// arranca correctamente.
import 'package:flutter_test/flutter_test.dart';
import 'package:life360_clone/core/theme/app_theme.dart';

void main() {
  test('AppTheme.light usa Material 3', () {
    expect(AppTheme.light.useMaterial3, isTrue);
  });
}
