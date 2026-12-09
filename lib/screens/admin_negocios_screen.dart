import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';

import 'perfil_detalle_screen.dart';

class AdminNegociosScreen extends StatefulWidget {
  final String filtroInicial;

  const AdminNegociosScreen({super.key, this.filtroInicial = 'todos'});

  @override
  State<AdminNegociosScreen> createState() => _AdminNegociosScreenState();
}

class _AdminNegociosScreenState extends State<AdminNegociosScreen> {
  static const String _baseUrl = 'https://guia-norte-backend-q7ah.onrender.com';

  List<dynamic> negocios = [];
  List<dynamic> negociosFiltrados = [];
  bool isLoading = true;
  final TextEditingController _searchController = TextEditingController();
  late String _filtroActual;

  // Selección múltiple para renovación masiva
  bool _modoSeleccion = false;
  final Set<int> _seleccionados = {};

  @override
  void initState() {
    super.initState();
    _filtroActual = widget.filtroInicial;
    cargarNegocios();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normalizarHora(String? raw, String fallback) {
    if (raw == null || raw.trim().isEmpty || !raw.contains(':')) {
      return fallback;
    }
    final partes = raw.trim().split(':');
    final h = int.tryParse(partes[0]);
    final m = int.tryParse(partes[1]);
    if (h == null || m == null) return fallback;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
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

  Future<void> cargarNegocios() async {
    setState(() => isLoading = true);
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/admin/perfiles'),
      );
      if (response.statusCode == 200) {
        setState(() {
          negocios = json.decode(response.body);
          _aplicarFiltros();
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      debugPrint("Error: $e");
      setState(() => isLoading = false);
    }
  }

  bool _venceEsteMes(Map<String, dynamic> n) {
    final int planId = n['plan_id'] ?? 1;
    if (planId <= 1) return false;

    final String? fechaStr = n['fecha_vencimiento_plan']?.toString();
    if (fechaStr == null || fechaStr.isEmpty) return false;

    final DateTime? fechaVenc = DateTime.tryParse(fechaStr.split('T')[0]);
    if (fechaVenc == null) return false;

    final DateTime hoy = DateTime.now();
    return fechaVenc.year == hoy.year && fechaVenc.month == hoy.month;
  }

  void _aplicarFiltros() {
    final query = _searchController.text.toLowerCase().trim();
    setState(() {
      negociosFiltrados = negocios.where((n) {
        final nombre = (n['nombre_comercial'] ?? '').toString().toLowerCase();
        final telefono = (n['telefono_contacto'] ?? '')
            .toString()
            .toLowerCase();
        final titular = (n['nombre_completo'] ?? '').toString().toLowerCase();
        final coincideTexto =
            nombre.contains(query) ||
            telefono.contains(query) ||
            titular.contains(query);

        if (!coincideTexto) return false;

        if (_filtroActual == 'vencen_mes') {
          return _venceEsteMes(n);
        } else if (_filtroActual == 'revision') {
          return n['estado_cuenta'] == 'en_revision';
        } else if (_filtroActual == 'reportados') {
          return (n['total_reportes'] ?? 0) > 0;
        } else if (_filtroActual == 'suspendidos') {
          return n['estado_cuenta'] == 'suspendido';
        } else if (_filtroActual == 'pendientes') {
          return n['estado_pago'] == 'pendiente';
        } else if (_filtroActual == 'baneados') {
          return n['estado_cuenta'] == 'baneado';
        }
        return true;
      }).toList();
    });
  }

  // ==========================================================
  // CAMBIAR POSICIÓN EN LA VITRINA VIP DEL INICIO
  // ==========================================================
  Future<void> _cambiarOrdenVip(int perfilId, int posicion) async {
    try {
      final res = await http.put(
        Uri.parse('$_baseUrl/api/admin/perfiles/$perfilId'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'orden_vip': posicion}),
      );

      if (res.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              posicion == 0
                  ? '🔄 Posición cambiada a Rotativo automático.'
                  : '📌 Fijado en la posición #$posicion de la Vitrina VIP.',
            ),
            backgroundColor: Colors.green,
          ),
        );
        await cargarNegocios();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo actualizar la posición: ${res.body}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // ==========================================================
  // SUBIR LOGO, PORTADA O FOTO DE GALERÍA DESDE ADMIN
  // ==========================================================
  Future<String?> _subirImagenACloudinary() async {
    final picker = ImagePicker();
    final XFile? imagen = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
    );
    if (imagen == null) return null;

    final bytes = await imagen.readAsBytes();
    const cloudName = 'ymlcqawz';
    final urlCloudinary = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );
    final request = http.MultipartRequest('POST', urlCloudinary)
      ..fields['upload_preset'] = 'guia_norte_preset';
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: imagen.name),
    );

    final response = await request.send();
    if (response.statusCode == 200) {
      final data = await response.stream.toBytes();
      final jsonMap = json.decode(utf8.decode(data));
      return jsonMap['secure_url'];
    }
    return null;
  }

  Future<void> _cargarFotoParaNegocio(
    Map<String, dynamic> negocio,
    String destino, // 'logo' | 'portada' | 'galeria'
  ) async {
    final int perfilId = negocio['id'];

    try {
      final secureUrl = await _subirImagenACloudinary();
      if (secureUrl == null) return;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Guardando imagen en el perfil...')),
        );
      }

      http.Response resp;
      if (destino == 'galeria') {
        resp = await http.post(
          Uri.parse('$_baseUrl/api/perfiles/$perfilId/galeria'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'imagen_url': secureUrl, 'tipo': 'imagen'}),
        );
      } else if (destino == 'portada') {
        resp = await http.put(
          Uri.parse('$_baseUrl/api/perfiles/$perfilId/portada'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'portada_url': secureUrl}),
        );
      } else {
        resp = await http.put(
          Uri.parse('$_baseUrl/api/admin/perfiles/$perfilId'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'logo_url': secureUrl}),
        );
      }

      if (!mounted) return;
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Imagen cargada ($destino) con éxito.'),
            backgroundColor: Colors.green,
          ),
        );
        await cargarNegocios();
      } else {
        final err = json.decode(resp.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err['error'] ?? 'No se pudo guardar la imagen'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // ==========================================================
  // EDITAR DATOS Y HORARIOS DE UN PERFIL DESDE ADMIN
  // ==========================================================
  void _mostrarDialogoEditarComercio(Map<String, dynamic> negocio) {
    final nombreCtrl = TextEditingController(
      text: negocio['nombre_comercial'] ?? '',
    );
    final telCtrl = TextEditingController(
      text: negocio['telefono_contacto'] ?? '',
    );
    final dirCtrl = TextEditingController(text: negocio['direccion'] ?? '');
    final actCtrl = TextEditingController(
      text: negocio['actividad_especifica'] ?? '',
    );
    final descCtrl = TextEditingController(text: negocio['descripcion'] ?? '');
    final webCtrl = TextEditingController(text: negocio['sitio_web'] ?? '');
    final igCtrl = TextEditingController(text: negocio['instagram'] ?? '');
    String horaApertura = _normalizarHora(
      negocio['hora_apertura']?.toString(),
      '08:00',
    );
    String horaCierre = _normalizarHora(
      negocio['hora_cierre']?.toString(),
      '20:00',
    );
    bool guardando = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '✏️ Editar Perfil y Horario (Admin)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nombreCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre Comercial',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: telCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'WhatsApp / Teléfono',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: dirCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Dirección / Barrio',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Horario de Atención',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.wb_sunny_outlined, size: 18),
                            label: Text('Abre: $horaApertura'),
                            onPressed: () async {
                              final elegida = await showTimePicker(
                                context: ctx,
                                initialTime: _parsearHora(
                                  horaApertura,
                                  const TimeOfDay(hour: 8, minute: 0),
                                ),
                              );
                              if (elegida != null) {
                                setModalState(
                                  () => horaApertura = _formatearHora(elegida),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(
                              Icons.nights_stay_outlined,
                              size: 18,
                            ),
                            label: Text('Cierra: $horaCierre'),
                            onPressed: () async {
                              final elegida = await showTimePicker(
                                context: ctx,
                                initialTime: _parsearHora(
                                  horaCierre,
                                  const TimeOfDay(hour: 20, minute: 0),
                                ),
                              );
                              if (elegida != null) {
                                setModalState(
                                  () => horaCierre = _formatearHora(elegida),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: actCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Actividad Específica',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Descripción',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: igCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Instagram (Opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: webCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Sitio Web (Opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber,
                          foregroundColor: Colors.black,
                        ),
                        icon: const Icon(Icons.save),
                        label: Text(
                          guardando ? 'Guardando...' : 'Guardar Cambios',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onPressed: guardando
                            ? null
                            : () async {
                                setModalState(() => guardando = true);
                                try {
                                  final res = await http.put(
                                    Uri.parse(
                                      '$_baseUrl/api/admin/perfiles/${negocio['id']}',
                                    ),
                                    headers: {
                                      'Content-Type': 'application/json',
                                    },
                                    body: json.encode({
                                      'nombre_comercial': nombreCtrl.text
                                          .trim(),
                                      'telefono_contacto': telCtrl.text.trim(),
                                      'direccion': dirCtrl.text.trim(),
                                      'actividad_especifica': actCtrl.text
                                          .trim(),
                                      'descripcion': descCtrl.text.trim(),
                                      'instagram': igCtrl.text.trim(),
                                      'sitio_web': webCtrl.text.trim(),
                                      'hora_apertura': horaApertura,
                                      'hora_cierre': horaCierre,
                                    }),
                                  );
                                  if (res.statusCode == 200 && mounted) {
                                    Navigator.pop(sheetCtx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '✅ Datos y horario actualizados correctamente.',
                                        ),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                    await cargarNegocios();
                                  } else {
                                    setModalState(() => guardando = false);
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Error al guardar: ${res.body}',
                                        ),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  setModalState(() => guardando = false);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Error de conexión: $e'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================================
  // RENOVAR PLAN MASIVAMENTE A LOS COMERCIOS TILDADOS
  // ==========================================================
  Future<void> _renovarSeleccionados() async {
    if (_seleccionados.isEmpty) return;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🔄 Renovar Planes Seleccionados'),
        content: Text(
          '¿Confirmás renovar por un período más a los ${_seleccionados.length} comercio(s) tildados?\n\n'
          '• Se extenderá su fecha de vencimiento.\n'
          '• Se registrará el cobro en el Historial de Pagos.\n'
          '• No se enviará notificación masiva al público.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, Renovar Todos'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      final res = await http.put(
        Uri.parse('$_baseUrl/api/admin/perfiles/renovar-masivo'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'perfil_ids': _seleccionados.toList()}),
      );

      if (res.statusCode == 200 && mounted) {
        final data = json.decode(res.body);
        setState(() {
          _seleccionados.clear();
          _modoSeleccion = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ Se renovaron ${data['renovados'] ?? 0} comercio(s) correctamente.',
            ),
            backgroundColor: Colors.green,
          ),
        );
        await cargarNegocios();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error del servidor: ${res.body}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al renovar: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ==========================================================
  // CREAR COMERCIO DIRECTAMENTE DESDE ADMIN (CON HORARIO)
  // ==========================================================
  void _mostrarDialogoCrearComercio() {
    final nombreComercialCtrl = TextEditingController();
    final nombreDuenioCtrl = TextEditingController();
    final emailDuenioCtrl = TextEditingController();
    final telefonoCtrl = TextEditingController();
    final direccionCtrl = TextEditingController();
    final descripcionCtrl = TextEditingController();
    final actividadCtrl = TextEditingController();
    String horaApertura = '08:00';
    String horaCierre = '20:00';
    int planSeleccionado = 1;
    bool guardando = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '➕ Alta Rápida de Comercio (Admin)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'El perfil quedará ACTIVO al instante. Si cargás el Gmail del dueño, cuando descargue la app heredará este perfil.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nombreComercialCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del Comercio / Oficio *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: telefonoCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'WhatsApp / Teléfono (Ej: 5493873...) *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: direccionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Dirección (Ej: Tartagal, Centro)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.wb_sunny_outlined, size: 18),
                            label: Text('Abre: $horaApertura'),
                            onPressed: () async {
                              final elegida = await showTimePicker(
                                context: ctx,
                                initialTime: _parsearHora(
                                  horaApertura,
                                  const TimeOfDay(hour: 8, minute: 0),
                                ),
                              );
                              if (elegida != null) {
                                setModalState(
                                  () => horaApertura = _formatearHora(elegida),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(
                              Icons.nights_stay_outlined,
                              size: 18,
                            ),
                            label: Text('Cierra: $horaCierre'),
                            onPressed: () async {
                              final elegida = await showTimePicker(
                                context: ctx,
                                initialTime: _parsearHora(
                                  horaCierre,
                                  const TimeOfDay(hour: 20, minute: 0),
                                ),
                              );
                              if (elegida != null) {
                                setModalState(
                                  () => horaCierre = _formatearHora(elegida),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: actividadCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Rubro / Actividad específica',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descripcionCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Descripción breve',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nombreDuenioCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del Titular (Opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailDuenioCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Gmail del Dueño (Opcional)',
                        hintText: 'Si lo dejás vacío se genera uno interno',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: planSeleccionado,
                      decoration: const InputDecoration(
                        labelText: 'Plan Inicial',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 1,
                          child: Text('Plan Básico (Gratis)'),
                        ),
                        DropdownMenuItem(value: 2, child: Text('Plan Medio')),
                        DropdownMenuItem(
                          value: 3,
                          child: Text('Plan Premium (VIP)'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => planSeleccionado = val);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber,
                          foregroundColor: Colors.black,
                        ),
                        icon: guardando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: Text(
                          guardando ? 'Creando...' : 'Crear y Publicar Ahora',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onPressed: guardando
                            ? null
                            : () async {
                                if (nombreComercialCtrl.text.trim().isEmpty ||
                                    telefonoCtrl.text.trim().isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Completá al menos Nombre y Teléfono.',
                                      ),
                                      backgroundColor: Colors.orange,
                                    ),
                                  );
                                  return;
                                }

                                setModalState(() => guardando = true);
                                try {
                                  final res = await http.post(
                                    Uri.parse('$_baseUrl/api/admin/perfiles'),
                                    headers: {
                                      'Content-Type': 'application/json',
                                    },
                                    body: json.encode({
                                      'nombre_comercial': nombreComercialCtrl
                                          .text
                                          .trim(),
                                      'nombre_duenio': nombreDuenioCtrl.text
                                          .trim(),
                                      'email_duenio': emailDuenioCtrl.text
                                          .trim(),
                                      'telefono_contacto': telefonoCtrl.text
                                          .trim(),
                                      'direccion': direccionCtrl.text.trim(),
                                      'descripcion': descripcionCtrl.text
                                          .trim(),
                                      'actividad_especifica': actividadCtrl.text
                                          .trim(),
                                      'hora_apertura': horaApertura,
                                      'hora_cierre': horaCierre,
                                      'plan_id': planSeleccionado,
                                      'periodo_pago': 'mensual',
                                    }),
                                  );

                                  if (res.statusCode == 201 && mounted) {
                                    Navigator.pop(sheetCtx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '✅ Comercio creado y publicado con éxito.',
                                        ),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                    await cargarNegocios();
                                  } else {
                                    setModalState(() => guardando = false);
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Error al crear: ${res.body}',
                                        ),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  setModalState(() => guardando = false);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Error de conexión: $e'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _cambiarEstadoCuenta(int perfilId, String nuevoEstado) async {
    try {
      final res = await http.put(
        Uri.parse('$_baseUrl/api/admin/perfiles/$perfilId/estado-cuenta'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'estado_cuenta': nuevoEstado}),
      );

      if (res.statusCode == 200 && mounted) {
        String textoMensaje =
            '✅ Perfil rehabilitado, reportes limpiados y visible al público.';
        Color colorSnack = Colors.green;

        if (nuevoEstado == 'suspendido') {
          textoMensaje =
              '⏸️ Perfil puesto en SUSPENSIÓN temporal (oculto al público).';
          colorSnack = Colors.deepOrange;
        } else if (nuevoEstado == 'en_revision') {
          textoMensaje = '🔍 Perfil puesto en revisión.';
          colorSnack = Colors.orange;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(textoMensaje), backgroundColor: colorSnack),
        );
        await cargarNegocios();
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error del servidor: ${res.body}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de conexión: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _enviarRecordatorioDePagoMasivo() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🔔 Recordar Pago Mensual (Día 1 al 10)'),
        content: const Text(
          '¿Quieres enviar una notificación Push a todos los comercios con Plan Medio y Premium recordándoles abonar la renovación del mes?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enviar Recordatorio'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/api/admin/recordar-pagos'),
      );
      if (res.statusCode == 200 && mounted) {
        final data = json.decode(res.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '¡Recordatorio enviado a ${data['enviados'] ?? 0} comercios activos!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error enviando recordatorios: $e');
    }
  }

  Future<void> _banearParaSiempre(Map<String, dynamic> negocio) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🚫 ¿Banear cuenta para siempre?'),
        content: Text(
          'Estás por bloquear permanentemente a "${negocio['nombre_comercial']}" (${negocio['email'] ?? 'Sin email'}).\n\n'
          '• Su perfil desaparecerá de la guía.\n'
          '• Su cuenta de Google quedará bloqueada para que no pueda volver a ingresar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade800,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, Banear Permanentemente'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/api/admin/perfiles/${negocio['id']}/banear'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'motivo': 'Contenido inapropiado / Violación de normas',
        }),
      );
      if (res.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🚫 Usuario y perfil baneados para siempre.'),
            backgroundColor: Colors.red,
          ),
        );
        cargarNegocios();
      }
    } catch (e) {
      debugPrint('Error baneando: $e');
    }
  }

  Future<void> _notificarPorWhatsApp(
    String? telefono,
    String nombreComercial,
    int planId,
    String? vencimiento,
  ) async {
    if (telefono == null || telefono.trim().isEmpty) return;
    final telLimpio = telefono.replaceAll(RegExp(r'[^0-9]'), '');
    final planNombre = planId == 3 ? 'Plan Premium' : 'Plan Medio';
    final mensaje =
        '¡Hola *$nombreComercial*! ✅ Verificamos tu perfil y depósito. Ya dimos de alta tu *$planNombre* en *Guía del Norte*. '
        '${vencimiento != null ? "Tu suscripción está cubierta hasta el $vencimiento." : ""} ¡Gracias por confiar en nosotros!';
    final url = Uri.parse(
      'https://wa.me/$telLimpio?text=${Uri.encodeComponent(mensaje)}',
    );
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Future<void> cambiarPlan(
    Map<String, dynamic> negocio,
    int nuevoPlanId, {
    String estadoPago = 'aprobado',
    String? periodoPago,
  }) async {
    final int perfilId = negocio['id'];
    try {
      final response = await http.put(
        Uri.parse('$_baseUrl/api/admin/perfiles/$perfilId/plan'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'plan_id': nuevoPlanId,
          'estado_pago': estadoPago,
          'plan_solicitado_id': nuevoPlanId,
          'periodo_pago': periodoPago ?? negocio['periodo_pago'] ?? 'mensual',
        }),
      );

      if (response.statusCode == 200) {
        final respData = json.decode(response.body);
        final String? fechaVenc = respData['fecha_vencimiento_plan'];
        if (!mounted) return;

        await cargarNegocios();
        if (!mounted) return;

        if (nuevoPlanId > 1) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('✅ Alta / Renovación Confirmada'),
              content: Text(
                'Se activó el plan para "${negocio['nombre_comercial']}" (Vence: ${fechaVenc ?? "día 10"}).\n\n¿Quieres enviarle confirmación por WhatsApp?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cerrar'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.chat),
                  label: const Text('Avisar por WhatsApp'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _notificarPorWhatsApp(
                      negocio['telefono_contacto']?.toString(),
                      negocio['nombre_comercial'] ?? '',
                      nuevoPlanId,
                      fechaVenc,
                    );
                  },
                ),
              ],
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  void _mostrarOpcionesDePlan(Map<String, dynamic> negocio) {
    final String nombreComercial = negocio['nombre_comercial'] ?? 'Local';
    final int planSolicitado = negocio['plan_solicitado_id'] ?? 2;
    final String? estadoPago = negocio['estado_pago'];
    final String estadoCuenta = negocio['estado_cuenta'] ?? 'activo';
    final int reportes = negocio['total_reportes'] ?? 0;
    final String metodoPago = negocio['metodo_pago'] ?? 'No especificado';
    final String comprobante = (negocio['comprobante_info'] ?? '')
        .toString()
        .trim();
    final String periodo = (negocio['periodo_pago'] ?? 'mensual') == 'anual'
        ? 'ANUAL (12 meses)'
        : 'MENSUAL (Vence día 10 mes sig.)';
    final int ordenVipActual =
        int.tryParse(negocio['orden_vip']?.toString() ?? '0') ?? 0;
    final bool esVip = (negocio['plan_id'] ?? 1) == 3;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Gestionar: $nombreComercial',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (comprobante.isNotEmpty && estadoPago != 'pendiente')
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '🧾 Último comprobante: $comprobante ($metodoPago)',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.blueGrey,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.visibility, color: Color(0xFF0077B6)),
                  label: const Text(
                    '👁️ Inspeccionar Perfil Completo (Ver Fotos y Datos)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PerfilDetalleScreen(
                          perfil: negocio,
                          currentUserId: 1,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit, color: Colors.indigo),
                  label: const Text(
                    '✏️ Editar Datos y Horario del Perfil',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _mostrarDialogoEditarComercio(negocio);
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.account_circle, size: 18),
                      label: const Text(
                        '+ Logo',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _cargarFotoParaNegocio(negocio, 'logo');
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.panorama, size: 18),
                      label: const Text(
                        '+ Portada',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _cargarFotoParaNegocio(negocio, 'portada');
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.add_a_photo, size: 18),
                      label: const Text(
                        '+ Galería',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _cargarFotoParaNegocio(negocio, 'galeria');
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (estadoCuenta != 'activo' || reportes > 0) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.verified_user),
                    label: Text(
                      reportes > 0
                          ? '✅ Rehabilitar Perfil y Limpiar Reportes ($reportes)'
                          : '✅ Aprobar / Rehabilitar Perfil al Público',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _cambiarEstadoCuenta(negocio['id'], 'activo');
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (estadoCuenta != 'suspendido') ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.deepOrange,
                      side: const BorderSide(color: Colors.deepOrange),
                    ),
                    icon: const Icon(Icons.pause_circle_filled),
                    label: const Text(
                      '⏸️ Poner Perfil en Suspensión Temporal (Ocultar)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _cambiarEstadoCuenta(negocio['id'], 'suspendido');
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (estadoPago == 'pendiente') ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.deepOrange, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '⚠️ Solicitud de Pago: Plan ${planSolicitado == 3 ? "Premium" : "Medio"}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.deepOrange,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Modalidad: $periodo',
                        style: const TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Método: $metodoPago',
                        style: const TextStyle(color: Colors.black87),
                      ),
                      Text(
                        'Ref / Comprobante: ${comprobante.isEmpty ? "Sin detalle" : comprobante}',
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.check_circle),
                          label: const Text(
                            'Confirmar Depósito y Dar de Alta',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            cambiarPlan(
                              negocio,
                              planSolicitado > 1 ? planSolicitado : 2,
                              estadoPago: 'aprobado',
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                '📌 Posición en Vitrina VIP (Inicio):',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
                ),
              ),
              if (!esVip)
                const Padding(
                  padding: EdgeInsets.only(top: 2, bottom: 4),
                  child: Text(
                    'Nota: se mostrará en la vitrina cuando tenga Plan Premium.',
                    style: TextStyle(fontSize: 11, color: Colors.orange),
                  ),
                ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [0, 1, 2, 3, 4, 5].map((pos) {
                  final bool activo = ordenVipActual == pos;
                  return ChoiceChip(
                    label: Text(pos == 0 ? 'Rotativo' : '#$pos'),
                    selected: activo,
                    selectedColor: Colors.amber,
                    onSelected: (_) {
                      Navigator.pop(sheetContext);
                      _cambiarOrdenVip(negocio['id'], pos);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              const Text(
                'Cambiar / Renovar Plan Manualmente:',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
                ),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.looks_one, color: Colors.grey),
                title: const Text('Bajar a Plan Básico (Gratis - 3 Fotos)'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  cambiarPlan(negocio, 1, estadoPago: 'aprobado');
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.looks_two, color: Colors.blue),
                title: const Text(
                  'Activar / Renovar Plan Medio (\$5.000 / mes)',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  cambiarPlan(negocio, 2, periodoPago: 'mensual');
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.star, color: Colors.amber),
                title: const Text(
                  'Activar / Renovar Plan Premium (\$20.000 / mes)',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  cambiarPlan(negocio, 3, periodoPago: 'mensual');
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.calendar_month, color: Colors.blue),
                title: const Text(
                  'Activar / Renovar Plan MEDIO ANUAL (\$50.000 / 1 año)',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  cambiarPlan(negocio, 2, periodoPago: 'anual');
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(
                  Icons.workspace_premium,
                  color: Colors.purple,
                ),
                title: const Text(
                  'Activar / Renovar Plan PREMIUM ANUAL (\$200.000 / 1 año)',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  cambiarPlan(negocio, 3, periodoPago: 'anual');
                },
              ),
              const Divider(),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                  ),
                  icon: const Icon(Icons.block),
                  label: const Text(
                    '🚫 BANEAR CUENTA Y PERFIL PARA SIEMPRE',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _banearParaSiempre(negocio);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final int cantVencenMes = negocios.where((n) => _venceEsteMes(n)).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _modoSeleccion
              ? '${_seleccionados.length} seleccionado(s)'
              : 'Moderación, Planes y Pagos',
        ),
        backgroundColor: Colors.amber,
        foregroundColor: Colors.black,
        actions: [
          IconButton(
            icon: Icon(_modoSeleccion ? Icons.close : Icons.checklist),
            tooltip: _modoSeleccion
                ? 'Cancelar selección'
                : 'Seleccionar varios para renovar',
            onPressed: () {
              setState(() {
                _modoSeleccion = !_modoSeleccion;
                _seleccionados.clear();
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.notifications_active),
            tooltip: 'Enviar recordatorio de pago del mes',
            onPressed: _enviarRecordatorioDePagoMasivo,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: cargarNegocios,
          ),
        ],
      ),
      floatingActionButton: _modoSeleccion && _seleccionados.isNotEmpty
          ? FloatingActionButton.extended(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.autorenew),
              label: Text(
                'Renovar (${_seleccionados.length})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: _renovarSeleccionados,
            )
          : FloatingActionButton.extended(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
              icon: const Icon(Icons.add_business),
              label: const Text(
                'Nuevo Comercio',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: _mostrarDialogoCrearComercio,
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => _aplicarFiltros(),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, titular o teléfono...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('Todos (${negocios.length})'),
                  selected: _filtroActual == 'todos',
                  onSelected: (_) {
                    setState(() => _filtroActual = 'todos');
                    _aplicarFiltros();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('📅 Vencen este mes ($cantVencenMes)'),
                  selected: _filtroActual == 'vencen_mes',
                  selectedColor: Colors.deepOrange.shade100,
                  onSelected: (_) {
                    setState(() => _filtroActual = 'vencen_mes');
                    _aplicarFiltros();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('🔍 Por Aprobar Alta'),
                  selected: _filtroActual == 'revision',
                  selectedColor: Colors.teal.shade100,
                  onSelected: (_) {
                    setState(() => _filtroActual = 'revision');
                    _aplicarFiltros();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('🚩 Reportados'),
                  selected: _filtroActual == 'reportados',
                  selectedColor: Colors.red.shade100,
                  onSelected: (_) {
                    setState(() => _filtroActual = 'reportados');
                    _aplicarFiltros();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('⏸️ Suspendidos'),
                  selected: _filtroActual == 'suspendidos',
                  selectedColor: Colors.orange.shade200,
                  onSelected: (_) {
                    setState(() => _filtroActual = 'suspendidos');
                    _aplicarFiltros();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('⏳ Pagos Pendientes'),
                  selected: _filtroActual == 'pendientes',
                  selectedColor: Colors.amber.shade200,
                  onSelected: (_) {
                    setState(() => _filtroActual = 'pendientes');
                    _aplicarFiltros();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('🚫 Baneados'),
                  selected: _filtroActual == 'baneados',
                  onSelected: (_) {
                    setState(() => _filtroActual = 'baneados');
                    _aplicarFiltros();
                  },
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : negociosFiltrados.isEmpty
                ? const Center(child: Text('No hay perfiles en esta sección'))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 80),
                    itemCount: negociosFiltrados.length,
                    itemBuilder: (context, index) {
                      final n = negociosFiltrados[index];
                      final int perfilId = n['id'];
                      final bool esPendiente = n['estado_pago'] == 'pendiente';
                      final String estadoCuenta =
                          n['estado_cuenta'] ?? 'activo';
                      final int reportes = n['total_reportes'] ?? 0;
                      final String hAp = _normalizarHora(
                        n['hora_apertura']?.toString(),
                        '',
                      );
                      final String hCi = _normalizarHora(
                        n['hora_cierre']?.toString(),
                        '',
                      );
                      final int ordenVip =
                          int.tryParse(n['orden_vip']?.toString() ?? '0') ?? 0;

                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: reportes > 0
                              ? const BorderSide(color: Colors.red, width: 2)
                              : (estadoCuenta == 'suspendido'
                                    ? const BorderSide(
                                        color: Colors.deepOrange,
                                        width: 1.8,
                                      )
                                    : (estadoCuenta == 'en_revision'
                                          ? const BorderSide(
                                              color: Colors.teal,
                                              width: 1.5,
                                            )
                                          : BorderSide.none)),
                        ),
                        child: ListTile(
                          onTap: _modoSeleccion
                              ? () {
                                  setState(() {
                                    if (_seleccionados.contains(perfilId)) {
                                      _seleccionados.remove(perfilId);
                                    } else {
                                      _seleccionados.add(perfilId);
                                    }
                                  });
                                }
                              : null,
                          leading: _modoSeleccion
                              ? Checkbox(
                                  value: _seleccionados.contains(perfilId),
                                  onChanged: (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _seleccionados.add(perfilId);
                                      } else {
                                        _seleccionados.remove(perfilId);
                                      }
                                    });
                                  },
                                )
                              : CircleAvatar(
                                  backgroundImage: n['logo_url'] != null
                                      ? NetworkImage(n['logo_url'])
                                      : null,
                                  child: n['logo_url'] == null
                                      ? const Icon(Icons.store)
                                      : null,
                                ),
                          title: Text(
                            n['nombre_comercial'] ?? 'Sin nombre',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Estado: ${estadoCuenta.toUpperCase()} • Plan: ${n['plan_nombre'] ?? 'Básico'}',
                              ),
                              if (ordenVip > 0)
                                Text(
                                  '📌 Fijo en Inicio VIP: #$ordenVip',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.deepPurple,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              if (hAp.isNotEmpty && hCi.isNotEmpty)
                                Text(
                                  '🕒 Horario: $hAp a $hCi',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.teal,
                                  ),
                                ),
                              if (n['fecha_vencimiento_plan'] != null &&
                                  (n['plan_id'] ?? 1) > 1)
                                Text(
                                  '📅 Vence: ${n['fecha_vencimiento_plan'].toString().split('T')[0]}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.blueGrey,
                                  ),
                                ),
                              if (reportes > 0)
                                Text(
                                  '🚩 Tiene $reportes reporte(s) de usuarios',
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              if (esPendiente)
                                Text(
                                  '⚠️ Pago pendiente: Plan ${n['plan_solicitado_id'] == 3 ? "Premium" : "Medio"}',
                                  style: const TextStyle(
                                    color: Colors.deepOrange,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                            ],
                          ),
                          trailing: _modoSeleccion
                              ? null
                              : ElevatedButton(
                                  onPressed: () => _mostrarOpcionesDePlan(n),
                                  child: const Text('Revisar'),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
