import 'dart:math';
import 'dart:typed_data';
import 'dart:io';
import 'dart:convert';
import 'dart:ffi' hide Size;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:directprint/directprint.dart';
import 'package:window_manager/window_manager.dart';
import 'package:excel/excel.dart' hide Border, TextSpan;
import 'package:path_provider/path_provider.dart';

typedef _SetThreadExecutionStateNative = Uint32 Function(Uint32);
typedef _SetThreadExecutionStateDart = int Function(int);

class ImpedirSuspension {
  static const int esContinuous = 0x80000000;
  static const int esSystemRequired = 0x00000001;
  static const int esDisplayRequired = 0x00000002;

  static final _SetThreadExecutionStateDart _setThreadExecutionState =
      DynamicLibrary.open('kernel32.dll')
          .lookupFunction<_SetThreadExecutionStateNative,
              _SetThreadExecutionStateDart>('SetThreadExecutionState');

  static void mantenerPantallaEncendida() {
    _setThreadExecutionState(
      esContinuous | esSystemRequired | esDisplayRequired,
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();
  
  if (Platform.isWindows) {
    ImpedirSuspension.mantenerPantallaEncendida();
  }

  const WindowOptions windowOptions = WindowOptions(
    backgroundColor: Color(0xFF0D0A08),
    skipTaskbar: false,
    title: 'Valoración de Oro',
    titleBarStyle: TitleBarStyle.hidden,
  );

  windowManager.waitUntilReadyToShow(
    windowOptions,
    () async {
      // No usamos pantalla completa: al maximizar, Windows 11 mantiene visible
      // su barra de tareas.
      await windowManager.setFullScreen(false);
      await windowManager.maximize();
      await windowManager.show();
      await windowManager.focus();
    },
  );

  runApp(const ValoracionOroApp());
}

// ============================================================
// APLICACIÓN
// ============================================================

class ValoracionOroApp extends StatelessWidget {
  const ValoracionOroApp({
    super.key,
    this.mobile = false,
  });

  final bool mobile;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Valoración de Oro',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor:
            const Color(0xFF0D0A08),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD4AF37),
          brightness: Brightness.dark,
        ),
      ),
      builder: (context, child) {
        if (!mobile || child == null) {
          return child ?? const SizedBox.shrink();
        }
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(0.84),
          ),
          child: child,
        );
      },
      home: SplashPage(mobile: mobile),
    );
  }
}

// ============================================================
// SPLASH
// ============================================================

class SplashPage extends StatefulWidget {
  const SplashPage({
    super.key,
    this.mobile = false,
  });

  final bool mobile;

  @override
  State<SplashPage> createState() =>
      _SplashPageState();
}

class _SplashPageState
    extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    _controller.forward();

    Future.delayed(
      const Duration(seconds: 2),
      () {
        if (!mounted) return;

        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (
              context,
              animation,
              secondaryAnimation,
            ) {
              return PrincipalPage(mobile: widget.mobile);
            },
            transitionDuration:
                const Duration(milliseconds: 500),
            transitionsBuilder: (
              context,
              animation,
              secondaryAnimation,
              child,
            ) {
              return FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOut,
                ),
                child: child,
              );
            },
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (
            context,
            child,
          ) {
            return Opacity(
              opacity: Curves.easeInOut.transform(
                _controller.value,
              ),
              child: child,
            );
          },
          child: Image.asset(
             widget.mobile
                 ? 'assets/imagev1.png'
                 : (isPortrait ? 'assets/imagev1.png' : 'assets/imageh1.png'),
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// OPERACIÓN DE CUENTA
// ============================================================

class OperacionCuenta {
  final String tipo;
  final double peso;
  final double precio;
  final double importe;

  OperacionCuenta({
    required this.tipo,
    required this.peso,
    required this.precio,
    required this.importe,
  });
}

class OperacionCalculadora {
  final double valor;
  final String? operador;

  const OperacionCalculadora({
    required this.valor,
    this.operador,
  });
}

class _DatosParaGuardarExcelLeyes {
  final List<String> encabezados;
  final List<List<String>> filas;

  _DatosParaGuardarExcelLeyes(this.encabezados, this.filas);
}

List<List<String>> _decodificarLeyesExcelBytes(Uint8List bytes) {
  final excel = Excel.decodeBytes(bytes);
  final hoja =
      excel.tables['Leyes de Oro'] ?? excel.tables[excel.tables.keys.first];

  if (hoja == null || hoja.maxRows == 0) return [];

  return hoja.rows
      .map(
        (fila) =>
            fila.map((celda) => celda?.value?.toString() ?? '').toList(),
      )
      .toList();
}

Uint8List _codificarLeyesExcelBytes(_DatosParaGuardarExcelLeyes datos) {
  final excel = Excel.createExcel();
  const nombreHoja = 'Leyes de Oro';

  final hojaActual = excel.getDefaultSheet();
  if (hojaActual != null && hojaActual != nombreHoja) {
    excel.rename(hojaActual, nombreHoja);
  }
  final hoja = excel[nombreHoja];

  hoja.appendRow(datos.encabezados.map((e) => TextCellValue(e)).toList());
  for (final fila in datos.filas) {
    hoja.appendRow(fila.map((valor) => TextCellValue(valor)).toList());
  }

  final bytes = excel.save();
  return Uint8List.fromList(bytes ?? []);
}

class _EstadoCalculadora {
  final List<OperacionCalculadora> operaciones;
  final List<List<OperacionCalculadora>> pila;
  final List<String> tokens;
  final String entrada;

  _EstadoCalculadora({
    required this.operaciones,
    required this.pila,
    required this.tokens,
    required this.entrada,
  });
}

// ============================================================
// PRINCIPAL
// ============================================================

class PrincipalPage extends StatefulWidget {
  const PrincipalPage({
    super.key,
    this.mobile = false,
  });

  final bool mobile;

  @override
  State<PrincipalPage> createState() =>
      _PrincipalPageState();
}

/// Fuerza que cualquier punto tecleado se convierta en coma decimal, sin
/// importar qué tecla decimal muestre el teclado numérico del teléfono
/// (algunos Android muestran "." según el idioma/región del sistema).
/// También filtra cualquier caracter que no sea dígito o coma, y permite
/// solo una coma.
class FormateadorDecimalComa extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final textoConvertido = newValue.text.replaceAll('.', ',');

    final buffer = StringBuffer();
    bool comaVista = false;

    for (final caracter in textoConvertido.split('')) {
      if (caracter == ',') {
        if (comaVista) continue;
        comaVista = true;
        buffer.write(caracter);
      } else if (RegExp(r'[0-9]').hasMatch(caracter)) {
        buffer.write(caracter);
      }
      // Cualquier otro caracter (letras, símbolos) se descarta.
    }

    final resultado = buffer.toString();

    // Reubica el cursor al final del texto filtrado para evitar offsets
    // inválidos cuando se descartan caracteres.
    final cursorPos = resultado.length;

    return TextEditingValue(
      text: resultado,
      selection: TextSelection.collapsed(offset: cursorPos),
    );
  }
}

