import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rubros_screen.dart';
import 'resultados_busqueda_screen.dart';
import 'perfil_detalle_screen.dart';
import 'admin_dashboard_screen.dart';
import 'soporte_notificaciones_screen.dart';
import 'login_screen.dart';
import 'main_screen.dart';
import '../main.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _baseUrl = 'https://guia-norte-backend-q7ah.onrender.com';

  List<dynamic> categoriasAlfabeticas = [];
  List<dynamic> categoriasInicio = [];
  List<dynamic> destacados = [];
  List<dynamic> negociosExplorar = [];
  List<dynamic> ventasRecientes = [];
  Map<int, int> clicsPorCategoria = {};

  bool isLoading = true;
  bool isLoadingExplorar = false;
  String _filtroRapido =
      'inicio'; // inicio | abiertos | mejor_calificados | nuevos

  final _searchController = TextEditingController();

  // Contadores de alertas para tu cuenta de Administrador
  int _nuevosPorAprobar = 0;
  int _pagosPendientes = 0;
  int _perfilesReportados = 0;

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<dynamic> _ordenarDestacados(List<dynamic> lista) {
    final vips = lista.where((p) => p['plan_id'] == 3).toList();

    final fijos = vips.where((p) {
      final orden = int.tryParse(p['orden_vip']?.toString() ?? '0') ?? 0;
      return orden > 0;
    }).toList();

    fijos.sort((a, b) {
      final oa = int.tryParse(a['orden_vip']?.toString() ?? '0') ?? 9999;
      final ob = int.tryParse(b['orden_vip']?.toString() ?? '0') ?? 9999;
      return oa.compareTo(ob);
    });

    final rotativos = vips.where((p) {
      final orden = int.tryParse(p['orden_vip']?.toString() ?? '0') ?? 0;
      return orden == 0;
    }).toList();

    rotativos.shuffle();
    return [...fijos, ...rotativos];
  }

  Future<void> _cargarDatos() async {
    await _cargarPreferenciasUsoCategorias();
    await _cargarCacheInstantaneo();
    await Future.wait([
      fetchCategorias(),
      fetchDestacados(),
      fetchExplorar(_filtroRapido == 'inicio' ? 'nuevos' : _filtroRapido),
      fetchVentasRecientes(),
      _verificarPendientesAdmin(),
    ]);
  }

  Future<void> _cargarCacheInstantaneo() async {
    final prefs = await SharedPreferences.getInstance();
    final String? catCache = prefs.getString('cache_categorias_v1');
    final String? destCache = prefs.getString('cache_destacados_v1');

    if (catCache != null && catCache.isNotEmpty) {
      try {
        final List<dynamic> dataCat = json.decode(catCache);
        _ordenarListasDeCategorias(dataCat);
        isLoading = false;
      } catch (_) {}
    }
    if (destCache != null && destCache.isNotEmpty) {
      try {
        final List<dynamic> dataDest = json.decode(destCache);
        destacados = _ordenarDestacados(dataDest);
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<void> _verificarPendientesAdmin() async {
    final email = FirebaseAuth.instance.currentUser?.email;
    if (email != 'yoprogramador99@gmail.com') return;

    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/api/admin/resumen-pendientes'),
      );
      if (res.statusCode == 200 && mounted) {
        final data = json.decode(res.body);
        setState(() {
          _nuevosPorAprobar = data['nuevos_por_aprobar'] ?? 0;
          _pagosPendientes = data['pagos_pendientes'] ?? 0;
          _perfilesReportados = data['reportados'] ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _cargarPreferenciasUsoCategorias() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString('clics_categorias_usuario');
    if (raw != null && raw.isNotEmpty) {
      try {
        final Map<String, dynamic> decoded = json.decode(raw);
        clicsPorCategoria = decoded.map(
          (k, v) => MapEntry(int.parse(k), (v as num).toInt()),
        );
      } catch (_) {}
    }
  }

  Future<void> _registrarClicCategoria(Map<String, dynamic> cat) async {
    final int id = cat['id'];
    clicsPorCategoria[id] = (clicsPorCategoria[id] ?? 0) + 1;

    final prefs = await SharedPreferences.getInstance();
    final Map<String, int> paraGuardar = clicsPorCategoria.map(
      (k, v) => MapEntry(k.toString(), v),
    );
    await prefs.setString('clics_categorias_usuario', json.encode(paraGuardar));

    if (mounted) {
      setState(() {
        _ordenarListasDeCategorias(categoriasAlfabeticas);
      });
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RubrosScreen(
          categoriaId: cat['id'],
          categoriaNombre: cat['nombre'],
        ),
      ),
    );
  }

  void _ordenarListasDeCategorias(List<dynamic> listaBase) {
    final List<dynamic> alfa = List<dynamic>.from(listaBase);
    alfa.sort(
      (a, b) => a['nombre'].toString().toLowerCase().compareTo(
        b['nombre'].toString().toLowerCase(),
      ),
    );

    final List<dynamic> inteligentes = List<dynamic>.from(alfa);
    inteligentes.sort((a, b) {
      final int usoA = clicsPorCategoria[a['id']] ?? 0;
      final int usoB = clicsPorCategoria[b['id']] ?? 0;
      if (usoB != usoA) {
        return usoB.compareTo(usoA);
      }
      return a['nombre'].toString().toLowerCase().compareTo(
        b['nombre'].toString().toLowerCase(),
      );
    });

    categoriasAlfabeticas = alfa;
    categoriasInicio = inteligentes;
  }

  Future<void> fetchCategorias() async {
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/categorias'));
      if (!mounted) return;

      if (response.statusCode == 200) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cache_categorias_v1', response.body);

        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _ordenarListasDeCategorias(data);
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
    }
  }

  Future<void> fetchDestacados() async {
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/destacados'));
      if (!mounted) return;

      if (response.statusCode == 200) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cache_destacados_v1', response.body);

        final List<dynamic> perfilesTotales = json.decode(response.body);
        setState(() => destacados = _ordenarDestacados(perfilesTotales));
      }
    } catch (e) {
      debugPrint('Error cargando destacados: $e');
    }
  }

  Future<void> fetchExplorar(String filtro) async {
    if (mounted) setState(() => isLoadingExplorar = true);
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/explorar?filtro=$filtro'),
      );
      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> lista = json.decode(response.body);
        setState(() {
          if (filtro == 'abiertos') {
            negociosExplorar = lista
                .where((p) => _estaAbiertoAhora(p) == true)
                .toList();
          } else {
            negociosExplorar = lista;
          }
          isLoadingExplorar = false;
        });
      } else {
        setState(() => isLoadingExplorar = false);
      }
    } catch (e) {
      debugPrint('Error cargando explorar: $e');
      if (mounted) setState(() => isLoadingExplorar = false);
    }
  }

  Future<void> fetchVentasRecientes() async {
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/ventas'));
      if (!mounted) return;
      if (response.statusCode == 200) {
        final List<dynamic> lista = json.decode(response.body);
        setState(() => ventasRecientes = lista.take(8).toList());
      }
    } catch (e) {
      debugPrint('Error cargando preview de ventas: $e');
    }
  }

  // ==========================================
  // UTILIDADES DE HORARIO Y PRECIO
  // ==========================================
  String _cortarHora(dynamic raw) {
    final s = raw?.toString().trim() ?? '';
    if (s.length >= 5 && s.contains(':')) {
      return s.substring(0, 5);
    }
    return '';
  }

  bool? _estaAbiertoAhora(Map<String, dynamic> perfil) {
    final apertura = _cortarHora(perfil['hora_apertura']);
    final cierre = _cortarHora(perfil['hora_cierre']);
    if (apertura.isEmpty || cierre.isEmpty) return null;

    final pAp = apertura.split(':');
    final pCi = cierre.split(':');
    final h1 = int.tryParse(pAp[0]);
    final m1 = int.tryParse(pAp[1]);
    final h2 = int.tryParse(pCi[0]);
    final m2 = int.tryParse(pCi[1]);
    if (h1 == null || m1 == null || h2 == null || m2 == null) return null;

    final ahora = TimeOfDay.now();
    final minActual = ahora.hour * 60 + ahora.minute;
    final minAp = h1 * 60 + m1;
    final minCi = h2 * 60 + m2;

    if (minCi >= minAp) {
      return minActual >= minAp && minActual <= minCi;
    }
    // Horario nocturno que cruza medianoche (ej: 20:00 a 03:00)
    return minActual >= minAp || minActual <= minCi;
  }

  String _formatearPrecio(dynamic raw) {
    final double valor = double.tryParse(raw?.toString() ?? '0') ?? 0;
    if (valor <= 0) return 'Consultar';
    final entero = valor.round().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final formateado = entero.replaceAllMapped(reg, (m) => '${m[1]}.');
    return '\$$formateado';
  }

  void _ejecutarBusqueda(String valor) {
    if (valor.trim().isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ResultadosBusquedaScreen(query: valor.trim()),
        ),
      );
    }
  }

  void _abrirTodasLasCategorias() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          minChildSize: 0.45,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    'Todas las Categorías',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    controller: scrollCtrl,
                    itemCount: categoriasAlfabeticas.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final cat = categoriasAlfabeticas[i];
                      final int cantRubros = cat['cantidad_rubros'] ?? 0;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF00B4D8)
                              .withValues(alpha: 0.14),
                          child: Icon(
                            _obtenerIconoInteligente(cat['nombre']),
                            color: const Color(0xFF0077B6),
                            size: 20,
                          ),
                        ),
                        title: Text(
                          cat['nombre'].toString(),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('$cantRubros rubro(s)'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.pop(ctx);
                          _registrarClicCategoria(cat);
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _onPresionarBotonMas() {
    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const MainScreen(initialIndex: 3)),
        (route) => false,
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.rocket_launch, color: Color(0xFF00B4D8), size: 28),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '¡Creá tu cuenta GRATIS en 1 minuto!',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFF00B4D8),
                  child: Text(
                    '1',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                title: Text('Ingresá con tu cuenta de Google en un toque.'),
              ),
              const ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFF00B4D8),
                  child: Text(
                    '2',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                title: Text(
                  'Elegí si sos Cliente o si querés publicar tu Negocio / Oficio.',
                ),
              ),
              const ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFF00B4D8),
                  child: Text(
                    '3',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                title: Text(
                  'Cargá tus datos paso a paso y recibí consultas por WhatsApp.',
                ),
              ),
              const SizedBox(height: 18),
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
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text(
                    'Comenzar Ahora (Gratis)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  IconData _obtenerIconoInteligente(String nombre) {
    String n = nombre
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (n.contains('salud') || n.contains('medicina') || n.contains('medico')) {
      return Icons.medical_services;
    }
    if (n.contains('construccion') ||
        n.contains('obra') ||
        n.contains('albanil')) {
      return Icons.construction;
    }
    if (n.contains('mecanic') || n.contains('auto') || n.contains('moto')) {
      return Icons.car_repair;
    }
    if (n.contains('comida') || n.contains('gastro')) return Icons.restaurant;
    if (n.contains('educacion') || n.contains('clase')) return Icons.school;
    if (n.contains('belleza') || n.contains('estetica') || n.contains('pelo')) {
      return Icons.face_retouching_natural;
    }
    if (n.contains('tecnologia') ||
        n.contains('pc') ||
        n.contains('celular') ||
        n.contains('profesional')) {
      return Icons.computer;
    }
    if (n.contains('hogar') || n.contains('limpieza') || n.contains('oficio')) {
      return Icons.handyman;
    }
    if (n.contains('emprendimiento') ||
        n.contains('feria') ||
        n.contains('catalogo')) {
      return Icons.storefront;
    }
    if (n.contains('agro') || n.contains('campo')) return Icons.agriculture;
    if (n.contains('mascota') || n.contains('veterinaria')) return Icons.pets;
    if (n.contains('deporte') || n.contains('fitness')) {
      return Icons.fitness_center;
    }
    if (n.contains('transporte') || n.contains('envio')) {
      return Icons.local_shipping;
    }
    if (n.contains('evento') || n.contains('fiesta')) return Icons.celebration;
    if (n.contains('ropa') ||
        n.contains('indumentaria') ||
        n.contains('moda')) {
      return Icons.checkroom;
    }
    return Icons.category;
  }

  Widget _buildTarjetaCompactaNegocio(Map<String, dynamic> prof, bool isDark) {
    final bool? abierto = _estaAbiertoAhora(prof);
    final String ap = _cortarHora(prof['hora_apertura']);
    final String ci = _cortarHora(prof['hora_cierre']);
    final bool esVip = prof['plan_id'] == 3;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: esVip
              ? Colors.amber
              : (isDark ? Colors.white12 : Colors.black12),
          width: esVip ? 1.4 : 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: CircleAvatar(
          radius: 26,
          backgroundColor: isDark ? Colors.white10 : Colors.grey.shade200,
          backgroundImage:
              (prof['logo_url'] != null &&
                  prof['logo_url'].toString().isNotEmpty)
              ? NetworkImage(prof['logo_url'])
              : null,
          child:
              (prof['logo_url'] == null || prof['logo_url'].toString().isEmpty)
              ? const Icon(Icons.store, color: Color(0xFF00B4D8))
              : null,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                prof['nombre_comercial'] ?? 'Sin nombre',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (esVip)
              const Icon(Icons.verified, color: Colors.amber, size: 17),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              prof['rubro_nombre'] ??
                  prof['actividad_especifica'] ??
                  'Tartagal',
              style: const TextStyle(fontSize: 12, color: Color(0xFF0077B6)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.star, color: Colors.amber, size: 14),
                const SizedBox(width: 3),
                Text(
                  '${prof['calificacion_promedio'] ?? '5.0'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (abierto != null) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: abierto
                          ? Colors.green.withValues(alpha: 0.14)
                          : Colors.red.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      abierto ? 'Abierto • $ap-$ci' : 'Cerrado • $ap-$ci',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: abierto
                            ? Colors.green.shade700
                            : Colors.red.shade600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  PerfilDetalleScreen(perfil: prof, currentUserId: 1),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTarjetaVipCarrusel(Map<String, dynamic> prof, bool isDark) {
    final String? imagenPortada =
        (prof['portada_url'] != null &&
            prof['portada_url'].toString().isNotEmpty)
        ? prof['portada_url']
        : prof['logo_url'];
    final String? rubroNombre = prof['rubro_nombre'];
    final int suscriptores = prof['total_suscriptores'] ?? 0;
    final bool? abierto = _estaAbiertoAhora(prof);

    final List<String> fotosGaleria = (prof['fotos_galeria'] is List)
        ? (prof['fotos_galeria'] as List)
              .map((e) => e.toString())
              .where((u) => u.isNotEmpty)
              .take(4)
              .toList()
        : [];

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PerfilDetalleScreen(perfil: prof, currentUserId: 1),
          ),
        ).then((_) => fetchDestacados());
      },
      child: Container(
        width: 300,
        margin: const EdgeInsets.only(right: 14),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.amber.shade600, width: 1.8),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black54
                  : Colors.amber.withValues(alpha: 0.16),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 120,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imagenPortada != null && imagenPortada.isNotEmpty)
                    Image.network(imagenPortada, fit: BoxFit.cover)
                  else
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF0077B6), Color(0xFF00B4D8)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: const Icon(
                        Icons.storefront,
                        size: 50,
                        color: Colors.white38,
                      ),
                    ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.1),
                          Colors.black.withValues(alpha: 0.78),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  if (rubroNombre != null && rubroNombre.isNotEmpty)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          rubroNombre,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star, color: Colors.black, size: 12),
                          SizedBox(width: 3),
                          Text(
                            'VIP',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    left: 10,
                    right: 10,
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.amber, width: 2),
                            color: Colors.white,
                            image: prof['logo_url'] != null
                                ? DecorationImage(
                                    image: NetworkImage(prof['logo_url']),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: prof['logo_url'] == null
                              ? const Icon(
                                  Icons.store,
                                  color: Color(0xFF00B4D8),
                                  size: 20,
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      prof['nombre_comercial'] ?? 'Sin nombre',
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.verified,
                                    color: Colors.amber,
                                    size: 16,
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.star,
                                    color: Colors.amber,
                                    size: 13,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${prof['calificacion_promedio'] ?? '5.0'} • 👥 $suscriptores',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                  if (abierto != null) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      abierto ? '• 🟢 Abierto' : '• 🔴 Cerrado',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    prof['descripcion'] != null &&
                            prof['descripcion'].toString().trim().isNotEmpty
                        ? prof['descripcion']
                        : 'Profesional / Comercio Destacado en Tartagal',
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                      fontSize: 12.5,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (fotosGaleria.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: fotosGaleria.map((imgUrl) {
                        return Expanded(
                          child: Container(
                            height: 54,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              image: DecorationImage(
                                image: NetworkImage(imgUrl),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topCategorias = categoriasInicio.take(7).toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: Drawer(
        backgroundColor: Theme.of(context).cardColor,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: 50, bottom: 20, left: 20),
              color: const Color(0xFF00B4D8),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.white,
                    child: Icon(
                      Icons.explore,
                      color: Color(0xFF00B4D8),
                      size: 35,
                    ),
                  ),
                  SizedBox(height: 12),
                  Text('Bienvenido a', style: TextStyle(color: Colors.white70)),
                  Text(
                    'Guía del Norte',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: Icon(
                isDark ? Icons.light_mode : Icons.dark_mode,
                color: Theme.of(context).primaryColor,
              ),
              title: Text(
                isDark ? 'Cambiar a Modo Claro' : 'Cambiar a Modo Oscuro',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).textTheme.bodyLarge?.color,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                themeNotifier.value = isDark ? ThemeMode.light : ThemeMode.dark;
              },
            ),
            ListTile(
              leading: Icon(
                Icons.notifications_active_outlined,
                color: Theme.of(context).primaryColor,
              ),
              title: Text(
                'Notificaciones y Soporte',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).textTheme.bodyLarge?.color,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SoporteNotificacionesScreen(),
                  ),
                );
              },
            ),
            Divider(color: isDark ? Colors.white24 : Colors.black12),
            if (FirebaseAuth.instance.currentUser?.email ==
                'yoprogramador99@gmail.com')
              ListTile(
                tileColor: Colors.amber.withValues(alpha: 0.1),
                leading: const Icon(
                  Icons.admin_panel_settings,
                  color: Colors.amber,
                ),
                title: const Text(
                  'Panel de Control Admin',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.amber,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right, color: Colors.amber),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const AdminDashboardScreen(),
                    ),
                  ).then((_) => _verificarPendientesAdmin());
                },
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'CATEGORÍAS (A-Z)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
            ),
            Expanded(
              child: isLoading
                  ? Center(
                      child: CircularProgressIndicator(
                        color: Theme.of(context).primaryColor,
                      ),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: categoriasAlfabeticas.length,
                      itemBuilder: (context, index) {
                        final cat = categoriasAlfabeticas[index];
                        final int cantRubros = cat['cantidad_rubros'] ?? 0;

                        return ListTile(
                          leading: Icon(
                            _obtenerIconoInteligente(cat['nombre']),
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                          title: Text(
                            '${cat['nombre']} ($cantRubros)',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.color,
                              fontSize: 14,
                            ),
                          ),
                          trailing: Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            _registrarClicCategoria(cat);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      appBar: AppBar(
        titleSpacing: 0,
        title: Container(
          height: 40,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: isDark ? Colors.white : Colors.grey[200],
            borderRadius: BorderRadius.circular(20),
          ),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: Colors.black87),
            onSubmitted: _ejecutarBusqueda,
            decoration: InputDecoration(
              hintText: 'Buscar profesionales, comercios, oficios...',
              hintStyle: TextStyle(color: Colors.grey[600], fontSize: 13),
              prefixIcon: Icon(
                Icons.search,
                color: Theme.of(context).primaryColor,
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Tooltip(
              message: 'Crear cuenta o publicar mi negocio',
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _onPresionarBotonMas,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: Color(0xFF00B4D8),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add, color: Colors.white, size: 24),
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: Theme.of(context).primaryColor,
        backgroundColor: Theme.of(context).cardColor,
        onRefresh: _cargarDatos,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ALERTA AUTOMÁTICA PARA ADMIN
              if (FirebaseAuth.instance.currentUser?.email ==
                      'yoprogramador99@gmail.com' &&
                  (_nuevosPorAprobar > 0 ||
                      _pagosPendientes > 0 ||
                      _perfilesReportados > 0))
                GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AdminDashboardScreen(),
                      ),
                    ).then((_) => _verificarPendientesAdmin());
                  },
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade900,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notification_important,
                          color: Colors.white,
                          size: 26,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Admin: $_nuevosPorAprobar alta(s), $_pagosPendientes pago(s) y $_perfilesReportados reporte(s) pendientes.',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const Icon(Icons.chevron_right, color: Colors.white),
                      ],
                    ),
                  ),
                ),

              // BANNER COMPACTO SUPERIOR
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    colors: isDark
                        ? [const Color(0xFF0F2027), const Color(0xFF203A43)]
                        : [const Color(0xFF00B4D8), const Color(0xFF2563EB)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Todo Tartagal en un solo lugar',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Profesionales, comercios, oficios y ventas locales.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.explore, color: Colors.white30, size: 38),
                  ],
                ),
              ),

              // FILTROS RÁPIDOS
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    ChoiceChip(
                      label: const Text('✨ Inicio'),
                      selected: _filtroRapido == 'inicio',
                      onSelected: (_) {
                        setState(() => _filtroRapido = 'inicio');
                        fetchExplorar('nuevos');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('🟢 Abiertos ahora'),
                      selected: _filtroRapido == 'abiertos',
                      onSelected: (_) {
                        setState(() => _filtroRapido = 'abiertos');
                        fetchExplorar('abiertos');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('⭐ Mejor calificados'),
                      selected: _filtroRapido == 'mejor_calificados',
                      onSelected: (_) {
                        setState(() => _filtroRapido = 'mejor_calificados');
                        fetchExplorar('mejor_calificados');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('🆕 Nuevos'),
                      selected: _filtroRapido == 'nuevos',
                      onSelected: (_) {
                        setState(() => _filtroRapido = 'nuevos');
                        fetchExplorar('nuevos');
                      },
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      label: const Text('🏷️ Ventas'),
                      onPressed: () {
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MainScreen(initialIndex: 1),
                          ),
                          (route) => false,
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // SI HAY UN FILTRO RÁPIDO ACTIVO, MOSTRAMOS LA LISTA FILTRADA
              if (_filtroRapido != 'inicio') ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _filtroRapido == 'abiertos'
                            ? '🟢 Abiertos en este momento'
                            : (_filtroRapido == 'mejor_calificados'
                                  ? '⭐ Mejor calificados en Tartagal'
                                  : '🆕 Recién sumados'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() => _filtroRapido = 'inicio');
                          fetchExplorar('nuevos');
                        },
                        child: const Text('Ver Inicio'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: isLoadingExplorar
                      ? const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : negociosExplorar.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(
                            child: Text(
                              'No encontramos negocios para este filtro en este momento.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        )
                      : Column(
                          children: negociosExplorar
                              .map(
                                (p) => _buildTarjetaCompactaNegocio(p, isDark),
                              )
                              .toList(),
                        ),
                ),
                const SizedBox(height: 24),
              ] else ...[
                // GRILLA COMPACTA DE CATEGORÍAS (2 FILAS DE 4)
                if (!isLoading && topCategorias.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: topCategorias.length + 1,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 0.88,
                          ),
                      itemBuilder: (context, index) {
                        if (index == topCategorias.length) {
                          return GestureDetector(
                            onTap: _abrirTodasLasCategorias,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00B4D8)
                                        .withValues(alpha: 0.14),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.grid_view_rounded,
                                    color: Color(0xFF0077B6),
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Ver todas',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0077B6),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        final cat = topCategorias[index];
                        return GestureDetector(
                          onTap: () => _registrarClicCategoria(cat),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).cardColor,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: isDark
                                          ? Colors.black45
                                          : Colors.black12,
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  _obtenerIconoInteligente(cat['nombre']),
                                  color: Theme.of(context).primaryColor,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                cat['nombre'].toString(),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // CARRUSEL HORIZONTAL DE DESTACADOS VIP
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.workspace_premium,
                        color: Colors.amber,
                        size: 22,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Profesionales y Comercios VIP',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).textTheme.bodyLarge?.color,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                destacados.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: Text(
                            '¡Nuevos profesionales destacados muy pronto!',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      )
                    : SizedBox(
                        height: 256,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: destacados.length,
                          itemBuilder: (_, idx) =>
                              _buildTarjetaVipCarrusel(destacados[idx], isDark),
                        ),
                      ),

                // VISTA PREVIA DE VENTAS DE TARTAGAL
                if (ventasRecientes.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '🏷️ Últimas Ventas en Tartagal',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const MainScreen(initialIndex: 1),
                              ),
                              (route) => false,
                            );
                          },
                          child: const Text('Ver todo'),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 176,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: ventasRecientes.length,
                      itemBuilder: (_, i) {
                        final v = ventasRecientes[i];
                        final List<dynamic> fotos = v['fotos'] is List
                            ? v['fotos']
                            : [];
                        final String? foto = fotos.isNotEmpty
                            ? fotos.first.toString()
                            : null;

                        return GestureDetector(
                          onTap: () {
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const MainScreen(initialIndex: 1),
                              ),
                              (route) => false,
                            );
                          },
                          child: Container(
                            width: 140,
                            margin: const EdgeInsets.only(right: 10),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark ? Colors.white12 : Colors.black12,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: foto != null && foto.isNotEmpty
                                      ? Image.network(
                                          foto,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                        )
                                      : Container(
                                          color: isDark
                                              ? Colors.white10
                                              : Colors.grey.shade200,
                                          width: double.infinity,
                                          child: const Icon(
                                            Icons.local_offer_outlined,
                                            color: Colors.grey,
                                          ),
                                        ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _formatearPrecio(v['precio']),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0077B6),
                                          fontSize: 14,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        v['titulo'] ?? '',
                                        style: const TextStyle(fontSize: 12),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                // RECIÉN SUMADOS EN TARTAGAL
                if (negociosExplorar.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      '🆕 Recién sumados en Tartagal',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: negociosExplorar
                          .take(8)
                          .map((p) => _buildTarjetaCompactaNegocio(p, isDark))
                          .toList(),
                    ),
                  ),
                ],

                const SizedBox(height: 30),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
