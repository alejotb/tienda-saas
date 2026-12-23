import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/pages/full_cart_view/full_cart_view_model.dart';
import '/services/cart_service.dart';
import '/services/exchange_rate_service.dart';
import 'package:baul_pandora/backend/schema/structs/pago_struct.dart';

class ApartadoPaymentSheet extends StatefulWidget {
  final String pedidoId;
  final double saldoPendiente;

  const ApartadoPaymentSheet({
    super.key,
    required this.pedidoId,
    required this.saldoPendiente,
  });

  @override
  State<ApartadoPaymentSheet> createState() => _ApartadoPaymentSheetState();
}

class _ApartadoPaymentSheetState extends State<ApartadoPaymentSheet> {
  final _montoController = TextEditingController();
  final _referenciaController = TextEditingController();
  String _moneda = 'USD';
  Uint8List? _imageBytes;
  bool _isUploading = false;
  double _bcvRate = 0.0;

  @override
  void initState() {
    super.initState();
    _loadRate();
  }

  @override
  void dispose() {
    _montoController.dispose();
    _referenciaController.dispose();
    super.dispose();
  }

  Future<void> _loadRate() async {
    try {
      final rate = await ExchangeRateService.instance.getBcvRate();
      if (mounted) setState(() => _bcvRate = rate);
    } catch (e) {
      debugPrint('Error loading rate: $e');
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      final bytes = await pickedFile.readAsBytes();
      if (mounted) {
        setState(() {
          _imageBytes = bytes;
        });
      }
    }
  }

  Future<void> _confirmPayment() async {
    final monto = double.tryParse(_montoController.text.replaceAll(',', '.').trim());
    if (monto == null || monto <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, ingresa un monto válido')),
      );
      return;
    }

    if (_imageBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, sube el comprobante de pago')),
      );
      return;
    }

    setState(() => _isUploading = true);

    try {
      final publicUrl = await CartService.instance
          .uploadPaymentProofBytes(_imageBytes!, widget.pedidoId);
      if (publicUrl == null) throw Exception('Error al subir el comprobante');

      if (!mounted) return;
      final model = context.read<FullCartViewModel>();
      final rate = _bcvRate > 0 ? _bcvRate : (model.bcvRate > 0 ? model.bcvRate : 1.0);
      final pago = PagoStruct(
        tipo: _moneda == 'VES' ? 'Pago Movil' : 'Transferencia',
        montoVes: _moneda == 'VES' ? monto : 0.0,
        montoUsd: _moneda == 'USD' ? monto : (monto / rate),
        tasaAplicada: rate,
        referencia: _referenciaController.text.trim().isNotEmpty
            ? _referenciaController.text.trim()
            : 'Abono manual',
      );

      final result = await model.pagarApartado(
        pedidoId: widget.pedidoId,
        pago: pago,
        comprobante: publicUrl,
      );

      if (!mounted) return;
      if (result['success'] == true) {
        Navigator.pop(context, true);
      } else {
        throw Exception(result['message'] ?? 'No se pudo registrar el abono');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String get _conversionText {
    if (_bcvRate == 0) return 'Cargando tasa...';
    final parsed =
        double.tryParse(_montoController.text.replaceAll(',', '.').trim()) ?? 0.0;
    if (_moneda == 'USD') {
      final vesAmount = parsed * _bcvRate;
      return 'Aproximadamente ${formatNumber(vesAmount, formatType: FormatType.decimal, decimalType: DecimalType.automatic, currency: 'Bs.')}';
    }
    final usdAmount = parsed / _bcvRate;
    return 'Aproximadamente \$${usdAmount.toStringAsFixed(2)} USD';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: FlutterFlowTheme.of(context).primaryBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FlutterFlowTheme.of(context).alternate,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Completar Abono',
              style: FlutterFlowTheme.of(context).titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Saldo pendiente: \$${widget.saldoPendiente.toStringAsFixed(2)}',
              style: FlutterFlowTheme.of(context).bodyMedium,
            ),
            if (_bcvRate > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Text(
                      formatNumber(
                        widget.saldoPendiente * _bcvRate,
                        formatType: FormatType.decimal,
                        decimalType: DecimalType.automatic,
                        currency: 'Bs.',
                      ),
                      style: FlutterFlowTheme.of(context).bodySmall.override(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.content_copy, size: 16),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: (widget.saldoPendiente * _bcvRate)
                                .toStringAsFixed(2)));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Monto en Bs. copiado')),
                        );
                      },
                    )
                  ],
                ),
              ),
            const SizedBox(height: 20),
            Text('Monto del abono', style: FlutterFlowTheme.of(context).labelMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _montoController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (val) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Ej: 10.00',
                prefixText: _moneda == 'USD' ? '\$ ' : 'Bs. ',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _conversionText,
              style: FlutterFlowTheme.of(context).bodySmall.override(
                    fontFamily: 'Inter',
                    color: FlutterFlowTheme.of(context).secondaryText,
                  ),
            ),
            const SizedBox(height: 16),
            Text('Moneda', style: FlutterFlowTheme.of(context).labelMedium),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _moneda,
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: ['USD', 'VES']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (val) => setState(() => _moneda = val!),
            ),
            const SizedBox(height: 16),
            Text('Referencia (opcional)', style: FlutterFlowTheme.of(context).labelMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _referenciaController,
              decoration: InputDecoration(
                hintText: 'Últimos dígitos de la referencia',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            Text('Comprobante de pago', style: FlutterFlowTheme.of(context).labelMedium),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _pickImage,
              child: Container(
                width: double.infinity,
                height: 120,
                decoration: BoxDecoration(
                  color: FlutterFlowTheme.of(context).secondaryBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FlutterFlowTheme.of(context).alternate),
                ),
                child: _imageBytes == null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.cloud_upload,
                              color: FlutterFlowTheme.of(context).secondaryText),
                          Text('Tocar para subir imagen',
                              style: FlutterFlowTheme.of(context).bodySmall),
                        ],
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(_imageBytes!, fit: BoxFit.cover),
                      ),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FlutterFlowTheme.of(context).primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isUploading ? null : _confirmPayment,
                child: _isUploading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Confirmar Abono',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