class _PrincipalPageState
    extends State<PrincipalPage> {

  static const MethodChannel _tecladoTactilWindows = MethodChannel(
    'valoracion_oro_windows/touch_keyboard',
  );

  // ==========================================================
  // IMPRESORA
  // ==========================================================

  static const String impresora =
      'EPSON TM-T20IIIL Receipt';

  final Directprint _directprint =
      Directprint();

  // ==========================================================
  // CONTROLADORES
  // ==========================================================

  final TextEditingController
      cotizacionController =
      TextEditingController();

  final TextEditingController
      tipoCambioController =
      TextEditingController();

  final TextEditingController
      pesoController =
      TextEditingController();

  final TextEditingController
      precioController =
      TextEditingController();

  // ==========================================================
  // CUENTA ACUMULATIVA
  // ==========================================================

  final List<OperacionCuenta> _operaciones = [];
  final ScrollController _operacionesController = ScrollController();

  // Modo pensado para registrar una cuenta como una calculadora de mesa.
  bool _modoCalculadora = false;
  
  // 0 = tabla de valoración, 1 = calculadora, 2 = registros (Excel).
  int _vistaIndex = 0;

  // Datos cargados del Excel para la pestaña de registros.
  List<String> _encabezadosRegistros = [];
  List<List<String>> _filasRegistros = [];
  bool _cargandoRegistros = false;
  int? _filaRegistroEditando;
  int? _columnaRegistroEditando;
  final TextEditingController _celdaRegistroController =
      TextEditingController();

  final TextEditingController _busquedaRegistroController =
      TextEditingController();
  int? _filaResaltadaRegistro;
  final ScrollController _scrollRegistrosVertical = ScrollController();
  int? _columnaOrdenRegistro;
  bool _ordenAscendenteRegistro = true;
  List<GlobalKey> _clavesFilasRegistro = [];

  void _regenerarClavesFilas() {
    _clavesFilasRegistro =
        List.generate(_filasRegistros.length, (_) => GlobalKey());
  }


  List<int> get _indicesFilasVisibles {
    final consulta = _busquedaRegistroController.text.trim().toLowerCase();
    if (consulta.isEmpty) {
      return List<int>.generate(_filasRegistros.length, (i) => i);
    }
    final resultado = <int>[];
    for (int i = 0; i < _filasRegistros.length; i++) {
      final lugar = _filasRegistros[i].isNotEmpty ? _filasRegistros[i][0] : '';
      if (lugar.toLowerCase().contains(consulta)) {
        resultado.add(i);
      }
    }
    return resultado;
  }

  // La última columna del Excel, sin texto de encabezado, trae "P" o "B"
  // por fila. Esa columna es solo para uso interno: nunca se muestra en la
  // interfaz, solo se usa para decidir el resaltado permanente.
  int get _indiceColumnaMarcador {
    if (_encabezadosRegistros.isEmpty) return -1;
    return _encabezadosRegistros.last.trim().isEmpty
        ? _encabezadosRegistros.length - 1
        : -1;
  }

  bool _esLugarEspecial(int fila) {
    final columnaMarcador = _indiceColumnaMarcador;
    if (columnaMarcador < 0) return false;
    if (fila < 0 || fila >= _filasRegistros.length) return false;
    final filaActual = _filasRegistros[fila];
    if (columnaMarcador >= filaActual.length) return false;
    return filaActual[columnaMarcador].trim().toUpperCase() == 'P';
  }

  Future<void> _desplazarHastaFilaRegistro(int indice) async {
    if (indice < 0 || indice >= _filasRegistros.length) return;

    for (int intento = 0; intento < 8; intento++) {
      final contexto = indice < _clavesFilasRegistro.length
          ? _clavesFilasRegistro[indice].currentContext
          : null;

      if (contexto != null) {
        await Scrollable.ensureVisible(
          contexto,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: 0.1,
        );
        return;
      }

      if (!mounted || !_scrollRegistrosVertical.hasClients) return;

      final total = _filasRegistros.length;
      final maxExtent = _scrollRegistrosVertical.position.maxScrollExtent;
      final estimado = total > 0 ? (indice / total) * maxExtent : 0.0;

      _scrollRegistrosVertical.jumpTo(estimado.clamp(0.0, maxExtent));

      // Espera a que el frame construya las filas cercanas a ese punto.
      await Future.delayed(const Duration(milliseconds: 60));
      if (!mounted) return;
    }
  }

  // Operación que se está construyendo actualmente.
  final List<OperacionCalculadora> _operacionesCalculadora = [];

  // Historial COMPLETO de lo que el usuario ha digitado.
  // Este historial SOLO se muestra/imprime.
  // JAMÁS se utiliza para calcular.
  final List<OperacionCalculadora> _historialCalculadora = [];

  String _entradaCalculadora = '';
  bool _resultadoCalculadoraConfirmado = false;

  // Último resultado confirmado con "=".
  double _resultadoAcumuladoCalculadora = 0;

  // true mientras el primer término de _operacionesCalculadora sea el
  // resultado del "=" anterior (puente), y no algo tecleado por el usuario.
  bool _bridgeEnOperaciones = false;


  // Pila de operaciones acumuladas antes de cada paréntesis abierto (soporta
  // paréntesis anidados). Al cerrar un paréntesis, su contenido se calcula
  // de inmediato y el resultado se agrega como un solo número al nivel de
  // afuera — por eso nunca llega un paréntesis "vivo" a _historialCalculadora
  // ni a la impresión.
  final List<List<OperacionCalculadora>> _pilaOperacionesCalculadora = [];

  // Tokens SOLO para mostrar la línea de historial (línea 1): números,
  // operadores y paréntesis, en el orden exacto en que se tecleraron. Nunca
  // se usa para calcular ni para imprimir.
  final List<String> _tokensVisuales = [];

  // Fotos del estado, tomadas justo antes de cada operador o paréntesis.
  // BORRAR usa la última foto para deshacer exactamente esa acción.
  final List<_EstadoCalculadora> _historialDeshacer = [];

  void _guardarEstadoParaDeshacer() {
    _historialDeshacer.add(
      _EstadoCalculadora(
        operaciones: List<OperacionCalculadora>.from(_operacionesCalculadora),
        pila: _pilaOperacionesCalculadora
            .map((lista) => List<OperacionCalculadora>.from(lista))
            .toList(),
        tokens: List<String>.from(_tokensVisuales),
        entrada: _entradaCalculadora,
      ),
    );
  }

  // Marca desde qué posición de _tokensVisuales empieza el tramo aún NO
  // confirmado con "=" (para la línea 2, que muestra ese tramo literal).
  int _inicioTokensSegmentoActual = 0;

  // Cuando se pulsa un operador justo después de "=", el resultado anterior
  // se usa como puente pero no queda como token propio; se guarda aquí para
  // mostrarlo al inicio de la línea 2.
  double? _bridgeValorMostrado;

  final ScrollController _historialCalculadoraController =
      ScrollController();
  
  // Controladores para desplazar horizontalmente las dos líneas de la
  // pantalla de la calculadora (historial y línea inferior), para que el
  // usuario pueda deslizar con el dedo cuando la operación es muy larga.
  final ScrollController _scrollExpresionCalculadora = ScrollController();
  final ScrollController _scrollLineaInferiorCalculadora = ScrollController();

  final FocusNode _focoCalculadora = FocusNode(
    debugLabel: 'calculadora_sin_entrada_de_texto',
  );

  // ==========================================================
  // CONTROLADOR PARA ADELANTO
  // ==========================================================

  final TextEditingController adelantoController =
      TextEditingController();

  // ==========================================================
  // TOTAL ACUMULADO
  // ==========================================================

  double get _saldoCuenta {
    double total = 0;

    for (final operacion in _operaciones) {
      if (operacion.tipo == 'COMPRA') {
        total += operacion.importe;
      } else if (operacion.tipo == 'ADELANTO') {
        total -= operacion.importe;
      }
    }

    return total;
  }

  List<OperacionCalculadora> get _lineasCalculadora {
    if (_entradaCalculadora.isEmpty) {
      return _operacionesCalculadora;
    }

    return [
      ..._operacionesCalculadora,
      OperacionCalculadora(
        valor: _numero(_entradaCalculadora),
      ),
    ];
  }

  double get _totalCalculadora {
    return _resumenCalculadora.total;
  }

  double get _resultadoCalculadoraActual {
    if (_resultadoCalculadoraConfirmado) {
      return _resultadoAcumuladoCalculadora;
    }
    if (_operacionesCalculadora.isEmpty && _entradaCalculadora.isEmpty) {
      return 0;
    }
    return _calcularOperacionActual(_lineasCalculadora);
  }

  double _calcularOperacionActual(List<OperacionCalculadora> lineas) {
    if (lineas.isEmpty) return 0;

    double total = lineas.first.valor;

    for (int i = 0; i < lineas.length - 1; i++) {
      final operador = lineas[i].operador ?? '+';
      final siguiente = lineas[i + 1].valor;

      switch (operador) {
        case '+':
          total += siguiente;
          break;
        case '-':
          total -= siguiente;
          break;
        case '*':
          total *= siguiente;
          break;
        case '/':
          if (siguiente != 0) total /= siguiente;
          break;
      }
    }

    return total;
  }

  
  ({double total, double compras, double adelantos})
      get _resumenCalculadora {

    final total = _resultadoCalculadoraActual;

    if (total >= 0) {
      return (
        total: total,
        compras: total,
        adelantos: 0,
      );
    }

    return (
      total: total,
      compras: 0,
      adelantos: total.abs(),
    );
  }

  // ==========================================================
  // VALORES APLICADOS
  // ==========================================================

  double _cotizacionAplicada = 0;
  double _tipoCambioAplicado = 0;

  // ==========================================================
  // ESTADO DE ACTUALIZACIÓN
  // ==========================================================

  bool _actualizando = false;
  bool _valoresActualizados = false;

  // La fila sobre la que está el cursor y la fila fijada con un clic.
  int? _leyConHover;
  int? _leySeleccionada;
  // Conserva la ley elegida para el recibo y el registro aunque el usuario
  // pase después a la calculadora (la selección visual se puede limpiar).
  double? _leyParaRegistro;
  final GlobalKey _filasTablaKey = GlobalKey();

  // Ajustes manuales hechos directamente en la tabla.
  final Map<int, double> _preciosBaseEditados = {};
  final Map<int, double> _pepasEditadas = {};
  final TextEditingController _celdaTablaController =
      TextEditingController();
  int? _filaEditando;
  String? _columnaEditando;

  // ==========================================================
  // CONFIGURACIÓN
  // ==========================================================

  static const double divisorOro =
      31.1035;

  final List<double> leyes =
      List.generate(
    40,
    (index) => (99 - index).toDouble(),
  );

  @override
  void initState() {
    super.initState();
  }

  // ==========================================================
  // DISPOSE
  // ==========================================================

  @override
  void dispose() {
    cotizacionController.dispose();
    tipoCambioController.dispose();
    pesoController.dispose();
    precioController.dispose();
    adelantoController.dispose();
    _celdaTablaController.dispose();
    _celdaRegistroController.dispose();
    _busquedaRegistroController.dispose();
    _scrollRegistrosVertical.dispose();
    _historialCalculadoraController.dispose();
    _operacionesController.dispose();
    _scrollExpresionCalculadora.dispose();
    _scrollLineaInferiorCalculadora.dispose();
    _focoCalculadora.dispose();

    super.dispose();
  }

  // ==========================================================
  // CONVERTIR TEXTO A NÚMERO
  // ==========================================================

  double _numero(String texto) {
    final limpio = texto.trim().replaceAll('.', '').replaceAll(',', '.');
    return double.tryParse(limpio) ?? 0;
  }

  bool _filaRegistroEstaVacia(List<String> fila) {
    return fila.every((valor) => valor.trim().isEmpty);
  }

  Future<File> _obtenerArchivoRegistros() async {
    final Directory carpetaRegistros;

    if (Platform.isAndroid || Platform.isIOS) {
      final carpetaDocumentos = await getApplicationDocumentsDirectory();
      carpetaRegistros = Directory(
        '${carpetaDocumentos.path}${Platform.pathSeparator}Valoracion de Oro',
      );
    } else {
      final usuario = Platform.environment['USERPROFILE'];
      final carpetaBase = Directory(
        usuario == null || usuario.isEmpty
            ? Directory.current.path
            : '$usuario${Platform.pathSeparator}Documents',
      );
      carpetaRegistros = Directory(
        '${carpetaBase.path}${Platform.pathSeparator}Valoracion de Oro',
      );
    }

    await carpetaRegistros.create(recursive: true);

    final archivo = File(
      '${carpetaRegistros.path}${Platform.pathSeparator}leyes_mineras.xlsx',
    );

    // La primera vez que se usa la pestaña en esta computadora, se copia el
    // catálogo original (empaquetado con la app) a Documentos. De ahí en
    // adelante se lee y edita SIEMPRE esa copia, para que los cambios del
    // usuario no se pierdan al actualizar la app.
    if (!await archivo.exists()) {
      final bytes = await rootBundle.load('assets/leyes_mineras.xlsx');
      await archivo.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
    }

    return archivo;
  }

  Future<void> _cargarRegistros() async {
    setState(() => _cargandoRegistros = true);
    try {
      final archivo = await _obtenerArchivoRegistros();

      if (!await archivo.exists()) {
        setState(() {
          _encabezadosRegistros = [];
          _filasRegistros = [];
          _cargandoRegistros = false;
        });
        return;
      }

      final bytes = await archivo.readAsBytes();
      final filasCompletas = await compute(_decodificarLeyesExcelBytes, bytes);

      if (filasCompletas.isEmpty) {
        setState(() {
          _encabezadosRegistros = [];
          _filasRegistros = [];
          _cargandoRegistros = false;
        });
        return;
      }

      final encabezados = filasCompletas.first;
      final cantidadFilasOriginales = filasCompletas.length - 1;

      final datos = filasCompletas.skip(1).map((fila) {
        return List<String>.generate(encabezados.length, (i) {
          if (i >= fila.length) return '';
          return fila[i];
        });
      }).where((fila) => !_filaRegistroEstaVacia(fila)).toList();

      datos.sort((a, b) {
        final valorA = a.isNotEmpty ? a[0] : '';
        final valorB = b.isNotEmpty ? b[0] : '';
        return valorA.toLowerCase().compareTo(valorB.toLowerCase());
      });

      setState(() {
        _encabezadosRegistros = encabezados;
        _filasRegistros = datos;
        _cargandoRegistros = false;
        _columnaOrdenRegistro = 0;
        _ordenAscendenteRegistro = true;
        _regenerarClavesFilas();
      });

      if (datos.length != cantidadFilasOriginales) {
        await _reescribirArchivoRegistros();
      }
    } catch (_) {
      setState(() => _cargandoRegistros = false);
    }
  }

  Future<void> _reescribirArchivoRegistros() async {
    try {
      final archivo = await _obtenerArchivoRegistros();

      final bytes = await compute(
        _codificarLeyesExcelBytes,
        _DatosParaGuardarExcelLeyes(
          _encabezadosRegistros,
          _filasRegistros.where((fila) => !_filaRegistroEstaVacia(fila)).toList(),
        ),
      );

      if (bytes.isNotEmpty) {
        await archivo.writeAsBytes(bytes, flush: true);
      }
    } catch (_) {}
  }

  Future<void> _guardarCeldaRegistro(int fila, int columna, String valor) async {
    if (fila < 0 || fila >= _filasRegistros.length) return;

    setState(() {
      _filasRegistros[fila][columna] = valor;
      if (_filaRegistroEstaVacia(_filasRegistros[fila])) {
        _filasRegistros.removeAt(fila);
        if (_filaResaltadaRegistro == fila) {
          _filaResaltadaRegistro = null;
        }
        _regenerarClavesFilas();
      }
    });
    await _reescribirArchivoRegistros();
  }

  Future<void> _agregarFilaRegistro() async {
    if (_encabezadosRegistros.isEmpty) return;

    late int indiceNuevaFila;

    setState(() {
      // Nunca se permiten filas vacÃ­as acumuladas en la tabla.
      _filasRegistros.removeWhere(_filaRegistroEstaVacia);
      _filasRegistros.add(
        List<String>.filled(_encabezadosRegistros.length, ''),
      );
      indiceNuevaFila = _filasRegistros.length - 1;

      // Al agregar, el orden se rompe con una fila vacía; se limpia el
      // indicador de columna ordenada para no confundir visualmente.
      _columnaOrdenRegistro = null;
      _regenerarClavesFilas();
    });

    if (!mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _desplazarHastaFilaRegistro(indiceNuevaFila);

      if (!mounted) return;

      setState(() {
        _filaResaltadaRegistro = indiceNuevaFila;
        _filaRegistroEditando = indiceNuevaFila;
        _columnaRegistroEditando = 0;
        _celdaRegistroController.text = '';
        _celdaRegistroController.selection = const TextSelection.collapsed(
          offset: 0,
        );
      });
    });
  }

  Future<void> _eliminarFilaRegistro(int fila) async {
    if (fila < 0 || fila >= _filasRegistros.length) return;

    final datosFila = _filasRegistros[fila];
    final nombreLugar = datosFila.isNotEmpty && datosFila[0].isNotEmpty
        ? datosFila[0]
        : 'este registro';

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF211712),
          title: const Text(
            'Eliminar registro',
            style: TextStyle(
              color: Color(0xFFD4AF37),
              fontWeight: FontWeight.bold,
              fontSize: 22,
            ),
          ),
          content: Text(
            '¿Está seguro que desea eliminar "$nombreLugar"? Esta acción no se puede deshacer.',
            style: const TextStyle(color: Colors.white, fontSize: 19),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(
                'CANCELAR',
                style: TextStyle(color: Colors.white70, fontSize: 18),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFB5250C),
                foregroundColor: Colors.white,
              ),
              child: const Text(
                'ELIMINAR',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        );
      },
    );

    if (confirmar != true) return;
    if (!mounted) return;

    setState(() {
      _filasRegistros.removeAt(fila);
      if (_filaResaltadaRegistro == fila) {
        _filaResaltadaRegistro = null;
      }
      _regenerarClavesFilas();
    });
    await _reescribirArchivoRegistros();
  }

  void _confirmarEdicionRegistro(String valor) {
    final fila = _filaRegistroEditando;
    final columna = _columnaRegistroEditando;
    if (fila == null || columna == null) return;
    setState(() {
      _filaRegistroEditando = null;
      _columnaRegistroEditando = null;
    });
    _guardarCeldaRegistro(fila, columna, valor);
  }

  void _ordenarPorColumna(int columna) {
    setState(() {
      _filasRegistros.removeWhere(_filaRegistroEstaVacia);
      if (_columnaOrdenRegistro == columna) {
        _ordenAscendenteRegistro = !_ordenAscendenteRegistro;
      } else {
        _columnaOrdenRegistro = columna;
        _ordenAscendenteRegistro = true;
      }

      _filasRegistros.sort((a, b) {
        final valorA = columna < a.length ? a[columna] : '';
        final valorB = columna < b.length ? b[columna] : '';

        final numeroA = double.tryParse(valorA.replaceAll(',', '.'));
        final numeroB = double.tryParse(valorB.replaceAll(',', '.'));

        int comparacion;
        if (numeroA != null && numeroB != null) {
          comparacion = numeroA.compareTo(numeroB);
        } else {
          comparacion = valorA.toLowerCase().compareTo(valorB.toLowerCase());
        }

        return _ordenAscendenteRegistro ? comparacion : -comparacion;
      });

      _filaResaltadaRegistro = null;
      _filaRegistroEditando = null;
      _columnaRegistroEditando = null;
      _regenerarClavesFilas();
    });

    _reescribirArchivoRegistros();
  }

  // Usa los mismos tokens visuales de la línea 1 (números, operadores y
  // paréntesis exactamente como se tecleraron), así el paréntesis SÍ
  // aparece en la base de datos, en vez del historial ya resuelto.
  String _formatearOperacionesTexto() {
    return _tokensVisuales.isEmpty ? '-' : _tokensVisuales.join(' ');
  }

  Future<bool> _guardarRegistroExcel() async {
    try {
      final Directory carpetaRegistros;

      if (Platform.isAndroid || Platform.isIOS) {
        final carpetaDocumentos = await getApplicationDocumentsDirectory();
        carpetaRegistros = Directory(
          '${carpetaDocumentos.path}${Platform.pathSeparator}Valoracion de Oro',
        );
      } else {
        final usuario = Platform.environment['USERPROFILE'];
        final carpetaBase = Directory(
          usuario == null || usuario.isEmpty
              ? Directory.current.path
              : '$usuario${Platform.pathSeparator}Documents',
        );
        carpetaRegistros = Directory(
          '${carpetaBase.path}${Platform.pathSeparator}Valoracion de Oro',
        );
      }

      await carpetaRegistros.create(recursive: true);

      final archivo = File(
        '${carpetaRegistros.path}${Platform.pathSeparator}base_datos_scorpgold.xlsx',
      );

      late Excel excel;
      if (await archivo.exists()) {
        excel = Excel.decodeBytes(await archivo.readAsBytes());
      } else {
        excel = Excel.createExcel();
      }

      const nombreHoja = 'Recibos';
      if (!excel.tables.containsKey(nombreHoja)) {
        final hojaActual = excel.getDefaultSheet();
        if (hojaActual != null) {
          excel.rename(hojaActual, nombreHoja);
        }
      }
      final hoja = excel[nombreHoja];

      if (hoja.maxRows == 0) {
        hoja.appendRow([
          TextCellValue('Fecha'),
          TextCellValue('Hora'),
          TextCellValue('Onza (USD)'),
          TextCellValue('Tipo de cambio (Bs)'),
          TextCellValue('Operaciones'),
          TextCellValue('Total recibo (Bs)'),
        ]);
      }

      final ahora = DateTime.now();
      final fecha =
          '${ahora.day.toString().padLeft(2, '0')}/${ahora.month.toString().padLeft(2, '0')}/${ahora.year}';
      final hora =
          '${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')}';

      final total = _totalCalculadora < 0 ? 0.0 : _totalCalculadora;

      final onzaUsada = _cotizacionAplicada <= 0
          ? 'Sin valor'
          : _formatearNumeroOperacion(_cotizacionAplicada);

      final tipoCambioUsado = _tipoCambioAplicado <= 0
          ? 'Sin valor'
          : _formatearNumeroOperacion(_tipoCambioAplicado);

      final operacionesTexto = _formatearOperacionesTexto();

      hoja.appendRow([
        TextCellValue(fecha),
        TextCellValue(hora),
        TextCellValue(onzaUsada),
        TextCellValue(tipoCambioUsado),
        TextCellValue(operacionesTexto),
        TextCellValue(_formatearBolivianos(total)),
      ]);

      final bytesGuardar = excel.save();
      if (bytesGuardar == null) return false;

      await archivo.writeAsBytes(bytesGuardar, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ==========================================================
  // AGREGAR COMPRA
  // ==========================================================

  void _agregarCompra() {
    final peso = _numero(
      pesoController.text,
    );

    final precio = _numero(
      precioController.text,
    );

    if (peso <= 0 || precio <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ingrese peso y precio por gramo.',
            style: TextStyle(
              fontSize: 20,
            ),
          ),
        ),
      );

      return;
    }

    final importe = peso * precio;

    setState(() {
      _operaciones.add(
        OperacionCuenta(
          tipo: 'COMPRA',
          peso: peso,
          precio: precio,
          importe: importe,
        ),
      );

      pesoController.clear();
      precioController.clear();
    });

    _desplazarOperacionesAlFinal();
  }

  // ==========================================================
  // RESTAR ADELANTO
  // ==========================================================

  void _restarAdelanto() {
    final adelanto = _numero(
      adelantoController.text,
    );

    if (adelanto <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ingrese un monto de adelanto válido.',
            style: TextStyle(
              fontSize: 20,
            ),
          ),
        ),
      );

      return;
    }

    setState(() {
      _operaciones.add(
        OperacionCuenta(
          tipo: 'ADELANTO',
          peso: 0,
          precio: 0,
          importe: adelanto,
        ),
      );

      adelantoController.clear();
    });

    _desplazarOperacionesAlFinal();
  }

  void _desplazarOperacionesAlFinal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_operacionesController.hasClients) {
        _operacionesController.animateTo(
          _operacionesController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }
    
  /// La calculadora usa botones propios. En Windows 11 se cierra también el
  /// panel táctil para que no cubra sus teclas después de usar un TextField.
  void _ocultarTecladoTactil() {
    // Unfocus por sí solo deja el editor anterior activo durante un frame; al
    // enfocarnos en este contenedor no editable Windows no vuelve a abrir
    // TabTip después del clic de la calculadora.
    if (_modoCalculadora && _focoCalculadora.canRequestFocus) {
      _focoCalculadora.requestFocus();
    } else {
      FocusManager.instance.primaryFocus?.unfocus(
        disposition: UnfocusDisposition.scope,
      );
    }
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    if (Platform.isWindows) {
      // Flutter libera el foco, pero Windows puede dejar visible TabTip.
      _tecladoTactilWindows.invokeMethod<void>('hide');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _tecladoTactilWindows.invokeMethod<void>('hide');
        }
      });
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (mounted) {
          _tecladoTactilWindows.invokeMethod<void>('hide');
        }
      });
    }
  }

  // ==========================================================
  // ELIMINAR OPERACIÓN
  // ==========================================================

  void _eliminarOperacion(int index) {
    setState(() {
      _operaciones.removeAt(index);
    });
  }

  void _presionarTeclaCalculadora(String tecla) {
    _ocultarTecladoTactil();

    setState(() {
      // ==========================================================
      // NÚMEROS
      // ==========================================================
      if ('0123456789'.contains(tecla)) {
        if (_resultadoCalculadoraConfirmado) {
          _operacionesCalculadora.clear();
          _entradaCalculadora = '';
          _resultadoCalculadoraConfirmado = false;
          _resultadoAcumuladoCalculadora = 0;
          _tokensVisuales.clear();
          _pilaOperacionesCalculadora.clear();
          _inicioTokensSegmentoActual = 0;
          _bridgeValorMostrado = null;
        }

        _entradaCalculadora += tecla;
      }

      // ==========================================================
      // COMA DECIMAL
      // ==========================================================
      else if (tecla == ',') {
        if (_resultadoCalculadoraConfirmado) {
          _operacionesCalculadora.clear();
          _entradaCalculadora = '';
          _resultadoCalculadoraConfirmado = false;
          _resultadoAcumuladoCalculadora = 0;
          _tokensVisuales.clear();
          _pilaOperacionesCalculadora.clear();
          _inicioTokensSegmentoActual = 0;
          _bridgeValorMostrado = null;
        }

        if (!_entradaCalculadora.contains(',')) {
          _entradaCalculadora +=
              _entradaCalculadora.isEmpty ? '0,' : ',';
        }
      }

      // ==========================================================
      // PORCENTAJE
      // ==========================================================
      else if (tecla == '%') {
        if (_entradaCalculadora.isNotEmpty) {
          final operadorAnterior =
              _operacionesCalculadora.isEmpty
                  ? null
                  : _operacionesCalculadora.last.operador;

          final base =
              operadorAnterior == '+' || operadorAnterior == '-'
                  ? _resultadoCalculadoraActual
                  : 1.0;

          _entradaCalculadora = _formatearNumeroOperacion(
            base * _numero(_entradaCalculadora) / 100,
          );
        }
      }

      // ==========================================================
      // ABRIR PARÉNTESIS
      // ==========================================================
      else if (tecla == '(') {
        _guardarEstadoParaDeshacer();
        _pilaOperacionesCalculadora.add(
          List<OperacionCalculadora>.from(_operacionesCalculadora),
        );
        _operacionesCalculadora.clear();
        _entradaCalculadora = '';

        _tokensVisuales.add('(');
      }

      // ==========================================================
      // CERRAR PARÉNTESIS
      // ==========================================================
      else if (tecla == ')') {
        if (_pilaOperacionesCalculadora.isNotEmpty) {
          _guardarEstadoParaDeshacer();
          if (_entradaCalculadora.isNotEmpty) {
            _tokensVisuales.add(
              _formatearEntradaConMiles(_entradaCalculadora),
            );
          }

          final contenido = _lineasCalculadora;
          final valorInterno = _calcularOperacionActual(contenido);

          final operacionesExternas =
              _pilaOperacionesCalculadora.removeLast();

          operacionesExternas.add(
            OperacionCalculadora(valor: valorInterno),
          );

          _operacionesCalculadora
            ..clear()
            ..addAll(operacionesExternas);

          _entradaCalculadora = '';

          _tokensVisuales.add(')');
        }
      }

      // ==========================================================
      // BORRAR
      // ==========================================================
      else if (tecla == 'BORRAR') {
        if (_entradaCalculadora.isNotEmpty) {
          _entradaCalculadora =
              _entradaCalculadora.substring(
            0,
            _entradaCalculadora.length - 1,
          );
        } else if (_historialDeshacer.isNotEmpty) {
          final anterior = _historialDeshacer.removeLast();
          _operacionesCalculadora
            ..clear()
            ..addAll(anterior.operaciones);
          _pilaOperacionesCalculadora
            ..clear()
            ..addAll(anterior.pila);
          _tokensVisuales
            ..clear()
            ..addAll(anterior.tokens);
          _entradaCalculadora = anterior.entrada;
        }
      }

      // ==========================================================
      // LIMPIAR
      // ==========================================================
      else if (tecla == 'LIMPIAR') {
        _entradaCalculadora = '';
        _operacionesCalculadora.clear();
        _historialCalculadora.clear();
        _resultadoCalculadoraConfirmado = false;
        _resultadoAcumuladoCalculadora = 0;
        _bridgeEnOperaciones = false;
        _tokensVisuales.clear();
        _pilaOperacionesCalculadora.clear();
        _historialDeshacer.clear();
        _inicioTokensSegmentoActual = 0;
        _bridgeValorMostrado = null;
      }

      // ==========================================================
      // OPERADORES
      // ==========================================================
      else if ('+-*/'.contains(tecla)) {

        // --------------------------------------------------------
        // DESPUÉS DE "="
        // --------------------------------------------------------
        if (_resultadoCalculadoraConfirmado) {
          _operacionesCalculadora.clear();

          _operacionesCalculadora.add(
            OperacionCalculadora(
              valor: _resultadoAcumuladoCalculadora,
              operador: tecla,
            ),
          );

          if (_historialCalculadora.isNotEmpty) {
            final ultimoHistorial = _historialCalculadora.removeLast();
            _historialCalculadora.add(
              OperacionCalculadora(
                valor: ultimoHistorial.valor,
                operador: tecla,
              ),
            );
          }

          _tokensVisuales.add(_simboloOperador(tecla));

          _bridgeEnOperaciones = true;
          _bridgeValorMostrado = _resultadoAcumuladoCalculadora;
          _entradaCalculadora = '';
          _resultadoCalculadoraConfirmado = false;
        }

        // --------------------------------------------------------
        // OPERACIÓN NORMAL
        // --------------------------------------------------------
        else if (_entradaCalculadora.isNotEmpty) {
          _guardarEstadoParaDeshacer();
          _tokensVisuales.add(
            _formatearEntradaConMiles(_entradaCalculadora),
          );
          _tokensVisuales.add(_simboloOperador(tecla));

          _operacionesCalculadora.add(
            OperacionCalculadora(
              valor: _numero(_entradaCalculadora),
              operador: tecla,
            ),
          );

          _entradaCalculadora = '';
        }

        // --------------------------------------------------------
        // CAMBIAR OPERADOR o CONTINUAR TRAS UN PARÉNTESIS
        // --------------------------------------------------------
        else if (_operacionesCalculadora.isNotEmpty) {
          final ultimo = _operacionesCalculadora.removeLast();
          final estabaCerrandoParentesis = ultimo.operador == null;

          _operacionesCalculadora.add(
            OperacionCalculadora(
              valor: ultimo.valor,
              operador: tecla,
            ),
          );

          if (estabaCerrandoParentesis) {
            _tokensVisuales.add(_simboloOperador(tecla));
          } else if (_tokensVisuales.isNotEmpty) {
            _tokensVisuales[_tokensVisuales.length - 1] =
                _simboloOperador(tecla);
          }

          if (_bridgeEnOperaciones &&
              _operacionesCalculadora.length == 1 &&
              _historialCalculadora.isNotEmpty) {
            final ultimoHistorial = _historialCalculadora.removeLast();
            _historialCalculadora.add(
              OperacionCalculadora(
                valor: ultimoHistorial.valor,
                operador: tecla,
              ),
            );
          }
        }
      }

      // ==========================================================
      // IGUAL
      // ==========================================================
      else if (tecla == '=' &&
          (_entradaCalculadora.isNotEmpty ||
              (_operacionesCalculadora.isNotEmpty &&
                  _operacionesCalculadora.last.operador == null))) {

        // Cierra automáticamente paréntesis que quedaron sin cerrar.
        while (_pilaOperacionesCalculadora.isNotEmpty) {
          if (_entradaCalculadora.isNotEmpty) {
            _tokensVisuales.add(
              _formatearEntradaConMiles(_entradaCalculadora),
            );
          }
          final contenido = _lineasCalculadora;
          final valorInterno = _calcularOperacionActual(contenido);
          final operacionesExternas =
              _pilaOperacionesCalculadora.removeLast();
          operacionesExternas.add(
            OperacionCalculadora(valor: valorInterno),
          );
          _operacionesCalculadora
            ..clear()
            ..addAll(operacionesExternas);
          _entradaCalculadora = '';
          _tokensVisuales.add(')');
        }

        if (_entradaCalculadora.isNotEmpty) {
          _tokensVisuales.add(
            _formatearEntradaConMiles(_entradaCalculadora),
          );
        }

        final operacionCompleta = _lineasCalculadora;

        final nuevosParaHistorial =
            _bridgeEnOperaciones && operacionCompleta.isNotEmpty
                ? operacionCompleta.skip(1).toList()
                : operacionCompleta;

        _historialCalculadora.addAll(nuevosParaHistorial);

        final resultado = _calcularOperacionActual(operacionCompleta);

        _resultadoAcumuladoCalculadora = resultado;

        _operacionesCalculadora.clear();
        _entradaCalculadora = '';

        _resultadoCalculadoraConfirmado = true;
        _bridgeEnOperaciones = false;

        _inicioTokensSegmentoActual = _tokensVisuales.length;
        _bridgeValorMostrado = null;
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_historialCalculadoraController.hasClients) {
        _historialCalculadoraController.animateTo(
          _historialCalculadoraController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
      if (_scrollExpresionCalculadora.hasClients) {
        _scrollExpresionCalculadora.animateTo(
          _scrollExpresionCalculadora.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
      if (_scrollLineaInferiorCalculadora.hasClients) {
        _scrollLineaInferiorCalculadora.animateTo(
          _scrollLineaInferiorCalculadora.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ==========================================================
  // NUEVA CUENTA
  // ==========================================================

  Future<void> _nuevaCuenta() async {
    _ocultarTecladoTactil();
    if (_operaciones.isEmpty &&
        _operacionesCalculadora.isEmpty &&
        _entradaCalculadora.isEmpty &&
        _historialCalculadora.isEmpty &&
        _tokensVisuales.isEmpty &&
        !_resultadoCalculadoraConfirmado) {
      return;
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor:
              const Color(0xFF211712),

          title: const Text(
            'Nueva cuenta',
            style: TextStyle(
              color: Color(0xFFD4AF37),
              fontWeight: FontWeight.bold,
              fontSize: 22,
            ),
          ),

          content: const Text(
            '¿Desea borrar todas las operaciones de la cuenta actual?',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
            ),
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(false);
              },
              child: const Text(
                'CANCELAR',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 19,
                ),
              ),
            ),

            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop(true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    const Color(0xFFD4AF37),
                foregroundColor: Colors.black,
              ),
              child: const Text(
                'NUEVA CUENTA',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 19,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmar == true) {
      setState(() {
        _operaciones.clear();
        pesoController.clear();
        precioController.clear();
        adelantoController.clear();
        _operacionesCalculadora.clear();
        _historialCalculadora.clear();
        _entradaCalculadora = '';
        _resultadoCalculadoraConfirmado = false;
        _resultadoAcumuladoCalculadora = 0;
        _bridgeEnOperaciones = false;
        _tokensVisuales.clear();
        _pilaOperacionesCalculadora.clear();
        _historialDeshacer.clear();
        _inicioTokensSegmentoActual = 0;
        _bridgeValorMostrado = null;
        _leySeleccionada = null;
        _leyParaRegistro = null;
      });
    }
  }

  // ==========================================================
  // FORMATO BOLIVIANO PARA TOTAL A PAGAR
  // ==========================================================

  String _formatearBolivianos(double valor) {
    final texto = valor.toStringAsFixed(2);

    final partes = texto.split('.');

    String entero = partes[0];
    final decimal = partes[1];

    String resultado = '';

    for (int i = 0; i < entero.length; i++) {
      resultado += entero[i];

      final restantes =
          entero.length - i - 1;

      if (restantes > 0 &&
          restantes % 3 == 0) {
        resultado += '.';
      }
    }

    return '$resultado,$decimal';
  }

  // Formato compacto para operaciones: miles con punto y decimales con coma.
  // Los valores enteros no muestran decimales innecesarios.
  String _formatearNumeroOperacion(double valor) {
    final esEntero = valor == valor.roundToDouble();
    final texto = valor.toStringAsFixed(esEntero ? 0 : 2);
    final partes = texto.split('.');
    final entero = partes[0];
    String resultado = '';

    for (int index = 0; index < entero.length; index++) {
      resultado += entero[index];
      final restantes = entero.length - index - 1;

      if (restantes > 0 && restantes % 3 == 0) {
        resultado += '.';
      }
    }

    return partes.length == 1 ? resultado : '$resultado,${partes[1]}';
  }

  // Formatea lo que el usuario está escribiendo con punto de millar, sin
  // tocar el valor real almacenado en _entradaCalculadora.
  String _formatearEntradaConMiles(String entrada) {
    if (entrada.isEmpty) return entrada;

    final partes = entrada.split(',');
    String entero = partes[0];
    final negativo = entero.startsWith('-');
    if (negativo) entero = entero.substring(1);

    String resultado = '';
    for (int i = 0; i < entero.length; i++) {
      resultado += entero[i];
      final restantes = entero.length - i - 1;
      if (restantes > 0 && restantes % 3 == 0) resultado += '.';
    }

    if (negativo) resultado = '-$resultado';
    return partes.length > 1 ? '$resultado,${partes[1]}' : resultado;
  }

  // ==========================================================
  // ACTUALIZAR VALORES
  // ==========================================================

  Future<void> _actualizarValores() async {
    _ocultarTecladoTactil();
    final cotizacion =
        _numero(
      cotizacionController.text,
    );

    final tipoCambio =
        _numero(
      tipoCambioController.text,
    );

    if (cotizacion <= 0 ||
        tipoCambio <= 0) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        const SnackBar(
          content: Text(
            'Ingrese una cotización de oro y un tipo de cambio válidos.',
            style: TextStyle(
              fontSize: 19,
            ),
          ),
        ),
      );

      return;
    }

    setState(() {
      _actualizando = true;
      _valoresActualizados = false;
    });

    await Future.delayed(
      const Duration(
        milliseconds: 450,
      ),
    );

    if (!mounted) return;

    setState(() {
      _cotizacionAplicada =
          cotizacion;

      _tipoCambioAplicado =
          tipoCambio;

      _preciosBaseEditados.clear();
      _pepasEditadas.clear();
      for (int index = 0; index < leyes.length; index++) {
        leyes[index] = (99 - index).toDouble();
      }
      _filaEditando = null;
      _columnaEditando = null;
      _leyConHover = null;
      _leySeleccionada = null;
      _leyParaRegistro = null;

      _actualizando = false;
      _valoresActualizados = true;
    });

    await Future.delayed(
      const Duration(
        seconds: 3,
      ),
    );

    if (!mounted) return;

    setState(() {
      _valoresActualizados = false;
    });
  }

  // ==========================================================
  // SALIR
  // ==========================================================

  Future<void> _salir() async {
    final confirmar =
        await showDialog<bool>(
      context: context,

      builder: (context) {
        return AlertDialog(
          backgroundColor:
              const Color(0xFF211712),

          title: const Text(
            'Salir de la aplicación',

            style: TextStyle(
              color:
                  Color(0xFFD4AF37),

              fontWeight:
                  FontWeight.bold,

              fontSize: 22,
            ),
          ),

          content: const Text(
            '¿Está seguro que desea salir?',

            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
            ),
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(
                  context,
                ).pop(false);
              },

              child: const Text(
                'CANCELAR',

                style: TextStyle(
                  color:
                      Colors.white70,

                  fontSize: 20,
                ),
              ),
            ),

            ElevatedButton(
              onPressed: () {
                Navigator.of(
                  context,
                ).pop(true);
              },

              style:
                  ElevatedButton.styleFrom(
                backgroundColor:
                    const Color(
                  0xFFD4AF37,
                ),

                foregroundColor:
                    Colors.black,
              ),

              child: const Text(
                'SALIR',

                style: TextStyle(
                  fontWeight:
                      FontWeight.bold,

                  fontSize: 20,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmar == true) {
      if (Platform.isAndroid || Platform.isIOS) {
        SystemNavigator.pop();
      } else {
        await windowManager.close();
      }
    }
  }

  // ==========================================================
  // TECLA ESC
  // ==========================================================

  KeyEventResult _teclaPresionada(
    FocusNode node,
    KeyEvent event,
  ) {
    if (event is KeyDownEvent &&
        event.logicalKey ==
            LogicalKeyboardKey.escape) {

      _salir();

      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  // ==========================================================
  // PRECIO BASE
  // ==========================================================

  double calcularResultado(double ley) {
    final valor =
        (_cotizacionAplicada /
                divisorOro) *
            _tipoCambioAplicado *
            (ley / 100);

    // ========================================================
    // CORRECCIÓN DEL ERROR:
    //
    // max() puede devolver num.
    // Aquí necesitamos devolver int.
    // ========================================================

    final resultado = valor.floorToDouble();

    return resultado < 0 ? 0.0 : resultado;
  }

  // ==========================================================
  // VALOR PEPA
  // ==========================================================

  double? calcularPepa(
    double ley,
    double resultado, {
    bool redondear = true,
  }) {
    double? porcentaje;

    if (ley >= 94 &&
        ley <= 96) {
      porcentaje = 0.03;

    } else if (ley >= 86 &&
        ley <= 93) {
      porcentaje = 0.015;

    } else if (ley == 85) {
      porcentaje = 0.03;

    } else if (ley == 77) {
      porcentaje = 0.025;

    } else if (ley >= 65 &&
        ley <= 72) {
      porcentaje = 0.01;
    }

    if (porcentaje == null) {
      return null;
    }

    final pepa =
        resultado *
            (1 - porcentaje);

    final valor = pepa < 0 ? 0.0 : pepa;
    return redondear ? valor.roundToDouble() : valor;
  }

  // ==========================================================
  // COLOR FILA
  // ==========================================================

  Color _colorFila(double ley) {
    if (ley >= 97) {
      return const Color(
        0x859A6A16,
      );
    }

    if (ley >= 85 &&
        ley <= 96) {
      return const Color(
        0x857A2E3A,
      );
    }

    if (ley >= 80) {
      return const Color(
        0x852E7058,
      );
    }

    if (ley >= 70) {
      return const Color(
        0x85315D91,
      );
    }

    return const Color(
      0x85684A8C,
    );
  }

  void _iniciarEdicionTabla(
    int fila,
    String columna,
    double valor,
  ) {
    setState(() {
      _filaEditando = fila;
      _columnaEditando = columna;
      _celdaTablaController.text = _formatearNumeroTabla(valor);
      _celdaTablaController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _celdaTablaController.text.length,
      );
    });
  }

  void _guardarEdicionTabla() {
    final fila = _filaEditando;
    final columna = _columnaEditando;

    if (fila == null || columna == null) return;

    final valor = _numero(_celdaTablaController.text);
    final leyNoValida =
        columna == 'ley' && (valor < 1 || valor > 100);

    if (valor < 0 || leyNoValida) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            columna == 'ley'
                ? 'La ley debe estar entre 1 y 100.'
                : 'Ingrese un valor válido.',
          ),
        ),
      );
      return;
    }

    setState(() {
      if (columna == 'ley') {
        leyes[fila] = valor;
        _preciosBaseEditados.remove(fila);
        _pepasEditadas.remove(fila);
      } else if (columna == 'precio') {
        _preciosBaseEditados[fila] = valor;
        _pepasEditadas.remove(fila);
      } else {
        _pepasEditadas[fila] = valor;
      }

      _filaEditando = null;
      _columnaEditando = null;
    });
  }

  String _formatearNumeroTabla(double valor) {
    return _formatearNumeroOperacion(valor);
  }

  Color _colorFilaIluminada(double ley) {
    if (ley >= 97) {
      return const Color(0xFFC18B27);
    }

    if (ley >= 85 && ley <= 96) {
      return const Color(0xFFA34554);
    }

    if (ley >= 80) {
      return const Color(0xFF439279);
    }

    if (ley >= 70) {
      return const Color(0xFF4C7DB6);
    }

    return const Color(0xFF8969B1);
  }

  // ==========================================================
  // COLOR TEXTO
  // ==========================================================

  Color _colorTextoLey(double ley) {
    if (ley >= 85 &&
        ley <= 96) {
      return const Color(
        0xFFFFE7A3,
      );
    }

    return Colors.white;
  }

  void _limpiarSeleccionAlClicarFueraDeFilas(
    PointerDownEvent event,
  ) {
    final renderBox =
        _filasTablaKey.currentContext?.findRenderObject()
            as RenderBox?;

    if (renderBox == null) return;

    final posicionLocal = renderBox.globalToLocal(
      event.position,
    );

    if (!renderBox.size.contains(posicionLocal) &&
        _leySeleccionada != null) {
      setState(() {
        _leySeleccionada = null;
      });
    }
  }

  // ==========================================================
  // PANTALLA PRINCIPAL
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,

      onKeyEvent:
          _teclaPresionada,

      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,

          backgroundColor:
              const Color(0xFF120E0B),

          title: Padding(
            padding: EdgeInsets.only(top: 9),
            child: Text(
              widget.mobile ? 'SCORPGOLD' : 'VALORACIÓN DE ORO',

              style: TextStyle(
                color: Color(0xFFD4AF37),
                fontWeight: FontWeight.bold,
                fontSize: widget.mobile ? 24 : 28,
              ),
            ),
          ),

          actions: [
            PopupMenuButton<String>(
              tooltip: 'Menú',

              icon: const Icon(
                Icons.more_vert,

                color:
                    Color(0xFFD4AF37),

                size: 32,
              ),

              color:
                  const Color(0xFF211712),

              onSelected: (valor) {
                if (valor ==
                    'salir') {
                  _salir();
                }
              },

              itemBuilder:
                  (context) {
                bool salirConHover = false;
                return [
                  PopupMenuItem<String>(
                    value: 'salir',
                    padding: EdgeInsets.zero,
                    height: 58,
                    child: StatefulBuilder(
                      builder: (context, actualizarMenu) {
                        return SizedBox(
                          width: double.infinity,
                          height: 58,
                          child: MouseRegion(
                            onEnter: (_) => actualizarMenu(
                              () => salirConHover = true,
                            ),
                            onExit: (_) => actualizarMenu(
                              () => salirConHover = false,
                            ),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: salirConHover
                                    ? const Color(0xFF7A3A33)
                                    : const Color(0xFF6A3028),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: salirConHover
                                      ? const Color(0xFFE1B757)
                                      : const Color(0xFF8E5B50),
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.power_settings_new,
                                    color: Color(0xFFE1B757),
                                    size: 26,
                                  ),
                                  SizedBox(width: 12),
                                  Text(
                                    'SALIR',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ];
              },
            ),
          ],
        ),

        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _limpiarSeleccionAlClicarFueraDeFilas,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (
                context,
                constraints,
              ) {
                if (widget.mobile) {
                  return _vertical();
                }

                if (constraints.maxWidth >=
                    900) {
                  return _horizontal();
                }

                return _vertical();
              },
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // HORIZONTAL
  // ==========================================================

  Widget _horizontal() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _selectorVistaPrincipal(),
          const SizedBox(height: 16),
          Expanded(
            child: _vistaIndex == 1
                ? _panelRegistros()
                : _modoCalculadora
                    ? _panelCalculadora()
                    : (widget.mobile ? _tablaPanelVertical() : _tablaPanel()),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // VERTICAL
  // ==========================================================

  Widget _vertical() {
    // En Android el teclado reduce el alto disponible.  El scroll debe estar
    // por fuera de la tabla para poder apartar también los campos de entrada.
    if (widget.mobile) {
      return SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _selectorVistaPrincipal(),
            const SizedBox(height: 16),
            SizedBox(
              height: _vistaIndex == 1
                  ? 760
                  : (_modoCalculadora ? 690 : 680),
              child: _vistaIndex == 1
                  ? _panelRegistros()
                  : _modoCalculadora
                      ? _panelCalculadora()
                      : _tablaPanelVertical(),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _selectorVistaPrincipal(),
          const SizedBox(height: 16),
          Expanded(
            child: _vistaIndex == 1
                ? _panelRegistros()
                : _modoCalculadora
                    ? _panelCalculadora()
                    : (widget.mobile ? _tablaPanelVertical() : _tablaPanel()),
          ),
        ],
      ),
    );
  }

  /// Una sola vista a la vez evita que la calculadora quede apretada al lado
  /// de la tabla, tanto en laptop como en tablet vertical.
  Widget _selectorVistaPrincipal() {
    return SegmentedButton<int>(
      segments: [
        ButtonSegment(
          value: 0,
          icon: Icon(Icons.table_chart_outlined),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('TABLA', maxLines: 1, softWrap: false),
          ),
        ),
        ButtonSegment(
          value: 1,
          icon: Icon(Icons.storage_outlined),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('REGISTROS', maxLines: 1, softWrap: false),
          ),
        ),
        ButtonSegment(
          value: 2,
          icon: Icon(Icons.calculate_outlined),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('CALCULADORA', maxLines: 1, softWrap: false),
          ),
        ),
      ],
      selected: {_vistaIndex},
      onSelectionChanged: (seleccion) {
        _ocultarTecladoTactil();
        setState(() {
          _filaEditando = null;
          _columnaEditando = null;
          _vistaIndex = seleccion.first;
          _modoCalculadora = _vistaIndex == 2;
        });
        if (_vistaIndex == 2) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _modoCalculadora) {
              _focoCalculadora.requestFocus();
              _ocultarTecladoTactil();
            }
          });
        } else if (_vistaIndex == 1 && _encabezadosRegistros.isEmpty) {
          // Solo carga la primera vez; luego se usa el botón "recargar".
          _cargarRegistros();
        }
      },
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(
          Size.fromHeight(widget.mobile ? 72 : 90),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: widget.mobile ? 15 : 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconSize: WidgetStatePropertyAll(widget.mobile ? 24 : 30),
        foregroundColor: const WidgetStatePropertyAll(Color(0xFFD4AF37)),
        backgroundColor: WidgetStateProperty.resolveWith((estados) =>
            estados.contains(WidgetState.selected)
                ? const Color(0xFF38291F)
                : const Color(0xFF15100D)),
        side: const WidgetStatePropertyAll(
          BorderSide(color: Color(0xFFD4AF37)),
        ),
      ),
    );
  }

  Widget _panelRegistros() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF15100D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD4AF37), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tituloPanel('LEYES DE ORO POR LUGAR'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _busquedaRegistroController,
                  builder: (context, valor, _) {
                    return TextField(
                      controller: _busquedaRegistroController,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Color(0xFFD4AF37),
                        ),
                        hintText: 'Escriba el lugar que busca...',
                        hintStyle: const TextStyle(
                          color: Colors.white54,
                          fontSize: 17,
                        ),
                        filled: true,
                        fillColor: const Color(0xFF211712),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                        enabledBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFFD4AF37)),
                        ),
                        suffixIcon: valor.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(
                                  Icons.close,
                                  color: Color(0xFFD4AF37),
                                ),
                                onPressed: () {
                                  _busquedaRegistroController.clear();
                                  setState(() {});
                                },
                              ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _encabezadosRegistros.isEmpty
                            ? 'Aún no hay datos cargados.'
                            : '${_indicesFilasVisibles.length} de ${_filasRegistros.length} lugar(es)',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Recargar',
                      onPressed: _cargarRegistros,
                      icon: const Icon(Icons.refresh, color: Color(0xFFD4AF37)),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton.icon(
                      onPressed: _encabezadosRegistros.isEmpty
                          ? null
                          : _agregarFilaRegistro,
                      icon: const Icon(Icons.add, size: 20),
                      label: const Text('AGREGAR FILA'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD4AF37),
                        foregroundColor: Colors.black,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _cargandoRegistros
                ? const Center(child: CircularProgressIndicator())
                : _encabezadosRegistros.isEmpty
                    ? const Center(
                        child: Text(
                          'No hay datos todavía.',
                          style: TextStyle(color: Colors.white54, fontSize: 17),
                        ),
                      )
                    : _tablaRegistros(),
          ),
        ],
      ),
    );
  }

  Widget _tablaRegistros() {
    const double anchoAccion = 44;
    const double anchoColumnaMinimo = 160;
    final indiceMarcador = _indiceColumnaMarcador;

    return LayoutBuilder(
      builder: (context, constraints) {
        final numColumnas = indiceMarcador >= 0
            ? _encabezadosRegistros.length - 1
            : _encabezadosRegistros.length;
        final anchoParaColumnas = constraints.maxWidth - anchoAccion;
        final anchoCalculado = numColumnas > 0
            ? anchoParaColumnas / numColumnas
            : anchoColumnaMinimo;
        final anchoColumna = anchoCalculado < anchoColumnaMinimo
            ? anchoColumnaMinimo
            : anchoCalculado;

        final anchoTotalTabla =
            (anchoColumna * numColumnas) + anchoAccion;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: anchoTotalTabla < constraints.maxWidth
                ? constraints.maxWidth
                : anchoTotalTabla,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFD4AF37),
                    border: Border(
                      bottom: BorderSide(color: Color(0xFF8A6A1F), width: 1.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      ..._encabezadosRegistros.asMap().entries.where(
                        (entrada) => entrada.key != indiceMarcador,
                      ).map(
                        (entrada) {
                          final indice = entrada.key;
                          final titulo = entrada.value;
                          final esColumnaActiva =
                              _columnaOrdenRegistro == indice;

                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _ordenarPorColumna(indice),
                            child: SizedBox(
                              width: anchoColumna,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 8,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        titulo,
                                        style: const TextStyle(
                                          color: Colors.black,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 19,
                                        ),
                                      ),
                                    ),
                                    if (esColumnaActiva)
                                      Icon(
                                        _ordenAscendenteRegistro
                                            ? Icons.arrow_upward
                                            : Icons.arrow_downward,
                                        size: 18,
                                        color: Colors.black,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      SizedBox(width: anchoAccion),
                    ],
                  ),
                ),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final indicesVisibles = _indicesFilasVisibles;
                      return ListView.builder(
                        controller: _scrollRegistrosVertical,
                        itemCount: indicesVisibles.length,
                        itemBuilder: (context, posicion) {
                          final fila = indicesVisibles[posicion];
                          final resaltada = _filaResaltadaRegistro == fila;
                          final esEspecial = _esLugarEspecial(fila);
                          final clave = fila < _clavesFilasRegistro.length
                              ? _clavesFilasRegistro[fila]
                              : null;

                      return GestureDetector(
                        key: clave,
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          setState(() {
                            _filaResaltadaRegistro =
                                _filaResaltadaRegistro == fila ? null : fila;
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: resaltada
                                ? const Color(0xFFC18B27)
                                : esEspecial
                                    ? const Color(0x859A6A16)
                                    : null,
                            border: const Border(
                              bottom: BorderSide(color: Color(0x3DD4AF37)),
                            ),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (int col = 0;
                                    col < _encabezadosRegistros.length;
                                    col++)
                                  if (col != indiceMarcador)
                                    _celdaRegistro(fila, col, anchoColumna),
                                SizedBox(
                                  width: anchoAccion,
                                child: Center(
                                    child: IconButton(
                                      tooltip: 'Eliminar fila',
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Color(0xFFD4AF37),
                                        size: 21,
                                      ),
                                      style: IconButton.styleFrom(
                                        hoverColor: const Color.fromARGB(255, 108, 90, 28),
                                        highlightColor: const Color.fromARGB(255, 255, 230, 146),
                                      ),
                                      onPressed: () =>
                                          _eliminarFilaRegistro(fila),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _celdaRegistro(int fila, int columna, double ancho) {
    final editando =
        _filaRegistroEditando == fila && _columnaRegistroEditando == columna;

    if (editando) {
      return SizedBox(
        width: ancho,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: TextField(
            controller: _celdaRegistroController,
            autofocus: true,
            maxLines: null,
            style: const TextStyle(color: Colors.white, fontSize: 19),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              border: OutlineInputBorder(),
            ),
            onSubmitted: _confirmarEdicionRegistro,
            onTapOutside: (_) =>
                _confirmarEdicionRegistro(_celdaRegistroController.text),
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: () {
        setState(() {
          _filaRegistroEditando = fila;
          _columnaRegistroEditando = columna;
          _celdaRegistroController.text = _filasRegistros[fila][columna];
          _celdaRegistroController.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _celdaRegistroController.text.length,
          );
        });
      },
      child: SizedBox(
        width: ancho,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Text(
            _filasRegistros[fila][columna],
            style: const TextStyle(color: Colors.white, fontSize: 19),
            softWrap: true,
          ),
        ),
      ),
    );
  }

  Widget _panelCalculadora() {
    return Focus(
      focusNode: _focoCalculadora,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF15100D),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD4AF37), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _tituloPanel('CALCULADORA DE PAGO'),
            Expanded(child: _contenidoCalculadora(expandirHistorial: true)),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // PANEL TABLA
  // ==========================================================

  Widget _tablaPanel() {
    return Container(
      decoration:
          BoxDecoration(
        color:
            const Color(0xFF15100D),

        borderRadius:
            BorderRadius.circular(
          16,
        ),

        border: Border.all(
          color:
              const Color(0xFFD4AF37),

          width: 1.5,
        ),
      ),

      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment
                .stretch,

        children: [
          _tituloPanel(
            'TABLA DE VALORACIÓN',
          ),

          _camposValoracionHorizontal(),

          Expanded(
            child: _tabla(),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // PANEL TABLA VERTICAL
  // ==========================================================

  Widget _tablaPanelVertical() {
    return Container(
      width: double.infinity,
      height: 680,

      decoration:
          BoxDecoration(
        color:
            const Color(0xFF15100D),

        borderRadius:
            BorderRadius.circular(
          16,
        ),

        border: Border.all(
          color:
              const Color(0xFFD4AF37),

          width: 1.5,
        ),
      ),

      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment
                .stretch,

        children: [
          _tituloPanel(
            'TABLA DE VALORACIÓN',
          ),

          _camposValoracionVertical(),

          Expanded(
            child: _tabla(),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CAMPOS HORIZONTAL
  // ==========================================================

  Widget _camposValoracionHorizontal() {
    return Padding(
      padding:
          const EdgeInsets.fromLTRB(
        16,
        14,
        16,
        14,
      ),

      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
          Expanded(
            flex: 4,

            child: _campo(
              'ONZA TROY',
              'Precio internacional por onza',
              cotizacionController,
            ),
          ),

          const SizedBox(
            width: 14,
          ),

          Expanded(
            flex: 3,

            child: _campo(
              'TIPO DE CAMBIO',
              'USD → Bs.',
              tipoCambioController,
            ),
          ),

          const SizedBox(
            width: 14,
          ),

          Expanded(
            flex: 3,

            child:
                _botonActualizar(),
          ),

          const SizedBox(
            width: 10,
          ),

          Expanded(
            flex: 3,
            child: _botonImprimirTabla(),
          ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CAMPOS VERTICAL
  // ==========================================================

  Widget _camposValoracionVertical() {
    return Padding(
      padding:
          const EdgeInsets.fromLTRB(
        16,
        14,
        16,
        14,
      ),

      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _campo(
                  'COTIZACIÓN ORO',
                  'Precio internacional por onza',
                  cotizacionController,
                ),
              ),

              const SizedBox(
                width: 14,
              ),

              Expanded(
                child: _campo(
                  'TIPO DE CAMBIO',
                  'USD → Bs.',
                  tipoCambioController,
                ),
              ),
            ],
          ),

          const SizedBox(
            height: 14,
          ),

          Row(
            children: [
              Expanded(child: _botonActualizar()),
              if (!widget.mobile) ...[
                const SizedBox(width: 10),
                Expanded(child: _botonImprimirTabla()),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // BOTÓN ACTUALIZAR
  // ==========================================================

  Widget _botonImprimirTabla() {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: _imprimirTabla,
        icon: const Icon(Icons.print, size: 24),
        label: const Text(
          'IMPRIMIR TABLA',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFD4AF37),
          foregroundColor: Colors.black,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  Future<void> _imprimirTabla() async {
    if (_cotizacionAplicada <= 0 || _tipoCambioAplicado <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Actualice la tabla antes de imprimirla.',
            style: TextStyle(fontSize: 20),
          ),
        ),
      );
      return;
    }

    final ahora = DateTime.now();
    final fecha = '${ahora.day.toString().padLeft(2, '0')}/'
        '${ahora.month.toString().padLeft(2, '0')}/${ahora.year}';
    final hora = '${ahora.hour.toString().padLeft(2, '0')}:'
        '${ahora.minute.toString().padLeft(2, '0')}';

    final datos = <int>[];

    // ----------------------------------------------------------
    // INICIALIZAR IMPRESORA — idéntico a _imprimirRecibo
    // ----------------------------------------------------------
    datos.addAll([0x1B, 0x40]);
    datos.addAll([0x1B, 0x4D, 0x01]); // Font B

    const int ancho = 64; // columnas físicas reales confirmadas en tu equipo

    const int tamanoNormal = 0x00;
    const int tamanoAlto = 0x11;   // alto x2, ancho x2 — igual que las operaciones
    const int tamanoTitulo = 0x11;

    void negrita(bool activar) =>
        datos.addAll([0x1B, 0x45, activar ? 0x01 : 0x00]);
    void tamano(int n) => datos.addAll([0x1D, 0x21, n]);
    void alinear(int codigo) => datos.addAll([0x1B, 0x61, codigo]);

    void textoAltoSinNegrita(String contenido, {int alineacion = 0}) {
      negrita(false);
      tamano(tamanoAlto);
      alinear(alineacion);
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      tamano(tamanoNormal);
    }

    void textoFecha(String contenido, {int alineacion = 0}) {
      negrita(false);
      tamano(0x01); // alto x2, ancho x1
      alinear(alineacion);
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      tamano(tamanoNormal);
    }

    void textoTitulo(String contenido,
        {bool negritaTexto = true, int alineacion = 1}) {
      negrita(negritaTexto);
      tamano(tamanoTitulo);
      alinear(alineacion);
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      tamano(tamanoNormal);
      negrita(false);
    }

    void lineaCompleta() {
      negrita(false);
      tamano(tamanoNormal);
      alinear(0);
      datos.addAll(List<int>.filled(ancho, '='.codeUnitAt(0)));
      datos.add(0x0A);
    }
    
    void espacioPequeno() {
      // ESC J n -> avanza el papel n/180 pulgadas sin imprimir línea nueva.
      datos.addAll([0x1B, 0x4A, 20]);
    }

    // ----------------------------------------------------------
    // CELDAS DE LA TABLA — una sola línea por fila, con bordes, en 2x2.
    // colLey + colPrecio + colPepa + 4 bordes = 41 caracteres, muy por
    // debajo de las 64 columnas reales, así que entra sin problema.
    // ----------------------------------------------------------
    const int colLey = 5;
    const int colPrecio = 12;
    const int colPepa = 11;

    String filaTexto(String ley, String precio, String pepa) {
      return '|${ley.padRight(colLey)}'
          '|${precio.padLeft(colPrecio)}'
          '|${pepa.padLeft(colPepa)}|';
    }

    final separadorCeldas =
        '+${'-' * colLey}+${'-' * colPrecio}+${'-' * colPepa}+';

    void filaTabla(String contenido, {bool negritaTexto = false}) {
      negrita(negritaTexto);
      tamano(tamanoAlto);
      alinear(0);
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      tamano(tamanoNormal);
      negrita(false);
    }

    // ----------------------------------------------------------
    // ENCABEZADO GENERAL
    // ----------------------------------------------------------
    lineaCompleta();
    textoTitulo('TABLA DE COTIZACION');
    lineaCompleta();

    // 1) Fecha primero, a la derecha.
    textoFecha('$fecha $hora', alineacion: 2);
    espacioPequeno();
    // 2) Onza y tipo de cambio: mismo tamaño que las operaciones (2x2),
    //    sin negrita.
    textoAltoSinNegrita(
      'Cotizacion: ${_formatearNumeroOperacion(_numero(cotizacionController.text))} USD/OzT',
    );
    espacioPequeno();
    textoAltoSinNegrita(
      'Tipo Cambio: ${_formatearNumeroOperacion(_numero(tipoCambioController.text))} BS/USD',
    );

    lineaCompleta();

    // ----------------------------------------------------------
    // TABLA — encabezado + filas, todo en 2x2, una sola línea por fila
    // ----------------------------------------------------------
    filaTabla(separadorCeldas, negritaTexto: true);
    filaTabla(filaTexto('LEY', 'PRECIO', 'PEPA'), negritaTexto: true);
    filaTabla(separadorCeldas, negritaTexto: true);

    for (int index = 0; index < leyes.length; index++) {
      final ley = leyes[index];
      if (ley > 97) continue;
      if (ley < 77) break;

      final calculado = calcularResultado(ley);
      final precio = _preciosBaseEditados[index] ?? calculado;
      final pepaCalculada = calcularPepa(
        ley,
        precio,
        redondear: _preciosBaseEditados[index] == null,
      );
      final pepa = _pepasEditadas[index] ?? pepaCalculada;

      filaTabla(
        filaTexto(
          _formatearNumeroTabla(ley),
          _formatearNumeroTabla(precio),
          pepa == null ? '-' : _formatearNumeroTabla(pepa),
        ),
      );
      filaTabla(separadorCeldas);
    }

    datos.addAll([0x0A, 0x0A, 0x0A, 0x1D, 0x56, 0x01]);

    final resultado = await _directprint.print(
      impresora,
      'Tabla de cotizacion',
      Uint8List.fromList(datos),
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          resultado == 'OK'
              ? 'Tabla enviada a la impresora.'
              : 'Error de impresion: $resultado',
          style: const TextStyle(fontSize: 20),
        ),
      ),
    );
  }

  Widget _botonActualizar() {
    return SizedBox(
      height: 54,

      child: OutlinedButton.icon(
        onPressed:
            _actualizando
                ? null
                : _actualizarValores,

        icon: _actualizando
            ? const SizedBox(
                width: 25,
                height: 25,

                child:
                    CircularProgressIndicator(
                  strokeWidth: 3,

                  valueColor:
                      AlwaysStoppedAnimation<
                          Color>(
                    const Color(0xFF67B7D1),
                  ),
                ),
              )
            : Icon(
                _valoresActualizados
                    ? Icons.check_circle
                    : Icons.refresh,

                size: 27,
              ),

        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _actualizando
                ? 'ACTUALIZANDO...'
                : _valoresActualizados
                    ? 'ACTUALIZADO'
                    : 'ACTUALIZAR',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ),

        style:
            OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFD4AF37),
          side: const BorderSide(
            color: Color(0xFFD4AF37),
            width: 1.5,
          ),

          shape:
              RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(
              10,
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // TABLA
  // ==========================================================

  Widget _tabla() {
    return Container(
      margin:
          const EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16,
      ),

      decoration:
          BoxDecoration(
        border: Border.all(
          color:
              const Color(0xFFD4AF37),

          width: 1.2,
        ),

        borderRadius:
            BorderRadius.circular(
          12,
        ),
      ),

      child: ClipRRect(
        borderRadius:
            BorderRadius.circular(
          12,
        ),

        child: Column(
          children: [
            _cabeceraTabla(),

            Expanded(
              key: _filasTablaKey,
              child:
                  ListView.builder(
                itemCount:
                    leyes.length,

                itemBuilder: (
                  context,
                  index,
                ) {
                  final ley =
                      leyes[index];

                  final resultadoCalculado =
                      calcularResultado(
                    ley,
                  );

                  final precioBaseEditado =
                      _preciosBaseEditados[index];

                  final resultado =
                      precioBaseEditado ??
                          resultadoCalculado;

                  final pepaCalculada =
                      calcularPepa(
                    ley,
                    resultado,
                    redondear:
                        precioBaseEditado == null,
                  );

                  final pepa =
                      _pepasEditadas[index] ??
                          pepaCalculada;

                  return _filaTabla(
                    index,
                    ley,
                    resultado,
                    pepa,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // CABECERA TABLA
  // ==========================================================

  Widget _cabeceraTabla() {
    return Container(
      height: 52,

      color:
          const Color(0xFFD4AF37),

      child: const Row(
        children: [
          Expanded(
            flex: 1,

            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'LEY (PUREZA)',
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w900,
                    fontSize: 20,
                  ),
                ),
              ),
            ),
          ),

          Expanded(
            flex: 2,

            child: Center(
              child: Text(
                'PRECIO BASE',

                style: TextStyle(
                  color:
                      Colors.black,

                  fontWeight:
                      FontWeight.w900,

                  fontSize: 20,
                ),
              ),
            ),
          ),

          Expanded(
            flex: 1,

            child: Center(
              child: Text(
                'VALOR PEPA',

                style: TextStyle(
                  color:
                      Colors.black,

                  fontWeight:
                      FontWeight.w900,

                  fontSize: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // FILA
  // ==========================================================

  Widget _celdaTabla({
    required int fila,
    required String columna,
    required double valor,
    required String texto,
    required Color colorTexto,
  }) {
    final editando =
        _filaEditando == fila &&
        _columnaEditando == columna;

    if (editando) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 5,
          vertical: 4,
        ),
        child: TextField(
          controller: _celdaTablaController,
          inputFormatters: [FormateadorDecimalComa()],
          autofocus: true,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
          ),
          style: TextStyle(
            color: colorTexto,
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 7,
            ),
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _guardarEdicionTabla(),
          onTapOutside: (_) => _guardarEdicionTabla(),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: () => _iniciarEdicionTabla(
        fila,
        columna,
        valor,
      ),
      child: Center(
        child: Text(
          texto,
          style: TextStyle(
            color: colorTexto,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
    );
  }

  Widget _filaTabla(
    int fila,
    double ley,
    double resultado,
    double? pepa,
  ) {
    final fondo =
        _colorFila(ley);

    final separador =
        ley == 97 ||
        ley == 85 ||
        ley == 80 ||
        ley == 70;

    final colorTexto =
        _colorTextoLey(ley);

    final String resultadoTexto =
        (_cotizacionAplicada <= 0 ||
                _tipoCambioAplicado <= 0)
            ? '-'
            : _formatearNumeroTabla(resultado);

    final String pepaTexto =
        (_cotizacionAplicada <= 0 ||
                _tipoCambioAplicado <= 0 ||
                pepa == null)
            ? '-'
            : _formatearNumeroTabla(pepa);

    final iluminada =
        _leyConHover == fila ||
        _leySeleccionada == fila;

    final fondoIluminado = _colorFilaIluminada(ley);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() {
          _leyConHover = fila;
        });
      },
      onExit: (_) {
        if (_leyConHover == fila) {
          setState(() {
            _leyConHover = null;
          });
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() {
            _leySeleccionada = fila;
            _leyParaRegistro = ley;
          });
        },
        child: AnimatedContainer(
          height: 48,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          decoration:
              BoxDecoration(
            color: iluminada ? fondoIluminado : fondo,

            border: Border(
              bottom: BorderSide(
                color: separador
                    ? const Color(
                        0xFFE1B84A,
                      )
                    : const Color(
                        0x3DD4AF37,
                      ),

                width:
                    separador
                        ? 2.8
                        : 0.6,
              ),
            ),
          ),

          child: Row(
        children: [
          Expanded(
            flex: 1,

            child: _celdaTabla(
              fila: fila,
              columna: 'ley',
              valor: ley,
              texto: _formatearNumeroTabla(ley),
              colorTexto: colorTexto,
            ),
          ),

          Expanded(
            flex: 2,

            child: _celdaTabla(
              fila: fila,
              columna: 'precio',
              valor: resultado,
              texto: resultadoTexto,
              colorTexto: colorTexto,
            ),
          ),

          Expanded(
            flex: 1,

            child: _celdaTabla(
              fila: fila,
              columna: 'pepa',
              valor: pepa ?? 0,
              texto: pepaTexto,
              colorTexto: colorTexto,
            ),
          ),
        ],
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // PANEL RECIBO
  // ==========================================================

  Widget _reciboPanel() {
    return Container(
      decoration:
          BoxDecoration(
        color:
            const Color(0xFF15100D),

        borderRadius:
            BorderRadius.circular(
          16,
        ),

        border: Border.all(
          color:
              const Color(0xFFD4AF37),

          width: 1.5,
        ),
      ),

      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment
                .stretch,

        children: [
          _tituloPanel(
            'GENERAR RECIBO',
          ),

          Expanded(
            child:
                _contenidoRecibo(),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // PANEL RECIBO VERTICAL
  // ==========================================================

  Widget _reciboPanelVertical() {
    return Container(
      width: double.infinity,

      decoration:
          BoxDecoration(
        color:
            const Color(0xFF15100D),

        borderRadius:
            BorderRadius.circular(
          16,
        ),

        border: Border.all(
          color:
              const Color(0xFFD4AF37),

          width: 1.5,
        ),
      ),

      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment
                .stretch,

        children: [
          _tituloPanel(
            'GENERAR RECIBO',
          ),

          _contenidoReciboVertical(),
        ],
      ),
    );
  }

  // ==========================================================
  // CONTENIDO RECIBO HORIZONTAL
  //
  // AQUÍ ESTÁ EL CAMBIO PRINCIPAL:
  //
  // - Campos compactos.
  // - Botones más bajos.
  // - La LISTA DE OPERACIONES ocupa todo el espacio
  //   disponible.
  // ==========================================================

  Widget _contenidoRecibo() {
    if (_modoCalculadora) {
      return _contenidoCalculadora(
        expandirHistorial: true,
      );
    }

    return Padding(
      padding:
          const EdgeInsets.fromLTRB(
        16,
        12,
        16,
        14,
      ),

      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.stretch,

        children: [

          _selectorModo(),

          const SizedBox(
            height: 10,
          ),

          // --------------------------------------------------
          // PESO
          // --------------------------------------------------

          _campo(
            'PESO (GRAMOS)',
            'Ej.: 5,25',
            pesoController,
            compacto: true,
          ),

          const SizedBox(
            height: 7,
          ),

          // --------------------------------------------------
          // PRECIO
          // --------------------------------------------------

          _campo(
            'PRECIO POR GRAMO',
            'Ej.: 1978',
            precioController,
            compacto: true,
          ),

          const SizedBox(
            height: 8,
          ),

          // --------------------------------------------------
          // AGREGAR COMPRA
          // --------------------------------------------------

          SizedBox(
            height: 46,

            child:
                ElevatedButton.icon(
              onPressed:
                  _agregarCompra,

              icon: const Icon(
                Icons.add,
                size: 22,
              ),

              label: const Text(
                'AGREGAR COMPRA',

                style:
                    TextStyle(
                  fontWeight:
                      FontWeight.bold,

                  fontSize: 17,
                ),
              ),

              style:
                  ElevatedButton.styleFrom(
                backgroundColor:
                    const Color.fromARGB(255, 10, 145, 44),

                foregroundColor:
                    Colors.white,

                padding:
                    EdgeInsets.zero,

                shape:
                    RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(
                    10,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(
            height: 8,
          ),

          // --------------------------------------------------
          // ADELANTO
          // --------------------------------------------------

          _campo(
            'ADELANTO',
            'Ej.: 5000',
            adelantoController,
            compacto: true,
          ),

          const SizedBox(
            height: 8,
          ),

          // --------------------------------------------------
          // RESTAR ADELANTO
          // --------------------------------------------------

          SizedBox(
            height: 46,

            child:
                ElevatedButton.icon(
              onPressed:
                  _restarAdelanto,

              icon: const Icon(
                Icons.remove,
                size: 22,
              ),

              label: const Text(
                'RESTAR ADELANTO',

                style:
                    TextStyle(
                  fontWeight:
                      FontWeight.bold,

                  fontSize: 17,
                ),
              ),

              style:
                  ElevatedButton.styleFrom(
                backgroundColor:
                    const Color.fromARGB(255, 181, 12, 12),

                foregroundColor:
                    Colors.white,

                padding:
                    EdgeInsets.zero,

                shape:
                    RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(
                    10,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(
            height: 10,
          ),

          // ==================================================
          // LISTA DE OPERACIONES
          //
          // ESTA ES LA PRIORIDAD.
          //
          // Expanded hace que ocupe TODO el espacio libre
          // del panel.
          // ==================================================

          Expanded(
            child:
                _listaOperaciones(),
          ),

          const SizedBox(
            height: 10,
          ),

          // --------------------------------------------------
          // TOTAL
          // --------------------------------------------------

          _totalCuenta(),

          const SizedBox(
            height: 10,
          ),

          // --------------------------------------------------
          // BOTONES FINALES
          // --------------------------------------------------

          Row(
            children: [
              Expanded(
                child:
                    _botonNuevaCuenta(),
              ),

              if (!widget.mobile) ...[
                const SizedBox(
                  width: 8,
                ),
                Expanded(
                  child:
                      _botonImprimir(),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // LISTA DE OPERACIONES
  //
  // CADA OPERACIÓN SE MUESTRA COMPLETA.
  //
  // Si hay más operaciones que espacio disponible,
  // aparece scroll vertical DENTRO de este cuadro.
  // ==========================================================

  Widget _listaOperaciones() {
    if (_operaciones.isEmpty) {
      return Container(
        alignment:
            Alignment.center,

        decoration:
            BoxDecoration(
          color:
              const Color(
            0xFF211712,
          ),

          borderRadius:
              BorderRadius.circular(
            10,
          ),

          border:
              Border.all(
            color:
                const Color(
              0x3DD4AF37,
            ),
          ),
        ),

        child: const Text(
          'No hay operaciones todavía',

          style:
              TextStyle(
            color:
                Colors.white54,

            fontSize: 17,
          ),
        ),
      );
    }

    return Container(
      constraints:
          const BoxConstraints(
        minHeight: 80,
      ),

      decoration:
          BoxDecoration(
        color:
            const Color(
          0xFF211712,
        ),

        borderRadius:
            BorderRadius.circular(
          10,
        ),

        border:
            Border.all(
          color:
              const Color(
            0x3DD4AF37,
          ),
        ),
      ),

      child: ClipRRect(
        borderRadius:
            BorderRadius.circular(
          10,
        ),

        child:
            ListView.builder(
          controller: _operacionesController,
          padding:
              const EdgeInsets.symmetric(
            vertical: 3,
          ),

          itemCount:
              _operaciones.length,

          itemBuilder:
              (
            context,
            index,
          ) {
            final operacion =
                _operaciones[index];

            final esCompra =
                operacion.tipo ==
                    'COMPRA';

            return Container(
              constraints:
                  const BoxConstraints(
                minHeight: 58,
              ),

              padding:
                  const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),

              decoration:
                  BoxDecoration(
                border:
                    Border(
                  bottom:
                      BorderSide(
                    color:
                        const Color(
                      0x3DD4AF37,
                    ),
                  ),
                ),
              ),

              child: Row(
                crossAxisAlignment:
                    CrossAxisAlignment.center,

                children: [

                  // ------------------------------------------
                  // ICONO
                  // ------------------------------------------

                  Icon(
                    esCompra
                        ? Icons
                            .add_circle
                        : Icons
                            .remove_circle,

                    color: const Color(0xFFC7A85B),

                      size: 26,
                  ),

                  const SizedBox(
                    width: 7,
                  ),

                  // ------------------------------------------
                  // INFORMACIÓN
                  // ------------------------------------------

                  Expanded(
                    child:
                        Column(
                      mainAxisSize:
                          MainAxisSize.min,

                      crossAxisAlignment:
                          CrossAxisAlignment.start,

                      children: [

                        Text(
                          esCompra
                              ? 'COMPRA ${index + 1}'
                              : 'ADELANTO',

                          maxLines: 1,

                          overflow:
                              TextOverflow
                                  .ellipsis,

                          style: const TextStyle(
                              color: Color(0xFFE8D7A8),

                              fontWeight:
                                  FontWeight.bold,

                              fontSize: 15,

                              letterSpacing: 0.3,

                              height: 1.2,
                          ),
                        ),

                        if (esCompra)
                          Text(
                            '${_formatearNumeroOperacion(operacion.peso)} g. × '
                            '${_formatearNumeroOperacion(operacion.precio)} Bs.',

                            maxLines: 1,

                            overflow:
                                TextOverflow
                                    .ellipsis,

                            style:
                                const TextStyle(
                              color:
                                  Color(0xFFF2EFE8),

                              fontWeight:
                                  FontWeight.w500,

                              fontSize: 16,

                              height: 1.2,
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(
                    width: 5,
                  ),

                  // ------------------------------------------
                  // IMPORTE
                  // ------------------------------------------

                  Text(
                    esCompra
                        ? '+ ${_formatearNumeroOperacion(operacion.importe)}'
                        : '- ${_formatearNumeroOperacion(operacion.importe)}',

                    maxLines: 1,

                    style:
                        TextStyle(
                      color:
                          esCompra
                              ? const Color(0xFF78B89A)
                              : const Color(0xFFD18A82),

                      fontWeight:
                          FontWeight.w700,

                      fontSize: 17,

                      height: 1.2,
                    ),
                  ),

                  // ------------------------------------------
                  // ELIMINAR
                  // ------------------------------------------

                  SizedBox(
                    width: 34,
                    height: 34,

                    child:
                        IconButton(
                      padding:
                          EdgeInsets.zero,

                      tooltip:
                          'Eliminar operación',

                      onPressed: () {
                        _eliminarOperacion(
                          index,
                        );
                      },

                      icon:
                          const Icon(
                        Icons.delete_outline,

                        color:
                            Color(0xFFC7A85B),

                        size: 19,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _selectorModo() {
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.calculate, size: 21),
        label: const Text(
          'CALCULADORA ACTIVA',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFD4AF37),
          side: const BorderSide(color: Color(0xFFD4AF37)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  Widget _contenidoCalculadora({
    required bool expandirHistorial,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _pantallaCalculadora(),
          const SizedBox(height: 12),
          Expanded(child: _tecladoCalculadora()),
          if (_resultadoCalculadoraConfirmado) ...[
            const SizedBox(height: 12),
            _totalCalculadoraWidget(),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _botonNuevaCuenta()),
              if (!widget.mobile) ...[
                const SizedBox(width: 8),
                Expanded(child: _botonImprimir()),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String get _expresionCalculadora {
    final partes = <String>[..._tokensVisuales];

    if (_entradaCalculadora.isNotEmpty) {
      partes.add(_formatearEntradaConMiles(_entradaCalculadora));
    }

    return partes.join(' ');
  }

  String _simboloOperador(String? operador) {
    if (operador == null) return '';
    if (operador == '*') return String.fromCharCode(0x00D7);
    if (operador == '/') return String.fromCharCode(0x00F7);
    return operador;
  }

  String get _lineaInferiorCalculadora {
    if (_resultadoCalculadoraConfirmado) {
      return _formatearBolivianos(_resultadoAcumuladoCalculadora);
    }

    final tokensSegmento =
        _tokensVisuales.skip(_inicioTokensSegmentoActual).toList();

    final partes = <String>[];

    if (_bridgeValorMostrado != null) {
      partes.add(_formatearNumeroOperacion(_bridgeValorMostrado!));
    }

    partes.addAll(tokensSegmento);

    if (_entradaCalculadora.isNotEmpty) {
      partes.add(_formatearEntradaConMiles(_entradaCalculadora));
    }

    return partes.isEmpty ? '0' : partes.join(' ');
  }

  Widget _pantallaCalculadora() {
    final expresion = _expresionCalculadora;
    final valorPantalla = _resultadoCalculadoraConfirmado
        ? _formatearBolivianos(_totalCalculadora)
        : _lineaInferiorCalculadora;

    return Container(
      constraints: const BoxConstraints(minHeight: 124),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF17191D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF8E7745), width: 1.5),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Ancho real disponible dentro del contenedor, capturado ANTES
          // de entrar a los SingleChildScrollView (ahí las restricciones
          // de ancho pasan a ser infinitas por ser scrolleables).
          final anchoDisponible = constraints.maxWidth;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 28,
                width: double.infinity,
                child: SingleChildScrollView(
                  controller: _scrollExpresionCalculadora,
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: anchoDisponible),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        expresion.isEmpty ? 'LISTA PARA CALCULAR' : expresion,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          color: Color(0xFFB7BBC2),
                          fontSize: 21,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _resultadoCalculadoraConfirmado
                  ? _montoCalculadora(
                      valorPantalla,
                      fontSize: 44,
                      color: const Color(0xFFF0DCA6),
                    )
                  : SizedBox(
                      height: 56,
                      width: double.infinity,
                      child: SingleChildScrollView(
                        controller: _scrollLineaInferiorCalculadora,
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints:
                              BoxConstraints(minWidth: anchoDisponible),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              valorPantalla,
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                color: Color(0xFFF0DCA6),
                                fontSize: 44,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }

  Widget _montoCalculadora(
    String monto, {
    required double fontSize,
    required Color color,
  }) {
    final partes = monto.split(',');
    final entero = partes.first;
    final decimal = partes.length > 1 ? ',${partes.sublist(1).join(',')}' : '';

    return RichText(
      textAlign: TextAlign.right,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        children: [
          TextSpan(
            text: entero,
            style: TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(
            text: decimal,
            style: TextStyle(
              color: color,
              fontSize: fontSize * .8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tecladoCalculadora() {
    const teclas = [
      ['7', '8', '9', '/'],
      ['4', '5', '6', '*'],
      ['1', '2', '3', '-'],
      ['%', '0', ',', '+'],
      ['LIMPIAR', 'BORRAR', '(', ')', '='],
    ];

    return Column(
      children: teclas.map((fila) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              children: fila.map((tecla) {
                final esIgual = tecla == '=';
                final esLimpiar = tecla == 'LIMPIAR';
                final esBorrar = tecla == 'BORRAR';
                final esAccion = esLimpiar || esBorrar;
                final esParentesis = tecla == '(' || tecla == ')';
                final esOperacion = '/%*+-'.contains(tecla) || esParentesis;
                return Expanded(
                  flex: esIgual ? 2 : 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: SizedBox(
                      height: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => _presionarTeclaCalculadora(tecla),
                        style: ElevatedButton.styleFrom(
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: esIgual
                              ? const Color(0xFFB4944D)
                              : esLimpiar
                                  ? const Color(0xFF6A3028)
                                  : esBorrar
                                      ? const Color(0xFF1F5D6E)
                                      : tecla == ','
                                          ? const Color(0xFF3B3F45)
                                          : esOperacion
                                              ? const Color(0xFF243F55)
                                              : const Color(0xFF252B31),
                          foregroundColor: esIgual
                              ? const Color(0xFF17191D)
                              : esOperacion
                                  ? const Color(0xFFD9E6EF)
                                  : Colors.white,
                          side: esOperacion
                              ? const BorderSide(color: Color(0xFF6E8AA0))
                              : BorderSide.none,
                          elevation: 0,
                          padding: const EdgeInsets.all(4),
                          alignment: Alignment.center,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tecla == '*'
                                ? String.fromCharCode(0x00D7)
                                : tecla == '/'
                                    ? String.fromCharCode(0x00F7)
                                    : tecla,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: esAccion ? 26 : 48,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _totalCalculadoraWidget() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1D2228),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF8E7745)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'TOTAL A PAGAR',
            style: TextStyle(
              color: Color(0xFFD4AF37),
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          _montoCalculadora(
            '${_formatearBolivianos(_totalCalculadora)} Bs.',
            fontSize: 26,
            color: const Color(0xFFD4AF37),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CONTENIDO RECIBO VERTICAL
  //
  // TAMBIÉN SE REDUCE EL ESPACIO DE LOS CAMPOS Y SE DA
  // MÁS ALTURA A LA LISTA.
  // ==========================================================

  Widget _contenidoReciboVertical() {
    if (_modoCalculadora) {
      return _contenidoCalculadora(
        expandirHistorial: false,
      );
    }

    return Padding(
      padding:
          const EdgeInsets.all(16),

      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.stretch,

        children: [

          _selectorModo(),

          const SizedBox(
            height: 10,
          ),

          _campo(
            'PESO (GRAMOS)',
            'Ej.: 5.25',
            pesoController,
            compacto: true,
          ),

          const SizedBox(
            height: 8,
          ),

          _campo(
            'PRECIO POR GRAMO',
            'Ej.: 1978',
            precioController,
            compacto: true,
          ),

          const SizedBox(
            height: 8,
          ),

          SizedBox(
            height: 48,

            child:
                ElevatedButton.icon(
              onPressed:
                  _agregarCompra,

              icon:
                  const Icon(
                Icons.add,
                size: 23,
              ),

              label:
                  const Text(
                'AGREGAR COMPRA',

                style:
                    TextStyle(
                  fontWeight:
                      FontWeight.bold,

                  fontSize: 18,
                ),
              ),

              style:
                  ElevatedButton.styleFrom(
                backgroundColor:
                    const Color.fromARGB(255, 10, 145, 44),

                foregroundColor:
                    Colors.white,

                padding:
                    EdgeInsets.zero,

                shape:
                    RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(
                    10,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(
            height: 8,
          ),

          _campo(
            'ADELANTO',
            'Ej.: 5000',
            adelantoController,
            compacto: true,
          ),

          const SizedBox(
            height: 8,
          ),

          SizedBox(
            height: 48,

            child:
                ElevatedButton.icon(
              onPressed:
                  _restarAdelanto,

              icon:
                  const Icon(
                Icons.remove,
                size: 23,
              ),

              label:
                  const Text(
                'RESTAR ADELANTO',

                style:
                    TextStyle(
                  fontWeight:
                      FontWeight.bold,

                  fontSize: 18,
                ),
              ),

              style:
                  ElevatedButton.styleFrom(
                backgroundColor:
                    const Color.fromARGB(255, 181, 12, 12),

                foregroundColor:
                    Colors.white,

                padding:
                    EdgeInsets.zero,

                shape:
                    RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(
                    10,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(
            height: 12,
          ),

          // ==================================================
          // LISTA MÁS GRANDE EN VERTICAL
          // ==================================================

          SizedBox(
            height: 360,

            child:
                _listaOperaciones(),
          ),

          const SizedBox(
            height: 12,
          ),

          _totalCuenta(),

          const SizedBox(
            height: 12,
          ),

          Row(
            children: [
              Expanded(
                child:
                    _botonNuevaCuenta(),
              ),

              if (!widget.mobile) ...[
                const SizedBox(
                  width: 10,
                ),
                Expanded(
                  child:
                      _botonImprimir(),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // TOTAL DE CUENTA
  // ==========================================================

  Widget _totalCuenta() {
    final total =
        _saldoCuenta;

    final double valorMostrar =
        total < 0 ? 0.0 : total;

    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 8,
      ),

      decoration:
          BoxDecoration(
        color:
            const Color(
          0xFF211712,
        ),

        borderRadius:
            BorderRadius.circular(
          10,
        ),

        border:
            Border.all(
          color:
              const Color(
            0xFFD4AF37,
          ),
        ),
      ),

      child: Row(
        mainAxisAlignment:
            MainAxisAlignment
                .spaceBetween,

        children: [
          const Text(
            'TOTAL A PAGAR',

            style:
                TextStyle(
              color:
                  Color(
                0xFFD4AF37,
              ),

              fontWeight:
                  FontWeight.w900,

              fontSize: 22,
            ),
          ),

          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text:
                      '${_formatearBolivianos(valorMostrar).split(',').first},',
                  style: const TextStyle(
                    color: Color(0xFFD4AF37),
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                  ),
                ),
                TextSpan(
                  text:
                      '${_formatearBolivianos(valorMostrar).split(',').last} Bs.',
                  style: const TextStyle(
                    color: Color(0xFFD4AF37),
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // BOTÓN NUEVA CUENTA
  // ==========================================================

  Widget _botonNuevaCuenta() {
    return SizedBox(
      height: 52,

      child:
          OutlinedButton.icon(
        onPressed:
            _nuevaCuenta,

        icon:
            const Icon(
          Icons.restart_alt,
          size: 23,
        ),

        label:
            const Text(
          'NUEVA CUENTA',

          style:
              TextStyle(
            fontWeight:
                FontWeight.bold,

            fontSize: 15,
          ),
        ),

        style:
            OutlinedButton.styleFrom(
          foregroundColor:
              const Color(
            0xFFD4AF37,
          ),

          side:
              const BorderSide(
            color:
                Color(
              0xFFD4AF37,
            ),

            width: 1.5,
          ),

          padding:
              EdgeInsets.zero,

          shape:
              RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(
              10,
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // BOTÓN IMPRIMIR
  // ==========================================================

  Widget _botonImprimir() {
    return SizedBox(
      height: 52,

      child:
          ElevatedButton.icon(
        onPressed:
            _imprimirRecibo,

        icon:
            const Icon(
          Icons.print,
          size: 24,
        ),

        label:
            const Text(
          'IMPRIMIR RECIBO',

          style:
              TextStyle(
            fontWeight:
                FontWeight.bold,

            fontSize: 16,
          ),
        ),

        style:
            ElevatedButton.styleFrom(
          backgroundColor:
              const Color(
            0xFFD4AF37,
          ),

          foregroundColor:
              Colors.black,

          padding:
              EdgeInsets.zero,

          shape:
              RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(
              10,
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // IMPRESIÓN DE CUENTA COMPLETA
  // ==========================================================

  // ==========================================================
  // IMPRESIÓN DE CUENTA COMPLETA
  //
  // FORMATO COMPACTO:
  // - Sin espacios entre operaciones.
  // - Descripción a la izquierda.
  // - Importe alineado a la derecha.
  // - COMPRA y ADELANTO quedan consecutivos.
  // ==========================================================

// ============================================================
// IMPRESIÓN DE CUENTA COMPLETA
//
// FORMATO:
// - Letra más grande en altura.
// - ANCHO NORMAL para conservar el interletrado.
// - Operaciones alineadas izquierda/derecha.
// - Sin espacios innecesarios entre operaciones.
// ============================================================

  Future<void> _imprimirRecibo() async {
    const imprimirCalculadora = true;
    final lineasCalculadora = _historialCalculadora;

    if (!_resultadoCalculadoraConfirmado || lineasCalculadora.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Complete la operación y pulse = antes de imprimir.',
            style: TextStyle(fontSize: 20),
          ),
        ),
      );
      return;
    }

    final total = imprimirCalculadora ? _totalCalculadora : _saldoCuenta;
    final ahora = DateTime.now();
    final fecha = '${ahora.day.toString().padLeft(2, '0')}/'
        '${ahora.month.toString().padLeft(2, '0')}/${ahora.year}';
    final hora = '${ahora.hour.toString().padLeft(2, '0')}:'
        '${ahora.minute.toString().padLeft(2, '0')}';

    final datos = <int>[];

    // ----------------------------------------------------------
    // INICIALIZAR IMPRESORA
    // ----------------------------------------------------------
    datos.addAll([0x1B, 0x40]); // reset
    datos.addAll([0x1B, 0x4D, 0x01]); // Font B (64 columnas)

    const int ancho = 64;

    // GS ! n = (magnificacionAncho << 4) | magnificacionAlto, cada una 0-7.
    // Solo tocamos el ALTO para agrandar texto: así cada caracter sigue
    // ocupando el mismo espacio horizontal y las 64 columnas siguen
    // cuadrando (nada de saltos raros). El tamaño "título" agranda ambas
    // dimensiones porque es texto corto y centrado.
    const int tamanoNormal = 0x00;
    const int tamanoAlto = 0x11;   // ahora alto x2, ancho x2
    const int tamanoTitulo = 0x11; // ahora ancho x2, alto x2

    void negrita(bool activar) =>
        datos.addAll([0x1B, 0x45, activar ? 0x01 : 0x00]);
    void tamano(int n) => datos.addAll([0x1D, 0x21, n]);
    void alinear(int codigo) => datos.addAll([0x1B, 0x61, codigo]);

    void textoNormal(String contenido,
        {bool negritaTexto = false, int alineacion = 0}) {
      negrita(negritaTexto);
      tamano(tamanoNormal);
      alinear(alineacion);
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      negrita(false);
    }

    void textoAlto(String contenido,
        {bool negritaTexto = false, int alineacion = 0}) {
      negrita(negritaTexto);
      tamano(tamanoAlto);
      alinear(alineacion);
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      tamano(tamanoNormal);
      negrita(false);
    }

    void textoFecha(String contenido) {
      negrita(false);
      datos.addAll([0x1D, 0x21, 0x01]); // alto x2, ancho x1
      alinear(0); // izquierda
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      tamano(tamanoNormal);
    }

    void textoTitulo(String contenido,
        {bool negritaTexto = true, int alineacion = 1}) {
      negrita(negritaTexto);
      tamano(tamanoTitulo);
      alinear(alineacion);
      datos.addAll(contenido.codeUnits);
      datos.add(0x0A);
      tamano(tamanoNormal);
      negrita(false);
    }

  void operacionCalculadora(
      String signo,
      String numero, {
      bool negritaTexto = true,
    }) {
    negrita(negritaTexto);
    tamano(tamanoAlto); // 0x11 = ancho x2 + alto x2
    alinear(0);

    const int anchoLogico = 32;

    // Espacio reservado para el signo.
    const int anchoSigno = 2;

    // Buscamos el número más largo de todas las operaciones
    final numeros = lineasCalculadora.map(
      (linea) => _formatearNumeroOperacion(linea.valor),
    );

    final int longitudMaxima = numeros.fold<int>(
      0,
      (maximo, actual) =>
          actual.length > maximo ? actual.length : maximo,
    );

    // El número queda alineado a la derecha.
    final numeroAlineado = numero.padLeft(
      longitudMaxima,
    );

    // Construimos:
    //
    // +  23
    // - 1222
    // *  45
    //
    final texto = '$signo $numeroAlineado';

    // Seguridad para no superar las 32 columnas lógicas.
    final textoFinal = texto.length > anchoLogico
        ? texto.substring(0, anchoLogico)
        : texto;

    datos.addAll(textoFinal.codeUnits);
    datos.add(0x0A);

    tamano(tamanoNormal);
    negrita(false);
  }

    void lineaCompleta() {
      negrita(false);
      tamano(tamanoNormal);
      alinear(0);
      datos.addAll(List<int>.filled(ancho, '='.codeUnitAt(0)));
      datos.add(0x0A);
    }

    void espacioPequeno() {
      // ESC J n -> avanza el papel n/180 pulgadas sin imprimir línea nueva.
      // Un salto de línea completo dejaría un hueco grande porque el texto
      // está en tamaño doble; esto es un espacio chico y controlado.
      datos.addAll([0x1B, 0x4A, 20]);
    }

    // Izquierda + derecha en tamaño "alto" (más legible) sin tocar el
    // ancho, así el padding de columnas sigue siendo válido.
    void operacionDerecha(String izquierda, String derecha,
        {bool negritaTexto = true}) {
      negrita(negritaTexto);
      tamano(tamanoAlto); // 0x11 = ancho x2 + alto x2
      alinear(0);

      // Con ancho x2, las 64 columnas físicas equivalen
      // aproximadamente a 32 caracteres lógicos.
      const int anchoLogico = 32;

      final maxIzquierda = anchoLogico - derecha.length - 1;

      String textoIzquierda = izquierda;

      if (textoIzquierda.length > maxIzquierda) {
        textoIzquierda = textoIzquierda.substring(
          0,
          maxIzquierda.clamp(0, textoIzquierda.length),
        );
      }

      final espacios =
          anchoLogico - textoIzquierda.length - derecha.length;

      datos.addAll(textoIzquierda.codeUnits);

      datos.addAll(
        List<int>.filled(
          espacios > 0 ? espacios : 0,
          0x20,
        ),
      );

      datos.addAll(derecha.codeUnits);
      datos.add(0x0A);

      tamano(tamanoNormal);
      negrita(false);
    }

    // ----------------------------------------------------------
    // ENCABEZADO
    // ----------------------------------------------------------
    lineaCompleta();
    textoTitulo('NOTA DE PAGO');
    lineaCompleta();
    textoFecha('FECHA: $fecha $hora');

    if (imprimirCalculadora) {
      bool esTokenOperador(String token) {
        return token == '+' ||
            token == '-' ||
            token == String.fromCharCode(0x00D7) ||
            token == String.fromCharCode(0x00F7);
      }

      String tokenParaImpresion(String operador) {
        if (operador == String.fromCharCode(0x00D7)) return 'x';
        if (operador == String.fromCharCode(0x00F7)) {
          return String.fromCharCode(0xF6);
        }
        return operador;
      }

      final tokens = _tokensVisuales;
      String prefijoParentesis = '';
      String? operadorPendiente;
      int idx = 0;

      while (idx < tokens.length) {
        final token = tokens[idx];

        if (token == '(') {
          prefijoParentesis += '(';
          idx++;
          continue;
        }

        if (esTokenOperador(token)) {
          operadorPendiente = token;
          idx++;
          continue;
        }

        // El token es un número: buscamos si le siguen paréntesis de cierre.
        String sufijo = '';
        int mira = idx + 1;
        while (mira < tokens.length && tokens[mira] == ')') {
          sufijo += ')';
          mira++;
        }

        final izquierda = operadorPendiente != null
            ? '${tokenParaImpresion(operadorPendiente)} '
            : '';

        operacionDerecha('', '$izquierda$prefijoParentesis$token$sufijo');
        espacioPequeno();

        prefijoParentesis = '';
        operadorPendiente = null;
        idx = mira;
      }
    }

    // ----------------------------------------------------------
    // TOTAL FINAL
    // ----------------------------------------------------------
    lineaCompleta();
    operacionDerecha(
      'TOTAL A PAGAR',
      '= ${_formatearBolivianos(total < 0 ? 0.0 : total)} Bs.',
    );
    lineaCompleta();
    textoTitulo('CANCELADO');
    lineaCompleta();

    datos.addAll([0x0A, 0x0A, 0x0A, 0x0A, 0x0A]);
    datos.addAll([0x1D, 0x56, 0x01]); // corte de papel

    final resultado = await _directprint.print(
      impresora,
      'Nota de Pago',
      Uint8List.fromList(datos),
    );

    if (!mounted) return;

    if (resultado == 'OK') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✓ Recibo enviado directamente a la Epson',
              style: TextStyle(fontSize: 20)),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de impresión: $resultado',
              style: const TextStyle(fontSize: 20)),
        ),
      );
    }
  }

  // ==========================================================
  // TÍTULO PANEL
  // ==========================================================

  Widget _tituloPanel(
    String texto,
  ) {
    return Container(
      width: double.infinity,

      padding:
          const EdgeInsets.symmetric(
        vertical: 8,
        horizontal: 16,
      ),

      decoration:
          const BoxDecoration(
        color:
            Color(0xFFD4AF37),

        borderRadius:
            BorderRadius.vertical(
          top:
              Radius.circular(14),
        ),
      ),

      child: Text(
        texto,

        textAlign:
            TextAlign.center,

        style:
            const TextStyle(
          color:
              Colors.black,

          fontWeight:
              FontWeight.w900,

          fontSize: 19,
        ),
      ),
    );
  }

  // ==========================================================
  // CAMPO
  //
  // CAMBIO:
  // compacto = true reduce la altura de los TextField.
  // Esto permite que la lista de operaciones tenga más espacio.
  // ==========================================================

  Widget _campo(
    String titulo,
    String hint,
    TextEditingController controller, {
    bool actualizar = false,
    bool compacto = false,
  }) {
    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.start,

      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            titulo,
            maxLines: 1,
            style:
                TextStyle(
              color:
                  const Color(
                0xFFD4AF37,
              ),

              fontWeight:
                  FontWeight.bold,

              fontSize:
                  compacto
                      ? 16
                      : 20,
            ),
          ),
        ),

        SizedBox(
          height:
              compacto
                  ? 4
                  : 7,
        ),

        SizedBox(
          height:
              compacto
                  ? 48
                  : null,

          child:
              TextField(
            controller:
                controller,
            inputFormatters: [FormateadorDecimalComa()],
            onChanged: actualizar
                ? (_) {
                    setState(() {});
                  }
                : null,

            style:
                TextStyle(
              color:
                  Colors.white,

              fontSize:
                  compacto
                      ? 18
                      : 20,
            ),

            keyboardType:
                const TextInputType
                    .numberWithOptions(
              decimal: true,
            ),

            textAlignVertical:
                TextAlignVertical
                    .center,

            decoration:
                InputDecoration(
              hintText:
                  hint,

              hintStyle:
                  TextStyle(
                color:
                    Colors.white54,

                fontSize:
                    compacto
                        ? 17
                        : 20,
              ),

              filled: true,

              fillColor:
                  const Color(
                0xFF211712,
              ),

              contentPadding:
                  EdgeInsets.symmetric(
                horizontal: 12,
                vertical:
                    compacto
                        ? 8
                        : 14,
              ),

              border:
                  OutlineInputBorder(
                borderRadius:
                    BorderRadius.circular(
                  9,
                ),
              ),

              enabledBorder:
                  const OutlineInputBorder(
                borderSide:
                    BorderSide(
                  color:
                      Color(
                    0xFFD4AF37,
                  ),
                ),
              ),

              focusedBorder:
                  const OutlineInputBorder(
                borderSide:
                    BorderSide(
                  color:
                      Color(
                    0xFFFFD700,
                  ),

                  width: 2,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
