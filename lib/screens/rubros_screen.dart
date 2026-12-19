import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'resultados_screen.dart';

class RubrosScreen extends StatefulWidget {
  final int categoriaId;
  final String categoriaNombre;

  const RubrosScreen({
    super.key,
    required this.categoriaId,
    required this.categoriaNombre,
  });

  @override
  State<RubrosScreen> createState() => _RubrosScreenState();
}

class _RubrosScreenState extends State<RubrosScreen> {
  List<dynamic> rubros = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchRubros();
  }

  Future<void> fetchRubros() async {
    try {
      final url = Uri.parse(
        'https://guia-norte-backend-q7ah.onrender.com/api/categorias/${widget.categoriaId}/rubros',
      );
      final response = await http.get(url);

      if (response.statusCode == 200 && mounted) {
        final List<dynamic> lista = json.decode(response.body);
        // Primero los rubros que tienen profesionales (de mayor a menor); vacíos abajo en orden alfabético
        lista.sort((a, b) {
          final int cantA =
              int.tryParse(a['cantidad_profesionales']?.toString() ?? '0') ?? 0;
          final int cantB =
              int.tryParse(b['cantidad_profesionales']?.toString() ?? '0') ?? 0;
          final bool tieneA = cantA > 0;
          final bool tieneB = cantB > 0;

          if (tieneA != tieneB) {
            return tieneA ? -1 : 1;
          }
          if (cantB != cantA) {
            return cantB.compareTo(cantA);
          }
          return a['nombre'].toString().toLowerCase().compareTo(
            b['nombre'].toString().toLowerCase(),
          );
        });
        setState(() {
          rubros = lista;
          isLoading = false;
        });
      } else if (mounted) {
        setState(() => isLoading = false);
      }
    } catch (e) {
      debugPrint('Error: $e');
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          widget.categoriaNombre,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).primaryColor,
              ),
            )
          : rubros.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.inbox,
                    size: 64,
                    color: isDark ? Colors.white24 : Colors.black26,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Próximamente más servicios',
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              color: Theme.of(context).primaryColor,
              onRefresh: fetchRubros,
              child: ListView.builder(
                padding: const EdgeInsets.all(16.0),
                itemCount: rubros.length,
                itemBuilder: (context, index) {
                  final rubro = rubros[index];
                  final int cantProf =
                      int.tryParse(
                        rubro['cantidad_profesionales']?.toString() ?? '0',
                      ) ??
                      0;
                  final bool vacio = cantProf == 0;

                  return Card(
                    color: vacio
                        ? (isDark
                              ? Colors.red.shade900.withValues(alpha: 0.22)
                              : Colors.red.shade50)
                        : Theme.of(context).cardColor,
                    elevation: vacio ? 0 : 1.5,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: vacio
                            ? Colors.red.shade400
                            : (isDark ? Colors.white12 : Colors.black12),
                        width: vacio ? 1.2 : 1,
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: vacio
                              ? Colors.red.withValues(alpha: 0.14)
                              : Theme.of(context).primaryColor
                                    .withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          vacio ? Icons.error_outline : Icons.work_outline,
                          color: vacio
                              ? Colors.red.shade600
                              : Theme.of(context).primaryColor,
                        ),
                      ),
                      title: Text(
                        '${rubro['nombre']} ($cantProf)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.5,
                          color: vacio
                              ? (isDark
                                    ? Colors.red.shade200
                                    : Colors.red.shade800)
                              : Theme.of(context).textTheme.bodyLarge?.color,
                        ),
                      ),
                      subtitle: Text(
                        vacio
                            ? 'Sin profesionales registrados aún'
                            : (cantProf == 1
                                  ? '1 profesional disponible'
                                  : '$cantProf profesionales disponibles'),
                        style: TextStyle(
                          fontSize: 12,
                          color: vacio
                              ? (isDark
                                    ? Colors.red.shade300
                                    : Colors.red.shade600)
                              : Colors.green.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: vacio
                            ? Colors.red.shade400
                            : (isDark ? Colors.white54 : Colors.black54),
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ResultadosScreen(
                              rubroId: rubro['id'],
                              rubroNombre: '${rubro['nombre']} ($cantProf)',
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
    );
  }
}
