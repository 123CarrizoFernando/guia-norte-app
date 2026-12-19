import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'login_screen.dart';

class VentasScreen extends StatefulWidget {
  const VentasScreen({super.key});

  @override
  State<VentasScreen> createState() => _VentasScreenState();
}

class _VentasScreenState extends State<VentasScreen> {
  static const String _baseUrl = 'https://guia-norte-backend-q7ah.onrender.com';
  static const int _maxFotos = 6;

  static const List<String> _categorias = [
    'Todas',
    'Vehículos',
    'Tecnología',
    'Hogar',
    'Inmuebles',
    'Indumentaria',
    'Deportes',
    'Varios',
  ];

  final TextEditingController _searchCtrl = TextEditingController();
  String _categoriaActual = 'Todas';
  List<dynamic> _ventas = [];
  bool _isLoading = true;
  int? _usuarioId;
  int _cantReportadas = 0;

  bool get _esAdmin =>
      FirebaseAuth.instance.currentUser?.email == 'yoprogramador99@gmail.com';

  bool _esMia(Map<String, dynamic> venta) {
    if (_usuarioId == null) return false;
    return venta['usuario_id']?.toString() == _usuarioId.toString();
  }

  @override
  void initState() {
    super.initState();
    _cargarUsuarioYVentas();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refrescarUsuarioId() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getInt('profesional_id');
    if (mounted && uid != _usuarioId) {
      setState(() => _usuarioId = uid);
    }
  }

  Future<void> _cargarUsuarioYVentas() async {
    await _refrescarUsuarioId();
    await Future.wait([_cargarVentas(), _cargarContadorReportadas()]);
  }

