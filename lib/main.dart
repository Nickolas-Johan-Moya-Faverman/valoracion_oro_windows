import 'dart:math';
import 'dart:typed_data';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:directprint/directprint.dart';
import 'package:window_manager/window_manager.dart';
import 'package:http/http.dart' as http;

import 'gold_api_key.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();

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
            isPortrait ? 'assets/imagev.jpg' : 'assets/imageh.jpg',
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

class _PrincipalPageState
    extends State<PrincipalPage> {

  static const MethodChannel _tecladoTactilWindows = MethodChannel(
    'valoracion_oro_windows/touch_keyboard',
  );

  // Se pasa al compilar con --dart-define=GOLD_API_KEY=... y nunca se guarda
  // en el código fuente. Para una versión comercial, la llamada debe pasar
  // por un servidor propio para que la clave no pueda extraerse del ejecutable.
  static const String _goldApiKey = String.fromEnvironment(
    'GOLD_API_KEY',
    defaultValue: goldApiKey,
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
  final List<OperacionCalculadora> _operacionesCalculadora = [];
  String _entradaCalculadora = '';
  bool _resultadoCalculadoraConfirmado = false;
  final ScrollController _historialCalculadoraController =
      ScrollController();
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
    if (_entradaCalculadora.isEmpty) return _operacionesCalculadora;

    return [
      ..._operacionesCalculadora,
      OperacionCalculadora(valor: _numero(_entradaCalculadora)),
    ];
  }

  double get _totalCalculadora {
    return _resumenCalculadora.total;
  }

  /// Evalúa primero multiplicaciones y divisiones. Cada grupo resultante se
  /// clasifica como compra o adelanto según el signo que lo precede.
  ({double total, double compras, double adelantos}) get _resumenCalculadora {
    final lineas = _lineasCalculadora;
    if (lineas.isEmpty) {
      return (total: 0, compras: 0, adelantos: 0);
    }

    double total = 0;
    double compras = 0;
    double adelantos = 0;
    int index = 0;

    while (index < lineas.length) {
      final operadorQuePrecede =
          index == 0 ? '+' : (lineas[index - 1].operador ?? '+');
      double termino = lineas[index].valor;

      // Forma un término completo, por ejemplo 5 * 8 / 2, antes de aplicar
      // el + o - que lo conecta con el resto de la cuenta.
      while (index < lineas.length - 1 &&
          (lineas[index].operador == '*' ||
              lineas[index].operador == '/')) {
        final siguiente = lineas[index + 1].valor;
        if (lineas[index].operador == '*') {
          termino *= siguiente;
        } else if (siguiente != 0) {
          termino /= siguiente;
        }
        index++;
      }

      if (operadorQuePrecede == '-') {
        total -= termino;
        adelantos += termino;
      } else {
        total += termino;
        compras += termino;
      }

      index++;
    }

    return (total: total, compras: compras, adelantos: adelantos);
  }

  // ==========================================================
  // VALORES APLICADOS
  // ==========================================================

  double _cotizacionAplicada = 0;
  double _tipoCambioAplicado = 0;
  double? _cotizacionBid;
  double? _cotizacionAsk;
  DateTime? _fechaCotizacion;
  bool _consultandoGuiaOro = true;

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
    // Una consulta al abrir la aplicación conserva la guía actualizada sin
    // agotar las 100 consultas mensuales del plan gratuito.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _actualizarGuiaOro();
    });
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
    _historialCalculadoraController.dispose();
    _operacionesController.dispose();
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

  Future<bool> _guardarRegistroExcel() async {
    try {
      final usuario = Platform.environment['USERPROFILE'];
      final carpetaBase = Directory(
        usuario == null || usuario.isEmpty
            ? Directory.current.path
            : '$usuario${Platform.pathSeparator}Documents',
      );
      final carpetaRegistros = Directory(
        '${carpetaBase.path}${Platform.pathSeparator}Valoracion de Oro',
      );
      await carpetaRegistros.create(recursive: true);

      final archivo = File(
        '${carpetaRegistros.path}${Platform.pathSeparator}base_datos_recibos.csv',
      );
      final esNuevo = !await archivo.exists();
      final ahora = DateTime.now();
      final fecha =
          '${ahora.day.toString().padLeft(2, '0')}/${ahora.month.toString().padLeft(2, '0')}/${ahora.year}';
      final hora =
          '${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')}';
      final total = _modoCalculadora ? _totalCalculadora : _saldoCuenta;
      final onzaUsada = _formatearNumeroOperacion(_cotizacionAplicada);
      final tipoCambioUsado =
          _formatearNumeroOperacion(_tipoCambioAplicado);
      double compras = 0;
      double adelantos = 0;

      if (esNuevo) {
        await archivo.writeAsString(
          '\uFEFFFecha;Hora;Modo;Onza (USD);Tipo de cambio (Bs);Compras (Bs);Adelantos (Bs);Total recibo (Bs)\r\n',
          flush: true,
        );
      }

      if (_modoCalculadora) {
        final resumen = _resumenCalculadora;
        compras = resumen.compras;
        adelantos = resumen.adelantos;
      } else {
        for (final operacion in _operaciones) {
          if (operacion.tipo == 'COMPRA') {
            compras += operacion.importe;
          } else if (operacion.tipo == 'ADELANTO') {
            adelantos += operacion.importe;
          }
        }
      }

      await archivo.writeAsString(
        '$fecha;$hora;${_modoCalculadora ? 'CALCULADORA' : 'NORMAL'};$onzaUsada;$tipoCambioUsado;${_formatearBolivianos(compras)};${_formatearBolivianos(adelantos)};${_formatearBolivianos(total)}\r\n',
        mode: FileMode.append,
        flush: true,
      );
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
      if ('0123456789'.contains(tecla)) {
        if (_resultadoCalculadoraConfirmado) {
          _operacionesCalculadora.clear();
          _entradaCalculadora = '';
          _resultadoCalculadoraConfirmado = false;
        }
        _entradaCalculadora += tecla;
      } else if (tecla == ',') {
        if (_resultadoCalculadoraConfirmado) {
          _operacionesCalculadora.clear();
          _entradaCalculadora = '';
          _resultadoCalculadoraConfirmado = false;
        }
        if (!_entradaCalculadora.contains(',')) {
          _entradaCalculadora += _entradaCalculadora.isEmpty ? '0,' : ',';
        }
      } else if (tecla == '%') {
        if (_entradaCalculadora.isNotEmpty) {
          final operadorAnterior = _operacionesCalculadora.isEmpty
              ? null
              : _operacionesCalculadora.last.operador;
          // En sumas y restas, el porcentaje se calcula sobre el acumulado:
          // 5 + 3 % pasa a ser 5 + 0,15. Para multiplicar o dividir se usa
          // el valor decimal habitual (3 % = 0,03).
          final base = operadorAnterior == '+' || operadorAnterior == '-'
              ? _totalCalculadora
              : 1.0;
          _entradaCalculadora = _formatearNumeroOperacion(
            base * _numero(_entradaCalculadora) / 100,
          );
        }
      } else if (tecla == 'BORRAR') {
        if (_entradaCalculadora.isNotEmpty) {
          _entradaCalculadora = _entradaCalculadora.substring(
            0,
            _entradaCalculadora.length - 1,
          );
        } else if (_operacionesCalculadora.isNotEmpty) {
          _entradaCalculadora = _formatearNumeroOperacion(
            _operacionesCalculadora.removeLast().valor,
          );
        }
      } else if (tecla == 'LIMPIAR') {
        _entradaCalculadora = '';
        _operacionesCalculadora.clear();
        _resultadoCalculadoraConfirmado = false;
      } else if ('+-*/'.contains(tecla)) {
        if (_resultadoCalculadoraConfirmado) {
          // Tras '=', se sigue la cuenta sin perder el historial: el operador
          // nuevo se asigna al último término ya confirmado en vez de
          // reemplazar todo por el resultado. Ej.: 5 * 5 = , - 5 = muestra
          // "5 x 5 - 5" y no "25 - 5", aunque el total sigue siendo 20.
          if (_operacionesCalculadora.isNotEmpty) {
            final ultimo = _operacionesCalculadora.removeLast();
            _operacionesCalculadora.add(
              OperacionCalculadora(valor: ultimo.valor, operador: tecla),
            );
          }
          _entradaCalculadora = '';
          _resultadoCalculadoraConfirmado = false;
        } else if (_entradaCalculadora.isNotEmpty) {
          _operacionesCalculadora.add(
            OperacionCalculadora(
              valor: _numero(_entradaCalculadora),
              operador: tecla,
            ),
          );
          _entradaCalculadora = '';
        }
      } else if (tecla == '=' && _entradaCalculadora.isNotEmpty) {
        _operacionesCalculadora.add(
          OperacionCalculadora(valor: _numero(_entradaCalculadora)),
        );
        _entradaCalculadora = '';
        _resultadoCalculadoraConfirmado = true;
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
    });
  }

  // ==========================================================
  // NUEVA CUENTA
  // ==========================================================

  Future<void> _nuevaCuenta() async {
    _ocultarTecladoTactil();
    if (_operaciones.isEmpty &&
        _operacionesCalculadora.isEmpty &&
        _entradaCalculadora.isEmpty) {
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
        _entradaCalculadora = '';
        _resultadoCalculadoraConfirmado = false;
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

  Future<({double bid, double ask})> _obtenerCotizacionGoldApi() async {
    final respuesta = await http
        .get(
          Uri.parse(
            'https://www.goldapi.io/api/price/XAU/USD?'
            'melt_price=true&currency_info=true&purity=false',
          ),
          headers: {'x-access-token': _goldApiKey},
        )
        .timeout(const Duration(seconds: 12));

    if (respuesta.statusCode != 200) {
      throw Exception('GoldAPI respondió ${respuesta.statusCode}.');
    }

    final datos = jsonDecode(respuesta.body) as Map<String, dynamic>;
    final bid = (datos['bid'] as num?)?.toDouble();
    final ask = (datos['ask'] as num?)?.toDouble();
    if (bid == null || ask == null || bid <= 0 || ask <= 0) {
      throw Exception('GoldAPI no devolvió BID y ASK válidos.');
    }

    return (bid: bid, ask: ask);
  }

  /// Actualiza únicamente el texto de referencia BID/ASK. No modifica los
  /// campos de la tabla ni los valores que se usan en sus cálculos.
  Future<void> _actualizarGuiaOro() async {
    if (_goldApiKey.isEmpty) return;

    try {
      final cotizacion = await _obtenerCotizacionGoldApi();
      if (!mounted) return;
      setState(() {
        _cotizacionBid = cotizacion.bid;
        _cotizacionAsk = cotizacion.ask;
        _fechaCotizacion = DateTime.now();
        _consultandoGuiaOro = false;
      });
    } catch (_) {
      // La guía es informativa; un fallo de red no debe impedir usar la app.
      if (!mounted) return;
      setState(() => _consultandoGuiaOro = false);
    }
  }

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
            child: _modoCalculadora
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
              height: _modoCalculadora ? 690 : 680,
              child: _modoCalculadora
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
            child: _modoCalculadora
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
    return SegmentedButton<bool>(
      segments: [
        ButtonSegment(
          value: false,
          icon: Icon(Icons.table_chart_outlined),
          label: Text('TABLA DE VALORACI${String.fromCharCode(0x00D3)}N'),
        ),
        ButtonSegment(
          value: true,
          icon: Icon(Icons.calculate_outlined),
          label: Text('CALCULADORA'),
        ),
      ],
      selected: {_modoCalculadora},
      onSelectionChanged: (seleccion) {
        // Evita que un TextField de la tabla conserve el foco y active el
        // teclado táctil de Windows al pasar a la calculadora.
        _ocultarTecladoTactil();
        setState(() {
          // Desmonta inmediatamente cualquier editor de celda de la tabla.
          _filaEditando = null;
          _columnaEditando = null;
          _modoCalculadora = seleccion.first;
        });
        if (seleccion.first) {
          // Windows puede procesar la pérdida de foco después del cambio de
          // pestaña; se vuelve a ocultar entonces el panel táctil.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _modoCalculadora) {
              // Mueve el foco a un control no editable de la calculadora.
              _focoCalculadora.requestFocus();
              _ocultarTecladoTactil();
            }
          });
        }
      },
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(
          Size.fromHeight(widget.mobile ? 52 : 68),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: widget.mobile ? 13 : 16,
            fontWeight: FontWeight.bold,
          ),
        ),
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
              'COTIZACIÓN ORO',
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
          _estadoCotizacionOro(),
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

          _estadoCotizacionOro(),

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

  Widget _estadoCotizacionOro() {
    if (_cotizacionBid == null || _cotizacionAsk == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 9),
        child: Text(
          _consultandoGuiaOro
              ? 'GUÍA REFERENCIAL XAU/USD · actualizando cotización…'
              : 'GUÍA REFERENCIAL XAU/USD · cotización no disponible',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFE1B757),
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      );
    }

    final fecha = _fechaCotizacion;
    final hora = fecha == null
        ? ''
        : ' · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Text(
        'COTIZACIÓN ONZA · GoldAPI XAU/USD  •  BID: ${_cotizacionBid!.toStringAsFixed(2)}  ·  '
        'ASK: ${_cotizacionAsk!.toStringAsFixed(2)}$hora',
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Color(0xFFE1B757),
          fontWeight: FontWeight.w600,
          fontSize: 20,
        ),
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

    // 2) Onza y tipo de cambio: mismo tamaño que las operaciones (2x2),
    //    sin negrita.
    textoAltoSinNegrita(
      'ONZA TROY: ${_formatearNumeroOperacion(_numero(cotizacionController.text))} g.',
    );
    textoAltoSinNegrita(
      'TIPO CAMBIO: ${_formatearNumeroOperacion(_numero(tipoCambioController.text))} Bs./USD',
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
      if (ley < 80) break;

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
              child: Text(
                'LEY DE ORO',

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
    final partes = <String>[];
    for (final operacion in _operacionesCalculadora) {
      partes.add(_formatearNumeroOperacion(operacion.valor));
      if (operacion.operador != null) {
        partes.add(
          operacion.operador == '*'
              ? String.fromCharCode(0x00D7)
              : operacion.operador == '/'
                  ? String.fromCharCode(0x00F7)
                  : operacion.operador!,
        );
      }
    }
    if (_entradaCalculadora.isNotEmpty) {
      partes.add(_formatearEntradaConMiles(_entradaCalculadora));
    }
    return partes.join(' ');
  }

  /// A diferencia de _expresionCalculadora (que muestra todo tal cual se
  /// tecleó), esta va colapsando cada grupo de multiplicación/división ya
  /// completo a su resultado. Ej.: "5 x 5 - 6" se muestra aquí como "25 - 6".
  String get _expresionReducida {
    final lineas = _lineasCalculadora;
    if (lineas.isEmpty) return '';

    final partes = <String>[];
    int index = 0;
    bool esPrimero = true;

    while (index < lineas.length) {
      final operadorQuePrecede =
          index == 0 ? '+' : (lineas[index - 1].operador ?? '+');
      double termino = lineas[index].valor;

      while (index < lineas.length - 1 &&
          (lineas[index].operador == '*' || lineas[index].operador == '/')) {
        final siguiente = lineas[index + 1].valor;
        if (lineas[index].operador == '*') {
          termino *= siguiente;
        } else if (siguiente != 0) {
          termino /= siguiente;
        }
        index++;
      }

      if (!esPrimero) {
        partes.add(operadorQuePrecede);
      }
      partes.add(_formatearNumeroOperacion(termino));
      esPrimero = false;

      index++;
    }

    return partes.join(' ');
  }

  Widget _pantallaCalculadora() {
    final expresion = _expresionCalculadora;
    final valorPantalla = _resultadoCalculadoraConfirmado
        ? _formatearBolivianos(_totalCalculadora)
        : (_expresionReducida.isEmpty ? '0' : _expresionReducida);

    return Container(
      constraints: const BoxConstraints(minHeight: 124),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF17191D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF8E7745), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            expresion.isEmpty ? 'LISTA PARA CALCULAR' : expresion,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFB7BBC2),
              fontSize: 21,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          _resultadoCalculadoraConfirmado
              ? _montoCalculadora(
                  valorPantalla,
                  fontSize: 44,
                  color: const Color(0xFFF0DCA6),
                )
              : Text(
                  valorPantalla,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Color(0xFFF0DCA6),
                    fontSize: 44,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ],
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

  Widget _historialCalculadora() {
    final lineas = _lineasCalculadora;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF211712),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x3DD4AF37)),
      ),
      child: lineas.isEmpty
          ? const Center(
              child: Text(
                'Escriba un numero y pulse una operacion',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 17),
              ),
            )
          : ListView.builder(
              controller: _historialCalculadoraController,
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 14),
              itemCount: lineas.length,
              itemBuilder: (context, index) {
                final linea = lineas[index];
                /* final simbolo = switch (linea.operador) {
                  '*' => 'Ã—',
                  '/' => 'Ã·',
                  _ => linea.operador ?? '',
                }; */
                final simbolo =
                    index == lineas.length - 1 && linea.operador == null
                        ? '='
                        : linea.operador == '*'
                            ? 'x'
                            : linea.operador ?? '';

                return Text(
                  '${_formatearNumeroOperacion(linea.valor)} $simbolo',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    height: 1.35,
                  ),
                );
              },
            ),
    );
  }

  Widget _tecladoCalculadora() {
    const teclas = [
      ['7', '8', '9', '/'],
      ['4', '5', '6', '*'],
      ['1', '2', '3', '-'],
      ['%', '0', ',', '+'],
      ['LIMPIAR', 'BORRAR', '='],
    ];

    return Column(
      children: teclas.map((fila) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              children: fila.map((tecla) {
                final esIgual = tecla == '=';
                final esAccion = tecla == 'LIMPIAR' || tecla == 'BORRAR';
                final esOperacion = '/%*+-'.contains(tecla);
                return Expanded(
                  flex: esIgual ? 3 : 1,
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
                              : esAccion
                                  ? const Color(0xFF6A3028)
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
    final lineasCalculadora = _lineasCalculadora;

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

    // ----------------------------------------------------------
    // OPERACIONES
    // No fijamos interlineado manual (el ESC 3 60 que tenías antes):
    // eso dejaba huecos enormes cuando el texto era más chico que ese
    // interlineado fijo. La impresora ajusta sola el alto de línea al
    // tamaño de fuente activo.
    // ----------------------------------------------------------
    if (imprimirCalculadora) {
      for (int index = 0; index < lineasCalculadora.length; index++) {
        final linea = lineasCalculadora[index];
        final numeroTexto = _formatearNumeroOperacion(linea.valor);

        if (index == 0) {
          operacionDerecha('', numeroTexto);
        } else {
          final operadorAnterior = lineasCalculadora[index - 1].operador;
          final simbolo = switch (operadorAnterior) {
            '*' => 'x',
            '/' => String.fromCharCode(0xF6),
            '+' => '+',
            '-' => '-',
            _ => '',
          };
          operacionDerecha('', '$simbolo $numeroTexto');
        }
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
      await _guardarRegistroExcel();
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
        Text(
          titulo,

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
