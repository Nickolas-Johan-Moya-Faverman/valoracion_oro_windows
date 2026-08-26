import 'package:flutter/material.dart';

import 'main.dart' show ValoracionOroApp;

/// Entrada para Android/iOS. Compilar con:
/// flutter build apk -t lib/main_mobile.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ValoracionOroApp(mobile: true));
}