  Future<void> _cargarContadorReportadas() async {
    if (!_esAdmin) return;
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/api/admin/ventas-reportadas'),
      );
      if (res.statusCode == 200 && mounted) {
        final List<dynamic> lista = json.decode(res.body);
        setState(() => _cantReportadas = lista.length);
      }
    } catch (_) {}
  }

  String _formatearPrecio(dynamic raw) {
    final double valor = double.tryParse(raw?.toString() ?? '0') ?? 0;
    if (valor <= 0) return 'Consultar';
    final entero = valor.round().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final formateado = entero.replaceAllMapped(reg, (m) => '${m[1]}.');
    return '\$$formateado';
  }

  List<String> _extraerFotos(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString())
          .where((u) => u.trim().isNotEmpty)
          .toList();
    }
    return [];
  }

  Future<void> _cargarVentas() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final params = <String, String>{};
      if (_categoriaActual != 'Todas') params['categoria'] = _categoriaActual;
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['q'] = _searchCtrl.text.trim();
      }

      final uri = Uri.parse('$_baseUrl/api/ventas')
          .replace(queryParameters: params.isEmpty ? null : params);

      final res = await http.get(uri);
      if (!mounted) return;
      if (res.statusCode == 200) {
        setState(() {
          _ventas = json.decode(res.body);
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint('Error cargando ventas: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<String?> _subirFotoCloudinary(Uint8List bytes, String nombre) async {
    try {
      const cloudName = 'ymlcqawz';
      final url = Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
      );
      final req = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = 'guia_norte_preset';
      req.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: nombre),
      );
      final res = await req.send();
      if (res.statusCode == 200) {
        final data = await res.stream.toBytes();
        final jsonMap = json.decode(utf8.decode(data));
        return jsonMap['secure_url'];
      }
    } catch (e) {
      debugPrint('Error subiendo foto de venta: $e');
    }
    return null;
  }

  Future<Uint8List?> _elegirYRecortarFoto(BuildContext modalContext) async {
    final picker = ImagePicker();
    final XFile? img = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (img == null) return null;
    if (!modalContext.mounted) return null;

    final CroppedFile? cropped = await ImageCropper().cropImage(
      sourcePath: img.path,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Encuadrar Foto',
          toolbarColor: const Color(0xFF0b0f19),
          toolbarWidgetColor: const Color(0xFF00B4D8),
          initAspectRatio: CropAspectRatioPreset.square,
          lockAspectRatio: false,
          hideBottomControls: false,
        ),
        IOSUiSettings(title: 'Encuadrar Foto', aspectRatioLockEnabled: false),
        WebUiSettings(context: modalContext),
      ],
    );

    if (cropped != null) {
      return await cropped.readAsBytes();
    }
    return null;
  }

  Future<void> _abrirWhatsApp(String telefono, String titulo) async {
    String tel = telefono.replaceAll(RegExp(r'[^0-9]'), '');
    if (tel.isEmpty) return;
    if (!tel.startsWith('54')) {
      tel = '549$tel';
    }
    final msg =
        '¡Hola! Vi tu publicación "$titulo" en la sección Ventas de Guía del Norte. ¿Todavía está disponible?';
    final url = Uri.parse(
      'https://wa.me/$tel?text=${Uri.encodeComponent(msg)}',
    );
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Future<bool> _confirmarYEliminarVenta(Map<String, dynamic> venta) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar publicación'),
        content: Text(
          '¿Seguro querés eliminar "${venta['titulo'] ?? 'esta publicación'}"? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return false;

    try {
      final res = await http.delete(
        Uri.parse('$_baseUrl/api/ventas/${venta['id']}'),
      );
      if (res.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('🗑️ Publicación eliminada con éxito.'),
              backgroundColor: Colors.green,
            ),
          );
        }
        await Future.wait([_cargarVentas(), _cargarContadorReportadas()]);
        return true;
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No se pudo eliminar la publicación.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
    return false;
  }

  // ==========================================================
  // PANEL ADMIN: VER Y MODERAR VENTAS REPORTADAS U OCULTAS
  // ==========================================================
  Future<void> _mostrarVentasReportadasAdmin() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return SizedBox(
              height: MediaQuery.of(context).size.height * 0.72,
              child: FutureBuilder<http.Response>(
                future: http.get(
                  Uri.parse('$_baseUrl/api/admin/ventas-reportadas'),
                ),
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final List<dynamic> reportadas =
                      (snap.hasData && snap.data!.statusCode == 200)
                      ? json.decode(snap.data!.body)
                      : [];

                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Text(
                          '🚩 Ventas Reportadas (Admin)',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Tocá un aviso para verlo completo, o limpiá/borrá directo.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const Divider(),
                        if (reportadas.isEmpty)
                          const Expanded(
                            child: Center(
                              child: Text(
                                'No hay publicaciones de ventas reportadas.',
                              ),
                            ),
                          )
                        else
                          Expanded(
                            child: ListView.separated(
                              itemCount: reportadas.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final v = reportadas[i];
                                return ListTile(
                                  title: Text(
                                    '#${v['id']} • ${v['titulo'] ?? ''}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '🚩 ${v['total_reportes'] ?? 0} reporte(s) • Estado: ${(v['estado'] ?? '').toString().toUpperCase()}\n'
                                    'Vendedor: ${v['vendedor_nombre'] ?? 'Vecino'} • Tel: ${v['telefono_contacto'] ?? ''}',
                                  ),
                                  isThreeLine: true,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _mostrarDetalleVenta(v);
                                  },
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Limpiar reportes y activar',
                                        icon: const Icon(
                                          Icons.check_circle,
                                          color: Colors.green,
                                        ),
                                        onPressed: () async {
                                          await http.put(
                                            Uri.parse(
                                              '$_baseUrl/api/admin/ventas/${v['id']}/limpiar-reportes',
                                            ),
                                          );
                                          setModalState(() {});
                                          await _cargarVentas();
                                          await _cargarContadorReportadas();
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'Borrar publicación',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.red,
                                        ),
                                        onPressed: () async {
                                          final ok =
                                              await _confirmarYEliminarVenta(v);
                                          if (ok) setModalState(() {});
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================================
  // CREAR O EDITAR PUBLICACIÓN DE VENTA (HASTA 6 FOTOS CON ENCUADRE)
  // ==========================================================
  Future<void> _mostrarDialogoPublicar({
    Map<String, dynamic>? ventaExistente,
  }) async {
    final bool esEdicion = ventaExistente != null;
    await _refrescarUsuarioId();
    final firebaseUser = FirebaseAuth.instance.currentUser;

    if (!esEdicion && (_usuarioId == null || firebaseUser == null)) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Iniciá sesión para publicar'),
          content: const Text(
            'Para evitar spam, necesitás ingresar con tu cuenta de Google antes de subir un producto en Ventas de Tartagal.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00B4D8),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              child: const Text('Iniciar Sesión'),
            ),
          ],
        ),
      );
      return;
    }

    final tituloCtrl = TextEditingController(
      text: ventaExistente?['titulo']?.toString() ?? '',
    );
    final precioNum =
        double.tryParse(ventaExistente?['precio']?.toString() ?? '0') ?? 0;
    final precioCtrl = TextEditingController(
      text: precioNum > 0 ? precioNum.round().toString() : '',
    );
    final barrioCtrl = TextEditingController(
      text: ventaExistente?['barrio']?.toString() ?? 'Tartagal',
    );
    final telefonoCtrl = TextEditingController(
      text: ventaExistente?['telefono_contacto']?.toString() ?? '',
    );
    final descCtrl = TextEditingController(
      text: ventaExistente?['descripcion']?.toString() ?? '',
    );

    String catElegida = ventaExistente?['categoria']?.toString() ?? 'Varios';
    if (!_categorias.contains(catElegida) || catElegida == 'Todas') {
      catElegida = 'Varios';
    }
    String condicion = ventaExistente?['condicion']?.toString() == 'Nuevo'
        ? 'Nuevo'
        : 'Usado';

    final List<String> fotosExistentes = esEdicion
        ? _extraerFotos(ventaExistente['fotos'])
        : [];
    final List<Uint8List> fotosNuevasBytes = [];
    bool guardando = false;

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final int totalFotos =
                fotosExistentes.length + fotosNuevasBytes.length;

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
                    Text(
                      esEdicion
                          ? '✏️ Editar Publicación'
                          : '🏷️ Publicar en Ventas Tartagal',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Podés subir hasta $_maxFotos fotos de distintos ángulos ($totalFotos/$_maxFotos) con encuadre.',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 14),

                    // FOTOS (HASTA 6 EN TIRA HORIZONTAL CON RECORTE)
                    SizedBox(
                      height: 92,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          // Fotos ya guardadas (en modo edición)
                          ...List.generate(fotosExistentes.length, (i) {
                            return Stack(
                              children: [
                                Container(
                                  width: 84,
                                  height: 84,
                                  margin: const EdgeInsets.only(
                                    right: 10,
                                    top: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    image: DecorationImage(
                                      image: NetworkImage(fotosExistentes[i]),
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 0,
                                  right: 6,
                                  child: GestureDetector(
                                    onTap: () {
                                      setModalState(() {
                                        fotosExistentes.removeAt(i);
                                      });
                                    },
                                    child: const CircleAvatar(
                                      radius: 11,
                                      backgroundColor: Colors.red,
                                      child: Icon(
                                        Icons.close,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }),

                          // Fotos nuevas recién recortadas
                          ...List.generate(fotosNuevasBytes.length, (i) {
                            return Stack(
                              children: [
                                Container(
                                  width: 84,
                                  height: 84,
                                  margin: const EdgeInsets.only(
                                    right: 10,
                                    top: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    image: DecorationImage(
                                      image: MemoryImage(fotosNuevasBytes[i]),
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 0,
                                  right: 6,
                                  child: GestureDetector(
                                    onTap: () {
                                      setModalState(() {
                                        fotosNuevasBytes.removeAt(i);
                                      });
                                    },
                                    child: const CircleAvatar(
                                      radius: 11,
                                      backgroundColor: Colors.red,
                                      child: Icon(
                                        Icons.close,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }),

                          // Botón agregar foto con encuadre
                          if (totalFotos < _maxFotos)
                            GestureDetector(
                              onTap: () async {
                                final bytes = await _elegirYRecortarFoto(ctx);
                                if (bytes != null) {
                                  setModalState(() {
                                    fotosNuevasBytes.add(bytes);
                                  });
                                }
                              },
                              child: Container(
                                width: 84,
                                height: 84,
                                margin: const EdgeInsets.only(top: 4),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFF00B4D8),
                                    width: 1.5,
                                  ),
                                  color: const Color(0xFF00B4D8)
                                      .withValues(alpha: 0.08),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.add_a_photo,
                                      color: Color(0xFF00B4D8),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Foto ${totalFotos + 1}/$_maxFotos',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF00B4D8),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: tituloCtrl,
                      decoration: const InputDecoration(
                        labelText: '¿Qué vendés? *',
                        hintText:
                            'Ej: Moto 110cc, Celular Samsung, Bicicleta...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: precioCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Precio (\$)',
                              hintText: '0 = Consultar',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: catElegida,
                            decoration: const InputDecoration(
                              labelText: 'Categoría',
                              border: OutlineInputBorder(),
                            ),
                            items: _categorias
                                .where((c) => c != 'Todas')
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(
                                      c,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => catElegida = val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        ChoiceChip(
                          label: const Text('Usado'),
                          selected: condicion == 'Usado',
                          onSelected: (_) =>
                              setModalState(() => condicion = 'Usado'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Nuevo'),
                          selected: condicion == 'Nuevo',
                          onSelected: (_) =>
                              setModalState(() => condicion = 'Nuevo'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: telefonoCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'WhatsApp *',
                              hintText: '3873...',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: barrioCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Barrio / Zona',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Descripción / Detalles',
                        hintText: 'Estado, detalles, permutas, horarios...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00B4D8),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: guardando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(esEdicion ? Icons.save : Icons.publish),
                        label: Text(
                          guardando
                              ? 'Subiendo fotos y guardando...'
                              : (esEdicion
                                    ? 'Guardar Cambios'
                                    : 'Publicar Ahora (Gratis)'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onPressed: guardando
                            ? null
                            : () async {
                                if (tituloCtrl.text.trim().isEmpty ||
                                    telefonoCtrl.text.trim().isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Completá al menos el Título y tu WhatsApp.',
                                      ),
                                      backgroundColor: Colors.orange,
                                    ),
                                  );
                                  return;
                                }

                                setModalState(() => guardando = true);
                                try {
                                  final List<String> urlsFinales = [
                                    ...fotosExistentes,
                                  ];
                                  for (
                                    int i = 0;
                                    i < fotosNuevasBytes.length;
                                    i++
                                  ) {
                                    final u = await _subirFotoCloudinary(
                                      fotosNuevasBytes[i],
                                      'venta_${DateTime.now().millisecondsSinceEpoch}_$i.jpg',
                                    );
                                    if (u != null) urlsFinales.add(u);
                                  }

                                  final precioLimpio =
                                      double.tryParse(
                                        precioCtrl.text
                                            .replaceAll('.', '')
                                            .replaceAll(',', '.')
                                            .trim(),
                                      ) ??
                                      0;

                                  final Map<String, dynamic> payload = {
                                    'titulo': tituloCtrl.text.trim(),
                                    'descripcion': descCtrl.text.trim(),
                                    'precio': precioLimpio,
                                    'categoria': catElegida,
                                    'condicion': condicion,
                                    'barrio': barrioCtrl.text.trim(),
                                    'telefono_contacto': telefonoCtrl.text
                                        .trim(),
                                    'fotos': urlsFinales,
                                  };

                                  http.Response res;
                                  if (esEdicion) {
                                    res = await http.put(
                                      Uri.parse(
                                        '$_baseUrl/api/ventas/${ventaExistente['id']}',
                                      ),
                                      headers: {
                                        'Content-Type': 'application/json',
                                      },
                                      body: json.encode(payload),
                                    );
                                  } else {
                                    payload['usuario_id'] = _usuarioId;
                                    res = await http.post(
                                      Uri.parse('$_baseUrl/api/ventas'),
                                      headers: {
                                        'Content-Type': 'application/json',
                                      },
                                      body: json.encode(payload),
                                    );
                                  }

                                  if ((res.statusCode == 201 ||
                                          res.statusCode == 200) &&
                                      mounted) {
                                    if (sheetCtx.mounted) {
                                      Navigator.pop(sheetCtx);
                                    }
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          esEdicion
                                              ? '✅ ¡Publicación actualizada con éxito!'
                                              : '✅ ¡Publicación subida con éxito!',
                                        ),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                    await _cargarVentas();
                                  } else {
                                    setModalState(() => guardando = false);
                                    final err = json.decode(res.body);
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          err['error'] ?? 'No se pudo guardar.',
                                        ),
                                        backgroundColor: Colors.orange,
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
  // DETALLE DE UNA PUBLICACIÓN (EDITAR Y ELIMINAR PARA DUEÑO Y ADMIN)
  // ==========================================================
  Future<void> _mostrarDetalleVenta(Map<String, dynamic> venta) async {
    await _refrescarUsuarioId();
    if (!mounted) return;

    final fotos = _extraerFotos(venta['fotos']);
    final bool esDestacado = venta['destacado'] == true;
    final bool esMia = _esMia(venta);
    final bool puedeGestionar = _esAdmin || esMia;
    final int reportes =
        int.tryParse(venta['total_reportes']?.toString() ?? '0') ?? 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        int fotoIdx = 0;
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder: (_, scrollCtrl) {
                return SingleChildScrollView(
                  controller: scrollCtrl,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // GALERÍA DE FOTOS COMPLETA CON ZOOM Y ENCUADRE LIMPIO
                      Container(
                        height: 300,
                        color: Colors.black87,
                        child: fotos.isEmpty
                            ? const Center(
                                child: Icon(
                                  Icons.local_offer,
                                  size: 64,
                                  color: Colors.white54,
                                ),
                              )
                            : Stack(
                                children: [
                                  PageView.builder(
                                    itemCount: fotos.length,
                                    onPageChanged: (i) =>
                                        setModalState(() => fotoIdx = i),
                                    itemBuilder: (_, i) => InteractiveViewer(
                                      minScale: 1.0,
                                      maxScale: 3.0,
                                      child: Center(
                                        child: Image.network(
                                          fotos[i],
                                          fit: BoxFit.contain,
                                          width: double.infinity,
                                          height: double.infinity,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (fotos.length > 1)
                                    Positioned(
                                      bottom: 10,
                                      right: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Text(
                                          '${fotoIdx + 1} / ${fotos.length}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      ),

                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_esAdmin && reportes > 0)
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade50,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.red),
                                ),
                                child: Text(
                                  '🚩 Aviso #${venta['id']} tiene $reportes reporte(s) • Estado: ${(venta['estado'] ?? 'activo').toString().toUpperCase()}',
                                  style: TextStyle(
                                    color: Colors.red.shade800,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00B4D8)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${venta['categoria'] ?? 'Varios'} • ${venta['condicion'] ?? 'Usado'}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0077B6),
                                    ),
                                  ),
                                ),
                                if (esDestacado) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.amber,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      '★ DESTACADO',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _formatearPrecio(venta['precio']),
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0077B6),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              venta['titulo'] ?? '',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${venta['barrio'] ?? 'Tartagal'} • Publicado por ${venta['vendedor_nombre'] ?? 'Vecino'}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            if ((venta['descripcion'] ?? '')
                                .toString()
                                .trim()
                                .isNotEmpty) ...[
                              const Text(
                                'Descripción',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                venta['descripcion'].toString(),
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],

                            // BOTÓN WHATSAPP
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF25D366),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(Icons.chat),
                                label: const Text(
                                  'Consultar por WhatsApp',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onPressed: () => _abrirWhatsApp(
                                  venta['telefono_contacto']?.toString() ?? '',
                                  venta['titulo']?.toString() ?? '',
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // BOTONES DE GESTIÓN (DUEÑO O ADMIN): EDITAR Y ELIMINAR
                            if (puedeGestionar) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        color: Color(0xFF0077B6),
                                      ),
                                      label: const Text('Editar'),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _mostrarDialogoPublicar(
                                          ventaExistente: venta,
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.red,
                                        side: const BorderSide(
                                          color: Colors.red,
                                        ),
                                      ),
                                      icon: const Icon(Icons.delete_outline),
                                      label: const Text('Eliminar'),
                                      onPressed: () async {
                                        final ok =
                                            await _confirmarYEliminarVenta(
                                              venta,
                                            );
                                        if (ok && ctx.mounted) {
                                          Navigator.pop(ctx);
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              if (esMia && venta['estado'] == 'activo') ...[
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    icon: const Icon(
                                      Icons.check_circle_outline,
                                      color: Colors.green,
                                    ),
                                    label: const Text('Marcar como Vendido'),
                                    onPressed: () async {
                                      await http.put(
                                        Uri.parse(
                                          '$_baseUrl/api/ventas/${venta['id']}/estado',
                                        ),
                                        headers: {
                                          'Content-Type': 'application/json',
                                        },
                                        body: json.encode({
                                          'estado': 'vendido',
                                        }),
                                      );
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _cargarVentas();
                                    },
                                  ),
                                ),
                              ],
                            ],

                            // CONTROLES EXCLUSIVOS DE ADMIN (DESTACAR / LIMPIAR REPORTES)
                            if (_esAdmin) ...[
                              const SizedBox(height: 8),
                              if (reportes > 0 || venta['estado'] == 'oculto')
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green.shade700,
                                        foregroundColor: Colors.white,
                                      ),
                                      icon: const Icon(Icons.check_circle),
                                      label: const Text(
                                        'Limpiar Reportes y Mantener Activo',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      onPressed: () async {
                                        await http.put(
                                          Uri.parse(
                                            '$_baseUrl/api/admin/ventas/${venta['id']}/limpiar-reportes',
                                          ),
                                        );
                                        if (ctx.mounted) Navigator.pop(ctx);
                                        await _cargarVentas();
                                        await _cargarContadorReportadas();
                                      },
                                    ),
                                  ),
                                ),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  icon: Icon(
                                    esDestacado
                                        ? Icons.star_border
                                        : Icons.star,
                                    color: Colors.amber.shade700,
                                  ),
                                  label: Text(
                                    esDestacado
                                        ? 'Quitar Destacado VIP'
                                        : 'Destacar Aviso (VIP)',
                                  ),
                                  onPressed: () async {
                                    await http.put(
                                      Uri.parse(
                                        '$_baseUrl/api/admin/ventas/${venta['id']}/destacar',
                                      ),
                                      headers: {
                                        'Content-Type': 'application/json',
                                      },
                                      body: json.encode({
                                        'destacado': !esDestacado,
                                      }),
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    await _cargarVentas();
                                  },
                                ),
                              ),
                            ] else if (!esMia) ...[
                              Center(
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.red.shade400,
                                  ),
                                  icon: const Icon(
                                    Icons.flag_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Reportar publicación'),
                                  onPressed: () async {
                                    await http.post(
                                      Uri.parse(
                                        '$_baseUrl/api/ventas/${venta['id']}/reportar',
                                      ),
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Reporte enviado al administrador.',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // ==========================================================
  // MIS PUBLICACIONES (EDITAR, MARCAR COMO VENDIDO O ELIMINAR)
  // ==========================================================
  Future<void> _mostrarMisPublicaciones() async {
    await _refrescarUsuarioId();
    final uid = _usuarioId;

    if (uid == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Iniciá sesión para ver tus avisos.')),
      );
      return;
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return SizedBox(
              height: MediaQuery.of(context).size.height * 0.68,
              child: FutureBuilder<http.Response>(
                future: http.get(
                  Uri.parse('$_baseUrl/api/usuarios/$uid/ventas'),
                ),
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final List<dynamic> mias =
                      (snap.hasData && snap.data!.statusCode == 200)
                      ? json.decode(snap.data!.body)
                      : [];

                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Text(
                          'Mis Publicaciones de Venta',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Divider(),
                        if (mias.isEmpty)
                          const Expanded(
                            child: Center(
                              child: Text(
                                'Todavía no publicaste nada en Ventas.',
                              ),
                            ),
                          )
                        else
                          Expanded(
                            child: ListView.separated(
                              itemCount: mias.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final v = mias[i];
                                final vendido = v['estado'] == 'vendido';
                                return ListTile(
                                  title: Text(
                                    v['titulo'] ?? '',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      decoration: vendido
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${_formatearPrecio(v['precio'])} • ${vendido ? "VENDIDO" : "ACTIVO"}',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Editar publicación',
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          color: Color(0xFF0077B6),
                                        ),
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _mostrarDialogoPublicar(
                                            ventaExistente: v,
                                          );
                                        },
                                      ),
                                      if (!vendido)
                                        IconButton(
                                          tooltip: 'Marcar como vendido',
                                          icon: const Icon(
                                            Icons.check_circle_outline,
                                            color: Colors.green,
                                          ),
                                          onPressed: () async {
                                            await http.put(
                                              Uri.parse(
                                                '$_baseUrl/api/ventas/${v['id']}/estado',
                                              ),
                                              headers: {
                                                'Content-Type':
                                                    'application/json',
                                              },
                                              body: json.encode({
                                                'estado': 'vendido',
                                              }),
                                            );
                                            setModalState(() {});
                                            _cargarVentas();
                                          },
                                        ),
                                      IconButton(
                                        tooltip: 'Eliminar publicación',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.red,
                                        ),
                                        onPressed: () async {
                                          final ok =
                                              await _confirmarYEliminarVenta(v);
                                          if (ok) setModalState(() {});
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Ventas Tartagal',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_esAdmin)
            IconButton(
              tooltip: 'Ver ventas reportadas',
              icon: Badge(
                isLabelVisible: _cantReportadas > 0,
                label: Text('$_cantReportadas'),
                child: const Icon(Icons.flag, color: Colors.red),
              ),
              onPressed: _mostrarVentasReportadasAdmin,
            ),
          TextButton.icon(
            onPressed: _mostrarMisPublicaciones,
            icon: const Icon(Icons.inventory_2_outlined, size: 18),
            label: const Text('Mis Avisos'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF00B4D8),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_a_photo),
        label: const Text(
          'Vender',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        onPressed: () => _mostrarDialogoPublicar(),
      ),
      body: Column(
        children: [
          // BUSCADOR
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _cargarVentas(),
              decoration: InputDecoration(
                hintText: 'Buscar motos, celulares, muebles, alquileres...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                          _cargarVentas();
                        },
                      )
                    : null,
                filled: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // CATEGORÍAS DE VENTAS
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _categorias.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = _categorias[i];
                final selected = _categoriaActual == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  selectedColor: const Color(0xFF00B4D8),
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : null,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (_) {
                    setState(() => _categoriaActual = cat);
                    _cargarVentas();
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 6),

          // GRILLA DE PRODUCTOS
          Expanded(
            child: RefreshIndicator(
              onRefresh: _cargarUsuarioYVentas,
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _ventas.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 90),
                        Icon(
                          Icons.local_offer_outlined,
                          size: 64,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 12),
                        Center(
                          child: Text(
                            'Todavía no hay publicaciones en esta categoría.\n¡Sé el primero en publicar gratis!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      ],
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 84),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 0.72,
                          ),
                      itemCount: _ventas.length,
                      itemBuilder: (_, i) {
                        final v = _ventas[i];
                        final fotos = _extraerFotos(v['fotos']);
                        final bool destacado = v['destacado'] == true;
                        final int reportes =
                            int.tryParse(
                              v['total_reportes']?.toString() ?? '0',
                            ) ??
                            0;

                        return GestureDetector(
                          onTap: () => _mostrarDetalleVenta(v),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: (_esAdmin && reportes > 0)
                                    ? Colors.red
                                    : (destacado
                                          ? Colors.amber
                                          : (isDark
                                                ? Colors.white12
                                                : Colors.black12)),
                                width: ((_esAdmin && reportes > 0) || destacado)
                                    ? 2
                                    : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AspectRatio(
                                  aspectRatio: 1,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (fotos.isNotEmpty)
                                        Image.network(
                                          fotos.first,
                                          fit: BoxFit.cover,
                                          alignment: Alignment.center,
                                        )
                                      else
                                        Container(
                                          color: isDark
                                              ? Colors.white10
                                              : Colors.grey.shade200,
                                          child: const Icon(
                                            Icons.image_outlined,
                                            size: 40,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      if (_esAdmin && reportes > 0)
                                        Positioned(
                                          top: 6,
                                          right: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.red,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '🚩 $reportes',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (destacado)
                                        Positioned(
                                          top: 6,
                                          left: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.amber,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              '★ VIP',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.black,
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (fotos.length > 1)
                                        Positioned(
                                          bottom: 6,
                                          left: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black54,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '📷 ${fotos.length}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                              ),
                                            ),
                                          ),
                                        ),
                                      Positioned(
                                        bottom: 6,
                                        right: 6,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            v['condicion'] ?? 'Usado',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _formatearPrecio(v['precio']),
                                              style: const TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF0077B6),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              v['titulo'] ?? '',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                        Text(
                                          '📍 ${v['barrio'] ?? 'Tartagal'}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
