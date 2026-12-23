import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

/// Muestra las instrucciones y datos de pago configurados privadamente por la tienda activa
/// desde la tabla `tienda_metodos_pago` (sin datos personales hardcodeados).
class PaymentInstructionsComponent extends StatefulWidget {
  const PaymentInstructionsComponent({
    super.key,
    required this.paymentType,
    this.storeId,
  });

  final String? paymentType;
  final String? storeId;

  @override
  State<PaymentInstructionsComponent> createState() =>
      _PaymentInstructionsComponentState();
}

class _PaymentInstructionsComponentState
    extends State<PaymentInstructionsComponent> {
  String? _loadedStoreId;
  bool _loading = false;
  List<StorePaymentMethod> _methods = const [];

  String get _effectiveStoreId {
    if (widget.storeId != null && widget.storeId!.isNotEmpty) {
      return widget.storeId!;
    }
    final themedId = StoreThemeService.instance.currentStore?.id ?? '';
    if (themedId.isNotEmpty) return themedId;
    return FFAppState().activeStoreId;
  }

  @override
  void initState() {
    super.initState();
    _loadStorePaymentMethods();
  }

  @override
  void didUpdateWidget(covariant PaymentInstructionsComponent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_effectiveStoreId != _loadedStoreId) {
      _loadStorePaymentMethods();
    }
  }

  Future<void> _loadStorePaymentMethods() async {
    final storeId = _effectiveStoreId;
    if (storeId.isEmpty) {
      if (mounted) {
        setState(() {
          _loadedStoreId = '';
          _methods = const [];
          _loading = false;
        });
      }
      return;
    }

    setState(() {
      _loading = true;
      _loadedStoreId = storeId;
    });

    final methods = await StoreService.instance.getStorePaymentMethods(storeId);
    if (!mounted) return;
    setState(() {
      _methods = methods;
      _loading = false;
    });
  }

  void _copyToClipboard(BuildContext context, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copiado: $text')),
    );
  }

  Widget _buildDataItem(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: value),
                ],
              ),
              style: FlutterFlowTheme.of(context).bodyMedium,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 16),
            tooltip: 'Copiar $label',
            onPressed: () => _copyToClipboard(context, value),
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.all(8),
          ),
        ],
      ),
    );
  }

  List<Map<String, String>> _extractFields(StorePaymentMethod m) {
    final fields = <Map<String, String>>[];
    void addIfPresent(String label, String? value) {
      final v = value?.trim() ?? '';
      if (v.isNotEmpty) {
        fields.add({'label': label, 'value': v});
      }
    }

    addIfPresent('Titular', m.titular);
    addIfPresent('Banco', m.banco);
    addIfPresent('C.I. / RIF', m.cedulaRif);
    addIfPresent('Teléfono', m.telefono);
    addIfPresent('Cuenta', m.numeroCuenta);
    addIfPresent('Correo / Wallet', m.correoWallet);
    return fields;
  }

  @override
  Widget build(BuildContext context) {
    final normalized = StorePaymentMethod.normalizePaymentType(widget.paymentType);
    if (widget.paymentType == null ||
        normalized.isEmpty ||
        normalized == 'efectivo') {
      return const SizedBox.shrink();
    }

    final theme = FlutterFlowTheme.of(context);

    if (_loading) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.secondaryBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.alternate),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: theme.primary),
            ),
            const SizedBox(width: 12),
            Text('Cargando datos de pago de la tienda...', style: theme.bodySmall),
          ],
        ),
      );
    }

    final matching = _methods
        .where((m) => m.matchesPaymentType(widget.paymentType))
        .toList();

    if (matching.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.secondaryBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.alternate),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 20, color: theme.secondaryText),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Esta tienda aún no ha publicado datos automáticos para ${widget.paymentType}. Coordina el pago directamente con el vendedor o selecciona otro método.',
                style: theme.bodySmall.override(
                  fontFamily: 'Inter',
                  color: theme.secondaryText,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < matching.length; i++) ...[
            if (i > 0) const Divider(height: 20),
            Text(
              matching[i].etiqueta.isNotEmpty
                  ? matching[i].etiqueta
                  : 'Datos para ${widget.paymentType}',
              style: theme.titleSmall.override(
                fontWeight: FontWeight.bold,
                fontFamily: 'Inter',
              ),
            ),
            const SizedBox(height: 8),
            ..._extractFields(matching[i])
                .map((item) => _buildDataItem(context, item['label']!, item['value']!)),
            if ((matching[i].instrucciones ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                matching[i].instrucciones!.trim(),
                style: theme.bodySmall.override(
                  fontFamily: 'Inter',
                  color: theme.secondaryText,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
