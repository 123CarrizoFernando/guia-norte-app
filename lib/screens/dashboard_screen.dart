import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'editar_perfil_screen.dart';
import 'crear_perfil_screen.dart';
import 'main_screen.dart';
import 'visor_imagenes_screen.dart';
import 'reproductor_video_screen.dart';
import '../main.dart';

class DashboardScreen extends StatefulWidget {
  final int usuarioId;
  const DashboardScreen({super.key, required this.usuarioId});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? perfilData;
  List<dynamic> miGaleria = [];
  List<dynamic> misNotificaciones = [];
  bool isLoading = true;
  bool isUploading = false;
  bool isUploadingPortada = false;

  static const String aliasPago = 'ajeno.buzo.esmere.mp';

  @override
  void initState() {
    super.initState();
    cargarPerfilYGaleria();
  }

  int _asInt(dynamic val) => int.tryParse(val?.toString() ?? '0') ?? 0;

  String _cortarHora(dynamic raw, String fallback) {
    final s = raw?.toString().trim() ?? '';
    if (s.length >= 5 && s.contains(':')) {
      return s.substring(0, 5);
    }
    return fallback;
  }

  String _normalizarUrlRed(String raw, String tipo) {
    final limpio = raw.trim();
    if (limpio.isEmpty) return '';
    if (limpio.startsWith('http://') || limpio.startsWith('https://')) {
      return limpio;
    }
    if (limpio.contains('.com') || limpio.contains('.ar')) {
      return 'https://$limpio';
    }
    final usuario = limpio.replaceAll('@', '').trim();
    if (tipo == 'instagram') {
      return 'https://www.instagram.com/$usuario/';
    }
    return 'https://www.facebook.com/$usuario';
  }

