import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'admin_negocios_screen.dart';
import 'admin_categorias_screen.dart';
import 'admin_simulacion_registro_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _tituloController = TextEditingController();
  final _mensajeController = TextEditingController();
  bool isSending = false;
  bool isLoadingStats = true;

  int totalNegocios = 0;
  int totalUsuarios = 0;
  double ingresosMes = 0;
  int porVencerMes = 0;

  static const String _baseUrl = 'https://guia-norte-backend-q7ah.onrender.com';

  @override
  void initState() {
    super.initState();
    _cargarEstadisticas();
  }

  @override
  void dispose() {
    _tituloController.dispose();
    _mensajeController.dispose();
    super.dispose();
  }

  String _formatearPesos(double valor) {
    final entero = valor.round().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final formateado = entero.replaceAllMapped(reg, (m) => '${m[1]}.');
    return '\$$formateado';
  }

  Future<void> _cargarEstadisticas() async {
    setState(() => isLoadingStats = true);
    try {
      final res = await http.get(Uri.parse('$_baseUrl/api/admin/stats'));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (!mounted) return;
        setState(() {
          totalNegocios = (data['total_negocios'] ?? 0) as int;
          totalUsuarios = (data['total_usuarios'] ?? 0) as int;
          ingresosMes = (data['ingresos_mes'] ?? 0).toDouble();
          porVencerMes = (data['por_vencer_mes'] ?? 0) as int;
          isLoadingStats = false;
        });
        return;
      }

      final resPerfiles = await http.get(
        Uri.parse('$_baseUrl/api/admin/perfiles'),
      );
      if (resPerfiles.statusCode == 200) {
        final lista = json.decode(resPerfiles.body) as List;
        if (!mounted) return;
        setState(() {
          totalNegocios = lista.length;
          isLoadingStats = false;
        });
      } else {
        if (mounted) setState(() => isLoadingStats = false);
      }
    } catch (e) {
      debugPrint('Error cargando estadísticas: $e');
      if (mounted) setState(() => isLoadingStats = false);
    }
  }

  // Modal para ver los últimos 50 pagos registrados con su comprobante
  Future<void> _mostrarHistorialPagos() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (_, scrollController) {
            return FutureBuilder<http.Response>(
              future: http.get(Uri.parse('$_baseUrl/api/admin/pagos')),
              builder: (context, snapshot) {
                return Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.receipt_long, color: Colors.green),
                          SizedBox(width: 8),
                          Text(
                            'Historial de Pagos y Comprobantes',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const Divider(),
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const Expanded(
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (snapshot.hasError ||
                          snapshot.data?.statusCode != 200)
                        const Expanded(
                          child: Center(
                            child: Text(
                              'No se pudo cargar el historial de pagos.',
                            ),
                          ),
                        )
                      else
                        Builder(
                          builder: (_) {
                            final List<dynamic> pagos = json.decode(
                              snapshot.data!.body,
                            );
                            if (pagos.isEmpty) {
                              return const Expanded(
                                child: Center(
                                  child: Text(
                                    'Todavía no hay pagos registrados.',
                                  ),
                                ),
                              );
                            }
                            return Expanded(
                              child: ListView.separated(
                                controller: scrollController,
                                itemCount: pagos.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final p = pagos[i];
                                  final monto =
                                      double.tryParse(p['monto'].toString()) ??
                                      0;
                                  final fecha = (p['fecha_pago'] ?? '')
                                      .toString()
                                      .split('T')[0];
                                  final planNombre = p['plan_id'] == 3
                                      ? 'Premium'
                                      : (p['plan_id'] == 2
                                            ? 'Medio'
                                            : 'Básico');
                                  final comprobante = (p['comprobante'] ?? '')
                                      .toString()
                                      .trim();

                                  return ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: Colors.green.withValues(
                                        alpha: 0.15,
                                      ),
                                      child: const Icon(
                                        Icons.attach_money,
                                        color: Colors.green,
                                      ),
                                    ),
                                    title: Text(
                                      p['nombre_comercial'] ??
                                          'Comercio #${p['perfil_id']}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Plan $planNombre (${p['periodo_pago'] ?? 'mensual'}) • $fecha',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        Text(
                                          'Método: ${p['metodo_pago'] ?? 'Admin'}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey,
                                          ),
                                        ),
                                        if (comprobante.isNotEmpty)
                                          Text(
                                            '🧾 Comprobante: $comprobante',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.black87,
                                            ),
                                          ),
                                      ],
                                    ),
                                    trailing: Text(
                                      _formatearPesos(monto),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green,
                                        fontSize: 15,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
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

  void _mostrarDialogoNotificacion() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text(
            'Enviar Notificación Masiva',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Este mensaje llegará al celular de TODAS las personas que tengan la app instalada en Tartagal.',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _tituloController,
                decoration: const InputDecoration(
                  labelText: 'Título (Ej: ¡Nuevo Profesional!)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _mensajeController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Mensaje (Ej: Conoce al mejor plomero...)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Cancelar',
                style: TextStyle(color: Colors.grey),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(context);
                _enviarNotificacionAlServidor();
              },
              child: const Text('Enviar a TODOS'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _enviarNotificacionAlServidor() async {
    if (_tituloController.text.isEmpty || _mensajeController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Debes llenar el título y el mensaje.')),
      );
      return;
    }

    setState(() => isSending = true);

    try {
      final url = Uri.parse('$_baseUrl/api/admin/notificaciones');
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'titulo': _tituloController.text,
          'mensaje': _mensajeController.text,
        }),
      );

      if (response.statusCode == 200) {
        _tituloController.clear();
        _mensajeController.clear();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('¡Notificación masiva enviada con éxito!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        throw Exception('Error del servidor');
      }
    } catch (e) {
      debugPrint('Error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hubo un error al enviar la alerta.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => isSending = false);
    }
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color color,
    required String valor,
    required String etiqueta,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Icon(icon, color: color, size: 30),
                const SizedBox(height: 8),
                isLoadingStats
                    ? const SizedBox(
                        height: 26,
                        width: 26,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : Text(
                        valor,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                const SizedBox(height: 2),
                Text(
                  etiqueta,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[200],
      appBar: AppBar(
        title: const Text(
          'Súper Administrador',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.amber,
        iconTheme: const IconThemeData(color: Colors.black),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar contadores',
            onPressed: _cargarEstadisticas,
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _cargarEstadisticas,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Resumen General',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  // FILA 1: NEGOCIOS Y USUARIOS REGISTRADOS
                  Row(
                    children: [
                      _buildStatCard(
                        icon: Icons.store,
                        color: Colors.blue,
                        valor: '$totalNegocios',
                        etiqueta: 'Negocios',
                      ),
                      const SizedBox(width: 12),
                      _buildStatCard(
                        icon: Icons.people,
                        color: Colors.green,
                        valor: '$totalUsuarios',
                        etiqueta: 'Usuarios App',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // FILA 2: INGRESOS DEL MES Y POR VENCER
                  Row(
                    children: [
                      _buildStatCard(
                        icon: Icons.attach_money,
                        color: Colors.teal,
                        valor: _formatearPesos(ingresosMes),
                        etiqueta: 'Ingresos del Mes',
                        onTap: _mostrarHistorialPagos,
                      ),
                      const SizedBox(width: 12),
                      _buildStatCard(
                        icon: Icons.event_repeat,
                        color: Colors.deepOrange,
                        valor: '$porVencerMes',
                        etiqueta: 'Vencen Este Mes',
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const AdminNegociosScreen(
                                filtroInicial: 'vencen_mes',
                              ),
                            ),
                          );
                          _cargarEstadisticas();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  const Text(
                    'Herramientas Administrativas',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  Card(
                    elevation: 1,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(
                            Icons.category,
                            color: Colors.indigo,
                          ),
                          title: const Text('Gestionar Categorías y Rubros'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const AdminCategoriasScreen(),
                              ),
                            );
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.star, color: Colors.amber),
                          title: const Text(
                            'Aprobar, Renovar y Crear Negocios',
                          ),
                          subtitle: const Text(
                            'Gestionar planes, fotos, edición y renovaciones masivas',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const AdminNegociosScreen(),
                              ),
                            );
                            _cargarEstadisticas();
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.receipt_long,
                            color: Colors.teal,
                          ),
                          title: const Text('Ver Historial de Pagos'),
                          subtitle: const Text(
                            'Últimos cobros, comprobantes y renovaciones',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _mostrarHistorialPagos,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.science,
                            color: Colors.deepPurple,
                          ),
                          title: const Text(
                            'Simular Pantalla de Registro (Demo)',
                          ),
                          subtitle: const Text(
                            'Mostrar cómo registrarse sin enviar datos reales',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const AdminSimulacionRegistroScreen(),
                              ),
                            );
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.notifications_active,
                            color: Colors.redAccent,
                          ),
                          title: const Text(
                            'Enviar Notificación Masiva (Push)',
                          ),
                          subtitle: const Text(
                            'Avisa a todos los usuarios de Tartagal',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _mostrarDialogoNotificacion,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isSending)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.amber),
              ),
            ),
        ],
      ),
    );
  }
}
