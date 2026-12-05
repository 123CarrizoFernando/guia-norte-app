import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

class AdminSimulacionRegistroScreen extends StatefulWidget {
  const AdminSimulacionRegistroScreen({super.key});

  @override
  State<AdminSimulacionRegistroScreen> createState() =>
      _AdminSimulacionRegistroScreenState();
}

class _AdminSimulacionRegistroScreenState
    extends State<AdminSimulacionRegistroScreen> {
  static const String _baseUrl = 'https://guia-norte-backend-q7ah.onrender.com';

  final _nombreCtrl = TextEditingController();
  final _actividadCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _direccionCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  final _duenioCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  List<dynamic> categorias = [];
  List<dynamic> rubros = [];
  int? categoriaId;
  int? rubroId;
  int planId = 1;
  bool cargandoCats = true;

  @override
  void initState() {
    super.initState();
    _cargarCategorias();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _actividadCtrl.dispose();
    _telefonoCtrl.dispose();
    _direccionCtrl.dispose();
    _descripcionCtrl.dispose();
    _duenioCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCategorias() async {
    try {
      final res = await http.get(Uri.parse('$_baseUrl/api/categorias'));
      if (res.statusCode == 200 && mounted) {
        setState(() {
          categorias = json.decode(res.body);
          cargandoCats = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => cargandoCats = false);
    }
  }

  Future<void> _cargarRubros(int catId) async {
    setState(() {
      rubros = [];
      rubroId = null;
    });
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/api/categorias/$catId/rubros'),
      );
      if (res.statusCode == 200 && mounted) {
        setState(() => rubros = json.decode(res.body));
      }
    } catch (_) {}
  }

  void _rellenarEjemplo() {
    setState(() {
      _nombreCtrl.text = 'Electricidad Norte (Ejemplo)';
      _actividadCtrl.text = 'Instalaciones domiciliarias y urgencias 24hs';
      _telefonoCtrl.text = '3873569838';
      _direccionCtrl.text = 'Tartagal, Centro';
      _descripcionCtrl.text = 'Trabajos garantizados en electricidad domiciliaria, tableros y aire acondicionado.';
      _duenioCtrl.text = 'Juan Pérez';
      _emailCtrl.text = 'ejemplo@gmail.com';
      planId = 2;
    });
  }

  void _simularEnvio() {
    if (_nombreCtrl.text.trim().isEmpty || _telefonoCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Completá al menos Nombre y WhatsApp para probar.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final planTexto = planId == 3
        ? 'Plan Premium VIP (\$20.000/mes)'
        : (planId == 2 ? 'Plan Medio (\$5.000/mes)' : 'Plan Básico (GRATIS)');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🧪 Simulación Exitosa'),
        content: Text(
          'Así vería el cliente la confirmación:\n\n'
          '• Comercio: ${_nombreCtrl.text.trim()}\n'
          '• WhatsApp: ${_telefonoCtrl.text.trim()}\n'
          '• Plan elegido: $planTexto\n\n'
          '⚠️ MODO PRUEBA: No se guardó ningún dato real en la base de datos ni se enviaron notificaciones.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Simulación de Registro'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        actions: [
          TextButton.icon(
            onPressed: _rellenarEjemplo,
            icon: const Icon(Icons.auto_fix_high, color: Colors.amber),
            label: const Text(
              'Ejemplo',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.deepPurple.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.deepPurple),
              ),
              child: const Row(
                children: [
                  Icon(Icons.science, color: Colors.deepPurple),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'MODO SIMULACIÓN (DEMO): Podés mostrar cómo se llena el formulario sin guardar nada real en Neon.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextField(
              controller: _nombreCtrl,
              decoration: const InputDecoration(
                labelText: 'Nombre del Negocio o Profesional *',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: categoriaId,
              decoration: InputDecoration(
                labelText: cargandoCats
                    ? 'Cargando categorías...'
                    : 'Categoría *',
                border: const OutlineInputBorder(),
              ),
              items: categorias
                  .map<DropdownMenuItem<int>>(
                    (c) => DropdownMenuItem<int>(
                      value: c['id'],
                      child: Text(c['nombre'].toString()),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => categoriaId = val);
                  _cargarRubros(val);
                }
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: rubroId,
              decoration: const InputDecoration(
                labelText: 'Rubro Principal *',
                border: OutlineInputBorder(),
              ),
              items: rubros
                  .map<DropdownMenuItem<int>>(
                    (r) => DropdownMenuItem<int>(
                      value: r['id'],
                      child: Text(r['nombre'].toString()),
                    ),
                  )
                  .toList(),
              onChanged: (val) => setState(() => rubroId = val),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _actividadCtrl,
              decoration: const InputDecoration(
                labelText: 'Especialidad / Actividad Específica',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _telefonoCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'WhatsApp de Contacto *',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _direccionCtrl,
              decoration: const InputDecoration(
                labelText: 'Dirección o Barrio',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descripcionCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Descripción de lo que ofrece *',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _duenioCtrl,
              decoration: const InputDecoration(
                labelText: 'Nombre del Titular (Opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Correo Gmail (Opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: planId,
              decoration: const InputDecoration(
                labelText: 'Plan de interés',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 1, child: Text('Plan Básico — GRATIS')),
                DropdownMenuItem(
                  value: 2,
                  child: Text('Plan Medio — \$5.000/mes'),
                ),
                DropdownMenuItem(
                  value: 3,
                  child: Text('Plan Premium VIP — \$20.000/mes'),
                ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => planId = val);
              },
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.play_arrow),
                label: const Text(
                  'Simular Envío (No guarda datos reales)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: _simularEnvio,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