  Future<void> _abrirEnlace(String raw, String tipo) async {
    final urlStr = _normalizarUrlRed(raw, tipo);
    if (urlStr.isEmpty) return;
    try {
      await launchUrl(Uri.parse(urlStr), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Error abriendo enlace: $e');
    }
  }

  Future<void> _irAEditarPerfil() async {
    if (perfilData == null) return;
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditarPerfilScreen(perfilData: perfilData!),
      ),
    );
    if (result == true && mounted) {
      setState(() => isLoading = true);
      cargarPerfilYGaleria();
    }
  }

  Widget _buildLogoInstagram({double size = 20}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: const LinearGradient(
          colors: [
            Color(0xFFF58529),
            Color(0xFFDD2A7B),
            Color(0xFF8134AF),
            Color(0xFF515BD4),
          ],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ),
      ),
      child: Center(
        child: Container(
          width: size * 0.56,
          height: size * 0.56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.16),
            border: Border.all(color: Colors.white, width: size * 0.08),
          ),
          child: Center(
            child: Container(
              width: size * 0.24,
              height: size * 0.24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: size * 0.08),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogoFacebook({double size = 20}) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0xFF1877F2),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          'f',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: size * 0.72,
            height: 1.05,
          ),
        ),
      ),
    );
  }

  bool _debeMostrarRecordatorioPago(Map<String, dynamic>? perfil) {
    if (perfil == null) return false;
    final int planId = _asInt(perfil['plan_id']);
    if (planId <= 1) return false;
    if (perfil['estado_pago'] == 'pendiente') return false;

    final String? fechaStr = perfil['fecha_vencimiento_plan']?.toString();
    if (fechaStr == null || fechaStr.isEmpty) return false;

    final DateTime? fechaVenc = DateTime.tryParse(fechaStr.split('T')[0]);
    if (fechaVenc == null) return false;

    final DateTime hoy = DateTime.now();
    final bool venceEsteMes =
        fechaVenc.year == hoy.year && fechaVenc.month == hoy.month;
    final bool estaDentroDelPlazo = hoy.day >= 1 && hoy.day <= 10;

    return venceEsteMes && estaDentroDelPlazo;
  }

  Future<void> cargarPerfilYGaleria() async {
    try {
      final urlPerfil = Uri.parse(
        'https://guia-norte-backend-q7ah.onrender.com/api/usuarios/${widget.usuarioId}/perfil',
      );
      final responsePerfil = await http.get(urlPerfil);

      if (responsePerfil.statusCode == 200) {
        final data = json.decode(responsePerfil.body);
        if (mounted) setState(() => perfilData = data);

        final urlGaleria = Uri.parse(
          'https://guia-norte-backend-q7ah.onrender.com/api/perfiles/${data['id']}/galeria',
        );
        final responseGaleria = await http.get(urlGaleria);

        if (responseGaleria.statusCode == 200 && mounted) {
          setState(() => miGaleria = json.decode(responseGaleria.body));
        }

        final urlNotif = Uri.parse(
          'https://guia-norte-backend-q7ah.onrender.com/api/perfiles/${data['id']}/notificaciones-actividad',
        );
        final resNotif = await http.get(urlNotif);
        if (resNotif.statusCode == 200 && mounted) {
          setState(() => misNotificaciones = json.decode(resNotif.body));
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  // ==========================================
  // MODAL DE CAMPANITA: VER SUSCRIPTORES, RESEÑAS Y REACCIONES
  // ==========================================
  Future<void> _mostrarMisNotificaciones() async {
    if (perfilData == null) return;

    http.put(
      Uri.parse(
        'https://guia-norte-backend-q7ah.onrender.com/api/perfiles/${perfilData!['id']}/notificaciones-actividad/leer',
      ),
    );

    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_active, color: Colors.amber),
                  SizedBox(width: 8),
                  Text(
                    'Actividad de mi Negocio',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Divider(),
              Expanded(
                child: misNotificaciones.isEmpty
                    ? const Center(
                        child: Text(
                          'Aún no tienes notificaciones de suscriptores, reseñas o reacciones.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        itemCount: misNotificaciones.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final n = misNotificaciones[i];
                          final String tipo = (n['tipo'] ?? '').toString();

                          IconData icono = Icons.notifications_active;
                          Color colorIcono = Colors.amber.shade800;

                          if (tipo == 'resena') {
                            icono = Icons.star;
                            colorIcono = Colors.amber;
                          } else if (tipo == 'like') {
                            icono = Icons.thumb_up;
                            colorIcono = Colors.green;
                          } else if (tipo == 'dislike') {
                            icono = Icons.thumb_down;
                            colorIcono = Colors.redAccent;
                          } else if (tipo == 'suscripcion') {
                            icono = Icons.people_alt;
                            colorIcono = const Color(0xFF00B4D8);
                          }

                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: colorIcono.withValues(
                                alpha: 0.15,
                              ),
                              child: Icon(icono, color: colorIcono, size: 20),
                            ),
                            title: Text(
                              n['titulo'] ?? '',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              n['mensaje'] ?? '',
                              style: const TextStyle(fontSize: 13),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
    cargarPerfilYGaleria();
  }

  String _obtenerMiniaturaCloudinary(String url, String? tipo) {
    if (tipo == 'video' && url.contains('/video/upload/')) {
      return url.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '.jpg');
    }
    return url;
  }

  // ==========================================
  // SUBIR O CAMBIAR FOTO DE PORTADA EXCLUSIVA (Formato Panorámico 16:9)
  // ==========================================
  Future<void> _cambiarFotoPortada() async {
    final picker = ImagePicker();
    final XFile? imagen = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (imagen == null) return;

    if (!mounted) return;
    final CroppedFile? croppedFile = await ImageCropper().cropImage(
      sourcePath: imagen.path,
      aspectRatio: const CropAspectRatio(ratioX: 16, ratioY: 9),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Centrar y Encuadrar Portada',
          toolbarColor: const Color(0xFF0b0f19),
          toolbarWidgetColor: Colors.white,
          lockAspectRatio: true,
        ),
        IOSUiSettings(title: 'Encuadrar Portada', aspectRatioLockEnabled: true),
        WebUiSettings(context: context),
      ],
    );

    if (croppedFile == null) return;

    setState(() => isUploadingPortada = true);

    try {
      final bytes = await croppedFile.readAsBytes();
      const cloudName = 'ymlcqawz';
      final urlCloudinary = Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
      );
      final request = http.MultipartRequest('POST', urlCloudinary)
        ..fields['upload_preset'] = 'guia_norte_preset';
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: 'portada.jpg'),
      );

      final responseCloudinary = await request.send();
      if (responseCloudinary.statusCode == 200) {
        final responseData = await responseCloudinary.stream.toBytes();
        final jsonMap = json.decode(utf8.decode(responseData));
        final secureUrl = jsonMap['secure_url'];

        await http.put(
          Uri.parse(
            'https://guia-norte-backend-q7ah.onrender.com/api/perfiles/${perfilData!['id']}/portada',
          ),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'portada_url': secureUrl}),
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('¡Foto de portada actualizada con éxito!'),
              backgroundColor: Colors.green,
            ),
          );
        }
        cargarPerfilYGaleria();
      }
    } catch (e) {
      debugPrint('Error al subir portada: $e');
    } finally {
      if (mounted) setState(() => isUploadingPortada = false);
    }
  }

  // ==========================================
  // REEMPLAZAR / EDITAR UNA FOTO EXISTENTE DEL PORTAFOLIO
  // ==========================================
  Future<void> _editarFotoGaleria(int fotoId) async {
    final picker = ImagePicker();
    final XFile? nuevaImagen = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
    );
    if (nuevaImagen == null) return;

    setState(() => isUploading = true);

    try {
      final bytes = await nuevaImagen.readAsBytes();
      const cloudName = 'ymlcqawz';
      final urlCloudinary = Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
      );
      final request = http.MultipartRequest('POST', urlCloudinary)
        ..fields['upload_preset'] = 'guia_norte_preset';
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: nuevaImagen.name),
      );

      final responseCloudinary = await request.send();
      if (responseCloudinary.statusCode == 200) {
        final responseData = await responseCloudinary.stream.toBytes();
        final jsonMap = json.decode(utf8.decode(responseData));
        final secureUrl = jsonMap['secure_url'];

        final resp = await http.put(
          Uri.parse(
            'https://guia-norte-backend-q7ah.onrender.com/api/galeria/$fotoId',
          ),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'imagen_url': secureUrl}),
        );

        if (resp.statusCode == 200 && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Imagen reemplazada correctamente'),
              backgroundColor: Colors.green,
            ),
          );
          cargarPerfilYGaleria();
        }
      }
    } catch (e) {
      debugPrint('Error editando foto: $e');
    } finally {
      if (mounted) setState(() => isUploading = false);
    }
  }

  // ==========================================
  // ELIMINAR UNA FOTO O VIDEO DEL PORTAFOLIO
  // ==========================================
  Future<void> _eliminarItemGaleria(int fotoId, bool esVideo) async {
    final bool? confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(esVideo ? '¿Eliminar video?' : '¿Eliminar foto?'),
        content: const Text(
          'Se quitará de tu portafolio público de forma permanente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      final resp = await http.delete(
        Uri.parse(
          'https://guia-norte-backend-q7ah.onrender.com/api/galeria/$fotoId',
        ),
      );
      if (resp.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Eliminado de tu portafolio'),
            backgroundColor: Colors.redAccent,
          ),
        );
        cargarPerfilYGaleria();
      }
    } catch (e) {
      debugPrint('Error eliminando archivo: $e');
    }
  }

  Future<void> _mostrarDialogoPagoPlan(
    int planId,
    String nombrePlan,
    String precioMensual,
    String precioAnual,
    String linkMp, {
    bool esRenovacion = false,
  }) async {
    String metodoElegido = 'Transferencia Bancaria / Alias';
    String periodoElegido = 'mensual';
    final comprobanteCtrl = TextEditingController();
    bool enviando = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final precioMostrar = periodoElegido == 'anual'
                ? precioAnual
                : precioMensual;

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${esRenovacion ? "Renovar" : "Activar"} $nombrePlan ($precioMostrar)',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '• Si abonas después del día 15, te bonificamos el resto de este mes + todo el mes siguiente completo.\n• Las renovaciones se abonan del 1 al 10 de cada mes.\n• Con el pago anual ahorras 2 meses y te olvidas por 1 año.',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: Text('Mensual ($precioMensual)'),
                            selected: periodoElegido == 'mensual',
                            onSelected: (_) =>
                                setModalState(() => periodoElegido = 'mensual'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: Text('🔥 Anual ($precioAnual)'),
                            selected: periodoElegido == 'anual',
                            onSelected: (_) =>
                                setModalState(() => periodoElegido = 'anual'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: metodoElegido,
                      decoration: InputDecoration(
                        labelText: 'Método de Pago',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Transferencia Bancaria / Alias',
                          child: Text('Transferencia / CBU / Alias'),
                        ),
                        DropdownMenuItem(
                          value: 'Mercado Pago (Link)',
                          child: Text('Pagar con Mercado Pago (Link)'),
                        ),
                        DropdownMenuItem(
                          value: 'Efectivo / Rapipago / Presencial',
                          child: Text('Efectivo / Rapipago / Presencial'),
                        ),
                      ],
                      onChanged: (val) =>
                          setModalState(() => metodoElegido = val!),
                    ),
                    const SizedBox(height: 12),

                    if (metodoElegido == 'Mercado Pago (Link)')
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.open_in_new),
                          label: Text('Abrir Link de Pago ($precioMostrar)'),
                          onPressed: () async {
                            await launchUrl(
                              Uri.parse(linkMp),
                              mode: LaunchMode.externalApplication,
                            );
                          },
                        ),
                      ),

                    if (metodoElegido == 'Transferencia Bancaria / Alias')
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Transfiere al Alias:',
                                  style: TextStyle(fontSize: 12),
                                ),
                                Text(
                                  aliasPago,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy),
                              onPressed: () {
                                Clipboard.setData(
                                  const ClipboardData(text: aliasPago),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Alias copiado'),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 16),
                    TextField(
                      controller: comprobanteCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nº de Comprobante o Nombre del Titular',
                        hintText: 'Ej: Comprobante #48291 o Juan Pérez',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                        icon: enviando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle),
                        label: Text(
                          enviando
                              ? 'Enviando solicitud...'
                              : 'Ya pagué - Enviar para Verificación',
                        ),
                        onPressed: enviando
                            ? null
                            : () async {
                                if (comprobanteCtrl.text.trim().isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Por favor escribe el Nº de comprobante o nombre de quien transfirió',
                                      ),
                                      backgroundColor: Colors.deepOrange,
                                    ),
                                  );
                                  return;
                                }

                                setModalState(() => enviando = true);
                                try {
                                  final resp = await http.post(
                                    Uri.parse(
                                      'https://guia-norte-backend-q7ah.onrender.com/api/perfiles/${perfilData!['id']}/solicitar-plan',
                                    ),
                                    headers: {
                                      'Content-Type': 'application/json',
                                    },
                                    body: json.encode({
                                      'plan_solicitado_id': planId,
                                      'periodo_pago': periodoElegido,
                                      'metodo_pago': metodoElegido,
                                      'comprobante_info': comprobanteCtrl.text
                                          .trim(),
                                    }),
                                  );

                                  if (resp.statusCode == 200) {
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '¡Solicitud enviada! Verificaremos tu depósito y activaremos tu plan.',
                                        ),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                    cargarPerfilYGaleria();
                                  } else {
                                    setModalState(() => enviando = false);
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'No se pudo enviar la solicitud. Intentá nuevamente.',
                                        ),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  setModalState(() => enviando = false);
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

  Future<void> _subirFotoGaleria() async {
    final int planActual = _asInt(perfilData?['plan_id']);
    final int limiteFotos = planActual == 3 ? 20 : (planActual == 2 ? 10 : 3);
    final int fotosActuales = miGaleria
        .where((item) => (item['tipo'] ?? 'imagen') == 'imagen')
        .length;

    if (fotosActuales >= limiteFotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            planActual == 3
                ? 'Alcanzaste el máximo de 20 fotos del Plan Premium.'
                : 'Alcanzaste el límite de $limiteFotos fotos de tu plan. ¡Mejora tu plan para subir hasta 20 fotos y 2 videos!',
          ),
          backgroundColor: Colors.deepOrange,
        ),
      );
      return;
    }

    final picker = ImagePicker();
    final XFile? imagen = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
    );
    if (imagen == null) return;

    setState(() => isUploading = true);

    try {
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

      final responseCloudinary = await request.send();
      if (responseCloudinary.statusCode == 200) {
        final responseData = await responseCloudinary.stream.toBytes();
        final jsonMap = json.decode(utf8.decode(responseData));
        final secureUrl = jsonMap['secure_url'];

        final respBackend = await http.post(
          Uri.parse(
            'https://guia-norte-backend-q7ah.onrender.com/api/perfiles/${perfilData!['id']}/galeria',
          ),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'imagen_url': secureUrl, 'tipo': 'imagen'}),
        );

        if (respBackend.statusCode == 403 && mounted) {
          final err = json.decode(respBackend.body);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(err['error'] ?? 'Límite de fotos alcanzado'),
              backgroundColor: Colors.deepOrange,
            ),
          );
        }
        cargarPerfilYGaleria();
      }
    } catch (e) {
      debugPrint('Error al subir foto: $e');
    } finally {
      if (mounted) setState(() => isUploading = false);
    }
  }

  Future<void> _subirVideoGaleria() async {
    final int planActual = _asInt(perfilData?['plan_id']);
    if (planActual != 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Subir videos (hasta 2) es un beneficio exclusivo del Plan Premium.',
          ),
          backgroundColor: Colors.amber,
        ),
      );
      return;
    }

    final int videosActuales = miGaleria
        .where((item) => item['tipo'] == 'video')
        .length;
    if (videosActuales >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alcanzaste el límite de 2 videos del Plan Premium.'),
          backgroundColor: Colors.deepOrange,
        ),
      );
      return;
    }

    final picker = ImagePicker();
    final XFile? video = await picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (video == null) return;

    setState(() => isUploading = true);

    try {
      final bytes = await video.readAsBytes();
      const cloudName = 'ymlcqawz';
      final urlCloudinary = Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/video/upload',
      );
      final request = http.MultipartRequest('POST', urlCloudinary)
        ..fields['upload_preset'] = 'guia_norte_preset';
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: video.name),
      );

      final responseCloudinary = await request.send();
      if (responseCloudinary.statusCode == 200) {
        final responseData = await responseCloudinary.stream.toBytes();
        final jsonMap = json.decode(utf8.decode(responseData));
        final secureUrl = jsonMap['secure_url'];

        final respBackend = await http.post(
          Uri.parse(
            'https://guia-norte-backend-q7ah.onrender.com/api/perfiles/${perfilData!['id']}/galeria',
          ),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'imagen_url': secureUrl, 'tipo': 'video'}),
        );

        if (respBackend.statusCode == 201 && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('¡Video subido con éxito a tu portafolio!'),
              backgroundColor: Colors.green,
            ),
          );
        }
        cargarPerfilYGaleria();
      }
    } catch (e) {
      debugPrint('Error al subir video: $e');
    } finally {
      if (mounted) setState(() => isUploading = false);
    }
  }

  Future<void> _cerrarSesion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('profesional_id');
    await prefs.remove('rol_usuario');

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const MainScreen(initialIndex: 0),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final int planActual = _asInt(perfilData?['plan_id']) == 0
        ? 1
        : _asInt(perfilData?['plan_id']);
    final int limiteFotos = planActual == 3 ? 20 : (planActual == 2 ? 10 : 3);
    final int fotosSubidas = miGaleria
        .where((item) => (item['tipo'] ?? 'imagen') == 'imagen')
        .length;
    final int videosSubidos = miGaleria
        .where((item) => item['tipo'] == 'video')
        .length;

    final int noLeidas = misNotificaciones
        .where((n) => n['leida'] == false)
        .length;

    final bool mostrarAlertaRenovacion = _debeMostrarRecordatorioPago(
      perfilData,
    );

    final String igText = (perfilData?['instagram'] ?? '').toString().trim();
    final String fbText = (perfilData?['facebook'] ?? '').toString().trim();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Mi Panel',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (perfilData != null)
            IconButton(
              icon: Badge(
                isLabelVisible: noLeidas > 0,
                label: Text('$noLeidas'),
                child: const Icon(Icons.notifications_outlined),
              ),
              tooltip: 'Ver actividad (Suscriptores y Reseñas)',
              onPressed: _mostrarMisNotificaciones,
            ),
          IconButton(
            icon: Icon(
              isDark ? Icons.light_mode : Icons.dark_mode,
              color: Theme.of(context).primaryColor,
            ),
            onPressed: () {
              themeNotifier.value = isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _cerrarSesion,
            tooltip: 'Cerrar Sesión',
          ),
        ],
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).primaryColor,
              ),
            )
          : perfilData == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? Colors.white10 : Colors.black12,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 40,
                        backgroundColor: Theme.of(context).primaryColor
                            .withValues(alpha: 0.15),
                        child: Icon(
                          Icons.person,
                          size: 44,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        FirebaseAuth.instance.currentUser?.displayName ??
                            'Vecino de Tartagal',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).textTheme.bodyLarge?.color,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        FirebaseAuth.instance.currentUser?.email ??
                            'Cuenta de Cliente Activa',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          '✓ Cuenta de Cliente Verificada',
                          style: TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Con tu cuenta puedes guardar comercios en Favoritos, suscribirte a tiendas y dejar reseñas en Tartagal.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context).primaryColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.storefront),
                          label: const Text(
                            'Quiero Publicar mi Negocio / Oficio',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CrearPerfilScreen(
                                  usuarioId: widget.usuarioId,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : RefreshIndicator(
              color: Theme.of(context).primaryColor,
              backgroundColor: Theme.of(context).cardColor,
              onRefresh: cargarPerfilYGaleria,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (mostrarAlertaRenovacion) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber.shade800),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.notifications_active,
                              color: Colors.deepOrange,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Recordatorio: Tienes hasta el día 10 de este mes para abonar la renovación de tu plan (${perfilData!['fecha_vencimiento_plan'] != null ? "Vence: ${perfilData!['fecha_vencimiento_plan'].toString().split('T')[0]}" : "Del 1 al 10"}).',
                                style: const TextStyle(
                                  color: Colors.black87,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Rendimiento de mi Negocio',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).textTheme.bodyLarge?.color,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _mostrarMisNotificaciones,
                          icon: Badge(
                            isLabelVisible: noLeidas > 0,
                            label: Text('$noLeidas'),
                            child: const Icon(
                              Icons.notifications_active_outlined,
                              size: 18,
                            ),
                          ),
                          label: const Text('Actividad'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.visibility,
                                  color: Color(0xFF00B4D8),
                                  size: 26,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${_asInt(perfilData!['visitas_perfil'])}',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color,
                                  ),
                                ),
                                const Text(
                                  'Visitas',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.chat,
                                  color: Color(0xFF25D366),
                                  size: 26,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${_asInt(perfilData!['clics_whatsapp'])}',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color,
                                  ),
                                ),
                                const Text(
                                  'WhatsApp',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.people_alt,
                                  color: Colors.amber,
                                  size: 26,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${_asInt(perfilData!['total_suscriptores'])}',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color,
                                  ),
                                ),
                                const Text(
                                  'Suscriptores',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.thumb_up_alt,
                                  color: Colors.green,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_asInt(perfilData!['total_likes'])} Me gusta',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.thumb_down_alt,
                                  color: Colors.redAccent,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_asInt(perfilData!['total_dislikes'])} No me gusta',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // TARJETA PRINCIPAL DE PERFIL Y PORTADA CENTRADA 16:9
                    // ==========================================
                    Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? Colors.white10 : Colors.black12,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          GestureDetector(
                            onTap: _cambiarFotoPortada,
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Container(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1E293B)
                                      : Colors.blue.shade50,
                                  image:
                                      perfilData!['portada_url'] != null &&
                                          perfilData!['portada_url']
                                              .toString()
                                              .isNotEmpty
                                      ? DecorationImage(
                                          image: NetworkImage(
                                            perfilData!['portada_url'],
                                          ),
                                          fit: BoxFit.cover,
                                          alignment: Alignment.center,
                                        )
                                      : null,
                                ),
                                child: Stack(
                                  children: [
                                    Container(color: Colors.black26),
                                    Positioned(
                                      bottom: 10,
                                      right: 10,
                                      child: isUploadingPortada
                                          ? const CircleAvatar(
                                              backgroundColor: Colors.black54,
                                              child: SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2,
                                                    ),
                                              ),
                                            )
                                          : Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.black54,
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.panorama,
                                                    color: Colors.white,
                                                    size: 16,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    perfilData!['portada_url'] !=
                                                            null
                                                        ? 'Cambiar Portada'
                                                        : 'Subir Portada',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          Padding(
                            padding: const EdgeInsets.all(20.0),
                            child: Column(
                              children: [
                                Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isDark
                                        ? const Color(0xFF2A3143)
                                        : Colors.grey[200],
                                    border: Border.all(
                                      color: Theme.of(context).primaryColor,
                                      width: 2,
                                    ),
                                    image: perfilData!['logo_url'] != null
                                        ? DecorationImage(
                                            image: NetworkImage(
                                              perfilData!['logo_url'],
                                            ),
                                            fit: BoxFit.cover,
                                          )
                                        : null,
                                  ),
                                  child: perfilData!['logo_url'] == null
                                      ? Icon(
                                          Icons.store,
                                          size: 38,
                                          color: Theme.of(context).primaryColor,
                                        )
                                      : null,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  perfilData!['nombre_comercial'] ?? '',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                if (perfilData!['categoria_nombre'] != null &&
                                    perfilData!['rubro_nombre'] != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    '${perfilData!['categoria_nombre']} • ${perfilData!['rubro_nombre']}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Theme.of(context).primaryColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  'Horario: ${_cortarHora(perfilData!['hora_apertura'], '08:00')} a ${_cortarHora(perfilData!['hora_cierre'], '20:00')}',
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.color,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 14),

                                // LOGOS Y ACCESO RÁPIDO A INSTAGRAM Y FACEBOOK
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: igText.isNotEmpty
                                          ? () => _abrirEnlace(
                                              igText,
                                              'instagram',
                                            )
                                          : _irAEditarPerfil,
                                      icon: _buildLogoInstagram(size: 18),
                                      label: Text(
                                        igText.isNotEmpty
                                            ? 'Instagram'
                                            : '+ Instagram',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                          color: igText.isNotEmpty
                                              ? const Color(0xFFDD2A7B)
                                              : Colors.grey,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(
                                          color: igText.isNotEmpty
                                              ? const Color(0xFFDD2A7B)
                                              : Colors.grey.shade400,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: fbText.isNotEmpty
                                          ? () =>
                                                _abrirEnlace(fbText, 'facebook')
                                          : _irAEditarPerfil,
                                      icon: _buildLogoFacebook(size: 18),
                                      label: Text(
                                        fbText.isNotEmpty
                                            ? 'Facebook'
                                            : '+ Facebook',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                          color: fbText.isNotEmpty
                                              ? const Color(0xFF1877F2)
                                              : Colors.grey,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(
                                          color: fbText.isNotEmpty
                                              ? const Color(0xFF1877F2)
                                              : Colors.grey.shade400,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 14),
                                if (perfilData!['descripcion'] != null &&
                                    perfilData!['descripcion']
                                        .toString()
                                        .trim()
                                        .isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF0B101E)
                                          : Colors.grey[100],
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      perfilData!['descripcion'],
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.color,
                                        height: 1.4,
                                      ),
                                    ),
                                  )
                                else
                                  const Text(
                                    'Aún no has descrito tus servicios. ¡Toca "Editar" para contarle a tus clientes qué ofreces!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.amber,
                                      fontSize: 13,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                const SizedBox(height: 16),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: _irAEditarPerfil,
                                    icon: Icon(
                                      Icons.edit,
                                      color: Theme.of(context).primaryColor,
                                    ),
                                    label: Text(
                                      'Editar datos, redes, horario y rubro',
                                      style: TextStyle(
                                        color: Theme.of(context).primaryColor,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: Theme.of(context).primaryColor,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // SECCIÓN: MI PORTAFOLIO
                    // ==========================================
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Mi Portafolio',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.color,
                                ),
                              ),
                              Text(
                                planActual == 3
                                    ? 'Fotos: $fotosSubidas/20  •  Videos: $videosSubidos/2'
                                    : 'Fotos: $fotosSubidas/$limiteFotos (Plan ${planActual == 2 ? "Medio" : "Básico"})',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isUploading)
                          SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).primaryColor,
                            ),
                          )
                        else
                          Row(
                            children: [
                              TextButton.icon(
                                onPressed: _subirFotoGaleria,
                                icon: Icon(
                                  Icons.add_a_photo,
                                  color: Theme.of(context).primaryColor,
                                  size: 18,
                                ),
                                label: Text(
                                  '+ Foto',
                                  style: TextStyle(
                                    color: Theme.of(context).primaryColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (planActual == 3)
                                TextButton.icon(
                                  onPressed: _subirVideoGaleria,
                                  icon: const Icon(
                                    Icons.videocam,
                                    color: Colors.amber,
                                    size: 20,
                                  ),
                                  label: const Text(
                                    '+ Video',
                                    style: TextStyle(
                                      color: Colors.amber,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    miGaleria.isEmpty
                        ? Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                'Sube fotos de tus productos o trabajos (tienes hasta $limiteFotos fotos incluidas en tu plan).',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.color,
                                ),
                              ),
                            ),
                          )
                        : SizedBox(
                            height: 145,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              itemCount: miGaleria.length,
                              itemBuilder: (context, index) {
                                final item = miGaleria[index];
                                final int itemId = item['id'];
                                final bool esVideo = item['tipo'] == 'video';
                                final String thumbUrl =
                                    _obtenerMiniaturaCloudinary(
                                      item['imagen_url'],
                                      item['tipo'],
                                    );

                                return Container(
                                  margin: const EdgeInsets.only(right: 12),
                                  width: 155,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      GestureDetector(
                                        onTap: () {
                                          if (esVideo) {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ReproductorVideoScreen(
                                                      videoUrl:
                                                          item['imagen_url'],
                                                      titulo:
                                                          perfilData!['nombre_comercial'] ??
                                                          'Video',
                                                    ),
                                              ),
                                            );
                                          } else {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    VisorImagenesScreen(
                                                      galeria: miGaleria,
                                                      indexInicial: index,
                                                    ),
                                              ),
                                            );
                                          }
                                        },
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            image: DecorationImage(
                                              image: NetworkImage(thumbUrl),
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                          child: esVideo
                                              ? Container(
                                                  decoration: BoxDecoration(
                                                    color: Colors.black38,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                  child: const Center(
                                                    child: Icon(
                                                      Icons.play_circle_fill,
                                                      color: Colors.white,
                                                      size: 42,
                                                    ),
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ),

                                      Positioned(
                                        top: 6,
                                        right: 6,
                                        child: Row(
                                          children: [
                                            if (!esVideo)
                                              GestureDetector(
                                                onTap: () =>
                                                    _editarFotoGaleria(itemId),
                                                child: Container(
                                                  padding: const EdgeInsets.all(
                                                    6,
                                                  ),
                                                  decoration:
                                                      const BoxDecoration(
                                                        color: Colors.black87,
                                                        shape: BoxShape.circle,
                                                      ),
                                                  child: const Icon(
                                                    Icons.edit,
                                                    color: Colors.white,
                                                    size: 16,
                                                  ),
                                                ),
                                              ),
                                            const SizedBox(width: 6),
                                            GestureDetector(
                                              onTap: () => _eliminarItemGaleria(
                                                itemId,
                                                esVideo,
                                              ),
                                              child: Container(
                                                padding: const EdgeInsets.all(
                                                  6,
                                                ),
                                                decoration: const BoxDecoration(
                                                  color: Colors.redAccent,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.delete_outline,
                                                  color: Colors.white,
                                                  size: 16,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // SECCIÓN PLAN, RENOVACIÓN Y VERIFICACIÓN DE PAGO
                    // ==========================================
                    Container(
                      padding: const EdgeInsets.all(20.0),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.black : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? Colors.white24 : Colors.black12,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              const Text(
                                'Plan Actual:',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              Chip(
                                label: Text(
                                  planActual == 3
                                      ? 'PREMIUM (20 Fotos + 2 Videos • 15 Ventas)'
                                      : (planActual == 2
                                            ? 'MEDIO (10 Fotos • 15 Ventas)'
                                            : 'BÁSICO (3 Fotos • 3 Ventas)'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                          if (perfilData!['fecha_vencimiento_plan'] != null &&
                              planActual > 1)
                            Padding(
                              padding: const EdgeInsets.only(top: 6.0),
                              child: Text(
                                '📅 Vencimiento actual: ${perfilData!['fecha_vencimiento_plan'].toString().split('T')[0]}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          if (perfilData!['estado_pago'] == 'pendiente') ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.orange.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.orange),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.hourglass_top,
                                    color: Colors.orange,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Tu pago está en verificación. Apenas confirmemos el depósito se activará tu plan.',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),

                          // BOTONES DE ACTIVACIÓN / RENOVACIÓN SEGÚN PLAN ACTUAL
                          if (planActual == 1) ...[
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => _mostrarDialogoPagoPlan(
                                  2,
                                  'Plan Medio',
                                  '\$5.000/mes',
                                  '\$50.000/año',
                                  'https://mpago.la/1ygAvpA',
                                ),
                                icon: const Icon(Icons.arrow_upward),
                                label: const Text(
                                  'Activar Plan Medio (\$5.000/mes)',
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blueAccent,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => _mostrarDialogoPagoPlan(
                                  3,
                                  'Plan Premium',
                                  '\$20.000/mes',
                                  '\$200.000/año',
                                  'https://mpago.la/2TWNwfq',
                                ),
                                icon: const Icon(Icons.star),
                                label: const Text(
                                  'Ser Destacado Premium (\$20.000/mes)',
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.amber,
                                  foregroundColor: Colors.black87,
                                ),
                              ),
                            ),
                          ] else if (planActual == 2) ...[
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => _mostrarDialogoPagoPlan(
                                  2,
                                  'Plan Medio',
                                  '\$5.000/mes',
                                  '\$50.000/año',
                                  'https://mpago.la/1ygAvpA',
                                  esRenovacion: true,
                                ),
                                icon: const Icon(Icons.autorenew),
                                label: const Text(
                                  'Renovar Plan Medio (\$5.000/mes)',
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => _mostrarDialogoPagoPlan(
                                  3,
                                  'Plan Premium',
                                  '\$20.000/mes',
                                  '\$200.000/año',
                                  'https://mpago.la/2TWNwfq',
                                ),
                                icon: const Icon(Icons.star),
                                label: const Text(
                                  'Subir a Plan Premium VIP (\$20.000/mes)',
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.amber,
                                  foregroundColor: Colors.black87,
                                ),
                              ),
                            ),
                          ] else ...[
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => _mostrarDialogoPagoPlan(
                                  3,
                                  'Plan Premium',
                                  '\$20.000/mes',
                                  '\$200.000/año',
                                  'https://mpago.la/2TWNwfq',
                                  esRenovacion: true,
                                ),
                                icon: const Icon(Icons.autorenew),
                                label: const Text(
                                  'Renovar Plan Premium (\$20.000/mes)',
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.amber,
                                  foregroundColor: Colors.black87,
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 24),
                          Divider(
                            color: isDark ? Colors.white24 : Colors.black12,
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Theme.of(context).primaryColor
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context).primaryColor,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.design_services,
                                      color: Theme.of(context).primaryColor,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '¿No tienes tiempo?',
                                      style: TextStyle(
                                        color: Theme.of(context).primaryColor,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Nosotros armamos tu perfil, retocamos tu logo y subimos tu portafolio por un pago único de \$8.000.',
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black87,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton(
                                    onPressed: () async {
                                      final Uri url = Uri.parse(
                                        'https://wa.me/5493873569838?text=Hola,%20quiero%20contratar%20el%20armado%20de%20mi%20perfil%20en%20Guía%20del%20Norte.',
                                      );
                                      await launchUrl(
                                        url,
                                        mode: LaunchMode.externalApplication,
                                      );
                                    },
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: Theme.of(context).primaryColor,
                                      ),
                                    ),
                                    child: Text(
                                      'Contratar armado VIP',
                                      style: TextStyle(
                                        color: Theme.of(context).primaryColor,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
    );
  }
}
