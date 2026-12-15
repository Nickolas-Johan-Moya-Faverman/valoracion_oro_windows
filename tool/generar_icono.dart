import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  // Ajusta esta ruta si tu logo original tiene otro nombre.
  final entrada = File('assets/app_icon1.png');
  final salida = File('assets/app_icon_redondeado.png');

  final bytes = entrada.readAsBytesSync();
  final original = img.decodeImage(bytes)!;

  const int lado = 1024;
  final cuadrado = img.copyResize(original, width: lado, height: lado);

  // Radio de las esquinas: ajusta este porcentaje a tu gusto.
  // 0.0 = cuadrado perfecto, 0.5 = círculo. 0.18-0.22 es un buen
  // "cuadrado con bordes redondeados" tipo ícono moderno (iOS/Android).
  final double radioEsquina = lado * 0.20;

  final resultado = img.Image(width: lado, height: lado, numChannels: 4);
  img.fill(resultado, color: img.ColorRgba8(0, 0, 0, 0));

  bool dentroDeRectanguloRedondeado(double x, double y) {
    // Distancia mínima a cada borde.
    final double dentroX = x < radioEsquina
        ? radioEsquina - x
        : (x > lado - radioEsquina ? x - (lado - radioEsquina) : 0);
    final double dentroY = y < radioEsquina
        ? radioEsquina - y
        : (y > lado - radioEsquina ? y - (lado - radioEsquina) : 0);

    if (dentroX == 0 || dentroY == 0) {
      // Está en la franja recta de algún lado: siempre dentro.
      return true;
    }

    // Está en una esquina: se prueba contra el círculo de esa esquina.
    final distancia = (dentroX * dentroX + dentroY * dentroY);
    return distancia <= radioEsquina * radioEsquina;
  }

  for (int y = 0; y < lado; y++) {
    for (int x = 0; x < lado; x++) {
      if (dentroDeRectanguloRedondeado(x.toDouble(), y.toDouble())) {
        final pixel = cuadrado.getPixel(x, y);
        resultado.setPixel(x, y, pixel);
      }
      // Fuera de la forma queda transparente (alpha = 0).
    }
  }

  salida.writeAsBytesSync(img.encodePng(resultado));
  print('Listo: ${salida.path}');
}
