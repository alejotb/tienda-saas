import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:intl/intl.dart';

class CashCloseSummary {
  final DateTime date;
  final int totalOrders;
  final double totalUsd;
  final Map<String, double> totalsByMethod;
  final Map<String, int> countsByMethod;

  const CashCloseSummary({
    required this.date,
    required this.totalOrders,
    required this.totalUsd,
    required this.totalsByMethod,
    required this.countsByMethod,
  });

  /// Calcula el cuadre diario agrupando pedidos aprobados/pagados por método de pago.
  factory CashCloseSummary.fromOrderMaps(
    DateTime date,
    List<Map<String, dynamic>> orders,
  ) {
    final totalsByMethod = <String, double>{};
    final countsByMethod = <String, int>{};
    double grandTotal = 0.0;

    for (final order in orders) {
      final amount = (order['total_price'] as num?)?.toDouble() ?? 0.0;
      grandTotal += amount;

      String method = 'Otro / Sin especificar';
      final datosPago = order['datos_pago'];
      if (datosPago is Map) {
        final rawTipo = (datosPago['tipo'] ?? datosPago['metodo'] ?? '')
            .toString()
            .trim();
        if (rawTipo.isNotEmpty) {
          method = rawTipo;
        }
      }

      totalsByMethod[method] = (totalsByMethod[method] ?? 0.0) + amount;
      countsByMethod[method] = (countsByMethod[method] ?? 0) + 1;
    }

    return CashCloseSummary(
      date: date,
      totalOrders: orders.length,
      totalUsd: grandTotal,
      totalsByMethod: totalsByMethod,
      countsByMethod: countsByMethod,
    );
  }

  String toShareableText(String storeName) {
    final dateStr = DateFormat('dd/MM/yyyy').format(date);
    final buf = StringBuffer()
      ..writeln('📊 *CUADRE DE CAJA — $storeName*')
      ..writeln('📅 Fecha: $dateStr')
      ..writeln('🧾 Pedidos confirmados: $totalOrders')
      ..writeln('💵 Total cobrado: \$${totalUsd.toStringAsFixed(2)}')
      ..writeln('');
    if (totalsByMethod.isNotEmpty) {
      buf.writeln('*Desglose por método:*');
      for (final entry in totalsByMethod.entries) {
        final count = countsByMethod[entry.key] ?? 0;
        buf.writeln(
            '• ${entry.key}: \$${entry.value.toStringAsFixed(2)} ($count)');
      }
    }
    return buf.toString().trim();
  }
}

/// Diálogo de Cuadre / Cierre de Caja diario para cajeros y administradores.
class AdminCashCloseDialog extends StatefulWidget {
  const AdminCashCloseDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const AdminCashCloseDialog(),
    );
  }

  @override
  State<AdminCashCloseDialog> createState() => _AdminCashCloseDialogState();
}

class _AdminCashCloseDialogState extends State<AdminCashCloseDialog> {
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = true;
  CashCloseSummary? _summary;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final storeId = FFAppState().activeStoreId.trim();
      if (storeId.isEmpty) {
        throw Exception('No hay una tienda activa.');
      }

      final startOfDay = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
      ).toUtc();
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final res = await SupaFlow.client
          .from('pedidos')
          .select('id, total_price, status, datos_pago, created_at')
          .eq('tienda_id', storeId)
          .inFilter('status', ['pagado', 'confirmado', 'completado', 'despachado'])
          .gte('created_at', startOfDay.toIso8601String())
          .lt('created_at', endOfDay.toIso8601String());

      final rows = (res as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      if (!mounted) return;
      setState(() {
        _summary = CashCloseSummary.fromOrderMaps(_selectedDate, rows);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo cargar el cuadre de caja: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
      _loadSummary();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final storeName =
        StoreThemeService.instance.currentStore?.nombre ?? 'Mi Tienda';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      backgroundColor: theme.secondaryBackground,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.point_of_sale_rounded,
                          color: theme.primary, size: 26),
                      const SizedBox(width: 10),
                      Text(
                        'Cuadre de Caja',
                        style: theme.titleLarge
                            .override(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Fecha: ${DateFormat('dd/MM/yyyy').format(_selectedDate)}',
                    style:
                        theme.bodyMedium.override(fontWeight: FontWeight.w600),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 15),
                    label: const Text('Cambiar fecha'),
                  ),
                ],
              ),
              const Divider(height: 24),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(_error!, style: const TextStyle(color: Colors.red))
              else if (_summary != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border:
                        Border.all(color: Colors.green.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Total cobrado',
                              style: theme.bodySmall
                                  .override(color: theme.secondaryText)),
                          Text(
                            '\$${_summary!.totalUsd.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),
                      Chip(
                        label: Text(
                          '${_summary!.totalOrders} pedidos',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Desglose por método de pago',
                  style: theme.bodyMedium.override(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (_summary!.totalsByMethod.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No se registraron pagos confirmados en esta fecha.',
                      style: TextStyle(color: theme.secondaryText),
                    ),
                  )
                else
                  ..._summary!.totalsByMethod.entries.map((entry) {
                    final count = _summary!.countsByMethod[entry.key] ?? 0;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.payments_outlined,
                          color: theme.primary, size: 20),
                      title: Text(entry.key,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('$count pago(s)'),
                      trailing: Text(
                        '\$${entry.value.toStringAsFixed(2)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    );
                  }),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      final text = _summary!.toShareableText(storeName);
                      Clipboard.setData(ClipboardData(text: text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Resumen de cuadre copiado para pegar en WhatsApp.'),
                          backgroundColor: Color(0xFF16A34A),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copiar resumen para WhatsApp'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
