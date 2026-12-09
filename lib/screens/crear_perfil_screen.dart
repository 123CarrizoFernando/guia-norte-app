import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'terminos_condiciones_dialog.dart';
import 'dashboard_screen.dart';
import 'main_screen.dart';

class CrearPerfilScreen extends StatefulWidget {
  final int usuarioId;

  const CrearPerfilScreen({super.key, required this.usuarioId});

  @override
  State<CrearPerfilScreen> createState() => _CrearPerfilScreenState();
}

class _CrearPerfilScreenState extends State<CrearPerfilScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;

  String _tipoUsuario = 'comercio';
  int _pasoActual =
      0; // 0: Rubro, 1: Datos, 2: Contacto, Horario y Logo, 3: Plan

  final _nombreController = TextEditingController();
  final _actividadEspecificaController = TextEditingController();
  final _descripcionController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _direccionController = TextEditingController();
  final _comprobanteController = TextEditingController();

  // Horario de atención
  String _horaApertura = '08:00';
  String _horaCierre = '20:00';

  int _planSeleccionado = 1;
  String _periodoPago = 'mensual';
  String _metodoPagoSeleccionado = 'Transferencia Bancaria / Alias';

  static const String aliasTransferencia = 'ajeno.buzo.esmere.mp';

  List<dynamic> _categorias = [];
  List<dynamic> _rubros = [];
  List<dynamic> _servicios = [];
  int? _categoriaSeleccionada;
  int? _rubroSeleccionado;
  int? _servicioSeleccionado;

  Uint8List? _imagenBytes;
  String? _logoUrl;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _fetchCategorias();
  }

  TimeOfDay _parsearHora(String valor, TimeOfDay fallback) {
    if (!valor.contains(':')) return fallback;
    final partes = valor.split(':');
    final h = int.tryParse(partes[0]);
    final m = int.tryParse(partes[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h, minute: m);
  }

  String _formatearHora(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _fetchCategorias() async {
    try {
      final response = await http.get(
        Uri.parse(
          'https://guia-norte-backend-q7ah.onrender.com/api/categorias',
        ),
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() => _categorias = json.decode(response.body));
      }
    } catch (e) {
      debugPrint('Error al cargar categorías: $e');
    }
  }

  Future<void> _fetchRubros(int categoriaId) async {
    try {
      final response = await http.get(
        Uri.parse(
          'https://guia-norte-backend-q7ah.onrender.com/api/categorias/$categoriaId/rubros',
        ),
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() => _rubros = json.decode(response.body));
      }
    } catch (e) {
      debugPrint('Error al cargar rubros: $e');
    }
  }

  Future<void> _fetchServicios(int rubroId) async {
    try {
      final response = await http.get(
        Uri.parse(
          'https://guia-norte-backend-q7ah.onrender.com/api/rubros/$rubroId/servicios',
        ),
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        final lista = json.decode(response.body) as List<dynamic>;
        setState(() {
          _servicios = lista;
          if (_servicios.isNotEmpty) {
            _servicioSeleccionado = _servicios.first['id'];
          }
        });
      }
    } catch (e) {
      debugPrint('Error al cargar servicios: $e');
    }
  }

  Future<void> _seleccionarImagen() async {
    final XFile? imagen = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (imagen != null) {
      if (!mounted) return;
      final CroppedFile? imagenRecortada = await ImageCropper().cropImage(
        sourcePath: imagen.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Ajustar Logo',
            toolbarColor: const Color(0xFF0b0f19),
            toolbarWidgetColor: Colors.white,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
          ),
          IOSUiSettings(title: 'Ajustar Logo', aspectRatioLockEnabled: true),
          WebUiSettings(context: context),
        ],
      );

      if (imagenRecortada != null) {
        final bytes = await imagenRecortada.readAsBytes();
        if (!mounted) return;
        setState(() => _imagenBytes = bytes);
      }
    }
  }

  Future<String?> _subirImagenACloudinary() async {
    if (_imagenBytes == null) return null;
    try {
      const cloudName = 'ymlcqawz';
      final url = Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
      );
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = 'guia_norte_preset';

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          _imagenBytes!,
          filename: 'perfil_logo.jpg',
        ),
      );

      final response = await request.send();
      if (response.statusCode == 200) {
        final responseData = await response.stream.toBytes();
        final jsonMap = json.decode(utf8.decode(responseData));
        return jsonMap['secure_url'];
      }
    } catch (e) {
      debugPrint('Error subiendo imagen a Cloudinary: $e');
    }
    return null;
  }

  Future<void> _guardarComoClienteYEntrar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('profesional_id', widget.usuarioId);
    await prefs.setString('rol_usuario', 'cliente');

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const MainScreen(initialIndex: 0),
      ),
      (route) => false,
    );
  }

  bool _validarPasoActual() {
    if (_pasoActual == 0) {
      if (_categoriaSeleccionada == null || _rubroSeleccionado == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Seleccioná una Categoría y un Rubro para continuar.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return false;
      }
    } else if (_pasoActual == 1) {
      if (_nombreController.text.trim().isEmpty ||
          _descripcionController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Completá el nombre y una descripción breve de lo que ofrecés.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return false;
      }
    } else if (_pasoActual == 2) {
      if (_telefonoController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ingresá tu número de WhatsApp para que los clientes puedan contactarte.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return false;
      }
    }
    return true;
  }

  Future<void> _guardarPerfil() async {
    if (_rubroSeleccionado == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor selecciona tu Categoría y Rubro'),
        ),
      );
      return;
    }

    final bool aceptoTerminos = await verificarYAceptarTerminos(
      context,
      forzarMostrar: true,
    );
    if (!aceptoTerminos) return;

    final bool pidePlanPago = _planSeleccionado > 1;
    if (pidePlanPago && _comprobanteController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ingresa el número de comprobante o nombre del titular del pago para verificar tu alta',
          ),
          backgroundColor: Colors.deepOrange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (_imagenBytes != null) {
        _logoUrl = await _subirImagenACloudinary();
      }

      final url = Uri.parse(
        'https://guia-norte-backend-q7ah.onrender.com/api/perfiles',
      );
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'usuario_id': widget.usuarioId,
          'nombre_comercial': _nombreController.text.trim(),
          'descripcion': _descripcionController.text.trim(),
          'telefono_contacto': _telefonoController.text.trim(),
          'direccion': _direccionController.text.trim(),
          'hora_apertura': _horaApertura,
          'hora_cierre': _horaCierre,
          'plan_id': 1,
          'plan_solicitado_id': _planSeleccionado,
          'periodo_pago': _periodoPago,
          'estado_pago': pidePlanPago ? 'pendiente' : 'aprobado',
          'metodo_pago': pidePlanPago ? _metodoPagoSeleccionado : 'Gratis',
          'comprobante_info': _comprobanteController.text.trim(),
          'rubro_id': _rubroSeleccionado,
          'servicio_id': _servicioSeleccionado,
          'actividad_especifica': _actividadEspecificaController.text.trim(),
          'logo_url': _logoUrl,
        }),
      );

      if (response.statusCode == 201) {
        if (!mounted) return;
        if (pidePlanPago) {
          await showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('¡Perfil Creado! Pago en Verificación'),
              content: const Text(
                'Tu perfil ya está creado. Apenas verifiquemos tu transferencia/depósito, te enviaremos una notificación confirmando el alta de tu Plan.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Entendido'),
                ),
              ],
            ),
          );
        }
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => DashboardScreen(usuarioId: widget.usuarioId),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildAyudaBox(String texto) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF90CAF9)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lightbulb_outline,
            color: Color(0xFF0077B6),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                fontSize: 12.5,
                color: Colors.black87,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titulosPasos = [
      'Paso 1 de 4: Tu Especialidad',
      'Paso 2 de 4: Datos del Negocio',
      'Paso 3 de 4: Contacto, Horario y Logo',
      'Paso 4 de 4: Elegí tu Plan',
    ];

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Configurar Cuenta'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '¿Cómo quieres usar Guía del Norte?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tipoUsuario = 'cliente'),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _tipoUsuario == 'cliente'
                            ? Colors.blue.shade50
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _tipoUsuario == 'cliente'
                              ? Colors.blueAccent
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.person_search,
                            size: 32,
                            color: Colors.blueAccent,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Soy Cliente',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Buscar y dejar reseñas',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tipoUsuario = 'comercio'),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _tipoUsuario == 'comercio'
                            ? Colors.blue.shade50
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _tipoUsuario == 'comercio'
                              ? Colors.blueAccent
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.storefront,
                            size: 32,
                            color: Colors.blueAccent,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Ofrezco Servicio',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Negocio / Profesional',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            if (_tipoUsuario == 'cliente') ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.verified_user,
                      size: 48,
                      color: Colors.green,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '¡Listo para explorar y dejar reseñas!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'No necesitas crear un perfil comercial para buscar ni para calificar negocios en Tartagal.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _guardarComoClienteYEntrar,
                        child: const Text('Ir al Inicio'),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // BARRA DE PROGRESO GUIADA
              Text(
                titulosPasos[_pasoActual],
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0077B6),
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (_pasoActual + 1) / 4,
                  minHeight: 8,
                  backgroundColor: Colors.grey.shade200,
                  color: const Color(0xFF00B4D8),
                ),
              ),
              const SizedBox(height: 18),

              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // PASO 1: ESPECIALIDAD
                    if (_pasoActual == 0) ...[
                      _buildAyudaBox(
                        'Elegí la categoría y el rubro donde querés que los vecinos de Tartagal te encuentren.',
                      ),
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Categoría *',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        value: _categoriaSeleccionada,
                        items: _categorias
                            .map(
                              (cat) => DropdownMenuItem<int>(
                                value: cat['id'],
                                child: Text(
                                  cat['nombre'],
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          setState(() {
                            _categoriaSeleccionada = val;
                            _rubroSeleccionado = null;
                            _servicioSeleccionado = null;
                            _rubros = [];
                            _servicios = [];
                          });
                          if (val != null) _fetchRubros(val);
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Rubro Principal *',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        value: _rubroSeleccionado,
                        items: _rubros
                            .map(
                              (rubro) => DropdownMenuItem<int>(
                                value: rubro['id'],
                                child: Text(
                                  rubro['nombre'],
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _rubros.isEmpty
                            ? null
                            : (val) {
                                setState(() {
                                  _rubroSeleccionado = val;
                                  _servicioSeleccionado = null;
                                  _servicios = [];
                                });
                                if (val != null) _fetchServicios(val);
                              },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _actividadEspecificaController,
                        decoration: InputDecoration(
                          labelText:
                              'Actividad Específica / Especialidad (Opcional)',
                          hintText: 'Ej: Tortillas a la parrilla, Reparación de Aires...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],

                    // PASO 2: DATOS DEL NEGOCIO
                    if (_pasoActual == 1) ...[
                      _buildAyudaBox(
                        'Contanos cómo se llama tu negocio u oficio y qué hacés. Una buena descripción genera más consultas.',
                      ),
                      TextFormField(
                        controller: _nombreController,
                        decoration: InputDecoration(
                          labelText: 'Nombre del Negocio / Profesional *',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _descripcionController,
                        maxLines: 4,
                        decoration: InputDecoration(
                          labelText: 'Descripción de lo que ofrecés *',
                          hintText: 'Ej: Atención de lunes a sábado, envíos a domicilio...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],

                    // PASO 3: CONTACTO, HORARIO Y LOGO
                    if (_pasoActual == 2) ...[
                      _buildAyudaBox(
                        'Subí tu logo o foto (opcional), cargá tu WhatsApp y elegí tu horario de atención.',
                      ),
                      Center(
                        child: Column(
                          children: [
                            GestureDetector(
                              onTap: _seleccionarImagen,
                              child: CircleAvatar(
                                radius: 48,
                                backgroundColor: Colors.grey[200],
                                backgroundImage: _imagenBytes != null
                                    ? MemoryImage(_imagenBytes!)
                                    : null,
                                child: _imagenBytes == null
                                    ? const Icon(
                                        Icons.add_a_photo,
                                        size: 36,
                                        color: Colors.grey,
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Tocá para subir tu logo o foto',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _telefonoController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'WhatsApp *',
                          hintText: 'Ej: 3873569838',
                          prefixIcon: const Icon(Icons.phone),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _direccionController,
                        decoration: InputDecoration(
                          labelText: 'Dirección / Barrio (Opcional)',
                          hintText: 'Ej: Centro, B° San Silvestre...',
                          prefixIcon: const Icon(Icons.location_on_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Horario de Atención',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(
                                Icons.wb_sunny_outlined,
                                size: 18,
                              ),
                              label: Text(
                                'Abre: $_horaApertura',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              onPressed: () async {
                                final elegida = await showTimePicker(
                                  context: context,
                                  initialTime: _parsearHora(
                                    _horaApertura,
                                    const TimeOfDay(hour: 8, minute: 0),
                                  ),
                                );
                                if (elegida != null) {
                                  setState(
                                    () =>
                                        _horaApertura = _formatearHora(elegida),
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(
                                Icons.nights_stay_outlined,
                                size: 18,
                              ),
                              label: Text(
                                'Cierra: $_horaCierre',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              onPressed: () async {
                                final elegida = await showTimePicker(
                                  context: context,
                                  initialTime: _parsearHora(
                                    _horaCierre,
                                    const TimeOfDay(hour: 20, minute: 0),
                                  ),
                                );
                                if (elegida != null) {
                                  setState(
                                    () => _horaCierre = _formatearHora(elegida),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],

                    // PASO 4: ELEGIR PLAN
                    if (_pasoActual == 3) ...[
                      _buildAyudaBox(
                        'Podés empezar 100% GRATIS con el Plan Básico o elegir un plan destacado para aparecer primero.',
                      ),
                      DropdownButtonFormField<int>(
                        value: _planSeleccionado,
                        decoration: InputDecoration(
                          labelText: 'Elegí tu Plan',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 1,
                            child: Text('Plan Básico (Gratis)'),
                          ),
                          DropdownMenuItem(
                            value: 2,
                            child: Text(
                              'Plan Medio (\$5.000/mes o \$50.000/año)',
                            ),
                          ),
                          DropdownMenuItem(
                            value: 3,
                            child: Text(
                              'Plan Premium (\$20.000/mes o \$200.000/año)',
                            ),
                          ),
                        ],
                        onChanged: (val) =>
                            setState(() => _planSeleccionado = val!),
                      ),
                      if (_planSeleccionado > 1) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: ChoiceChip(
                                label: const Text('Pago Mensual'),
                                selected: _periodoPago == 'mensual',
                                onSelected: (_) =>
                                    setState(() => _periodoPago = 'mensual'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ChoiceChip(
                                label: const Text('🔥 Anual (2 meses gratis)'),
                                selected: _periodoPago == 'anual',
                                onSelected: (_) =>
                                    setState(() => _periodoPago = 'anual'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.amber.shade700),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _periodoPago == 'anual'
                                    ? '💳 Pago Anual: ${_planSeleccionado == 2 ? "\$50.000" : "\$200.000"} (Cubre 12 meses)'
                                    : '💳 Pago Mensual: ${_planSeleccionado == 2 ? "\$5.000" : "\$20.000"}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                '📌 Importante: El pago mensual cubre el mes en curso. Al iniciar el próximo mes, tienes del día 1 al 10 para abonar la renovación.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<String>(
                                value: _metodoPagoSeleccionado,
                                decoration: InputDecoration(
                                  labelText: 'Método de Pago',
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'Transferencia Bancaria / Alias',
                                    child: Text(
                                      'Transferencia / Mercado Pago (Alias)',
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Efectivo / Rapipago / Cobro Presencial',
                                    child: Text(
                                      'Efectivo / Rapipago / Presencial',
                                    ),
                                  ),
                                ],
                                onChanged: (val) => setState(
                                  () => _metodoPagoSeleccionado = val!,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (_metodoPagoSeleccionado.contains(
                                'Transferencia',
                              ))
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Alias para transferir:',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.black54,
                                              ),
                                            ),
                                            Text(
                                              aliasTransferencia,
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.black,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.copy,
                                          color: Colors.blueAccent,
                                        ),
                                        onPressed: () {
                                          Clipboard.setData(
                                            const ClipboardData(
                                              text: aliasTransferencia,
                                            ),
                                          );
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Alias copiado: ajeno.buzo.esmere.mp',
                                                  ),
                                                ),
                                              );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _comprobanteController,
                                style: const TextStyle(color: Colors.black),
                                decoration: InputDecoration(
                                  labelText:
                                      'Nº de Comprobante o Nombre del Titular',
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],

                    const SizedBox(height: 28),

                    // BOTONES DE NAVEGACIÓN ENTRE PASOS
                    Row(
                      children: [
                        if (_pasoActual > 0) ...[
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: OutlinedButton(
                                onPressed: _isLoading
                                    ? null
                                    : () => setState(() => _pasoActual--),
                                child: const Text('Atrás'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton(
                              onPressed: _isLoading
                                  ? null
                                  : () {
                                      if (_pasoActual < 3) {
                                        if (_validarPasoActual()) {
                                          setState(() => _pasoActual++);
                                        }
                                      } else {
                                        _guardarPerfil();
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF00B4D8),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: _isLoading
                                  ? const CircularProgressIndicator(
                                      color: Colors.white,
                                    )
                                  : Text(
                                      _pasoActual < 3
                                          ? 'Siguiente'
                                          : (_planSeleccionado == 1
                                                ? 'Crear Perfil Gratis'
                                                : 'Enviar Pago y Crear Perfil'),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _actividadEspecificaController.dispose();
    _descripcionController.dispose();
    _telefonoController.dispose();
    _direccionController.dispose();
    _comprobanteController.dispose();
    super.dispose();
  }
}
