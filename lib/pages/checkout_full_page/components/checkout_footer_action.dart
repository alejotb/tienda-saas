import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:baul_pandora/auth/supabase_auth/auth_util.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/custom_functions.dart' as functions;
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_widgets.dart';
import 'package:baul_pandora/pages/success_page/success_page_widget.dart';
import 'package:baul_pandora/services/cart_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import '../checkout_full_page_model.dart';

class CheckoutFooterAction extends StatefulWidget {
  const CheckoutFooterAction({
    super.key,
    required this.model,
    this.onUpdate,
  });

  final CheckoutFullPageModel model;
  final VoidCallback? onUpdate;

  @override
  State<CheckoutFooterAction> createState() => _CheckoutFooterActionState();
}

class _CheckoutFooterActionState extends State<CheckoutFooterAction> {
  bool _isSubmitting = false;

  Map<String, dynamic> _buildStructuredShippingAddress() {
    if (widget.model.deliveryType == 'Casa') {
      final hasSaved = widget.model.direccionesGuardadas.isNotEmpty;
      final addr = hasSaved
          ? widget.model.direccionesGuardadas.firstWhere(
              (a) => a.defaultAddress == true,
              orElse: () => widget.model.address ?? widget.model.direccionesGuardadas.first,
            )
          : widget.model.address;

      final parts = [
        addr?.address,
        addr?.address2,
        addr?.city,
        addr?.state,
        if (addr?.postalCode != null && addr!.postalCode != 0)
          addr.postalCode.toString(),
      ].where((e) => e != null && e.trim().isNotEmpty).cast<String>().toList();

      return {
        'tipo_entrega': 'casa',
        'courier': widget.model.selectedCourier ?? '',
        'nombre_direccion': addr?.addressName ?? 'Casa',
        'direccion': addr?.address ?? parts.join(', '),
        'direccion_2': addr?.address2 ?? '',
        'ciudad': addr?.city ?? '',
        'estado': addr?.state ?? '',
        'codigo_postal': addr?.postalCode ?? 0,
        'resumen': 'Casa: ${parts.join(", ")}',
      };
    }

    if (widget.model.deliveryType == 'Oficina') {
      String agencyName = widget.model.selectedAgency ?? '';
      if (agencyName.startsWith('Oficina: ')) {
        agencyName = agencyName.replaceFirst('Oficina: ', '');
      }
      final code = (widget.model.featuredAgencyCode?.isNotEmpty == true)
          ? widget.model.featuredAgencyCode!
          : (widget.model.address?.agencia ?? '');
      final codeStr = code.isNotEmpty ? ' (Cod: $code)' : '';

      return {
        'tipo_entrega': 'oficina',
        'courier': widget.model.selectedCourier ?? '',
        'agencia': agencyName,
        'codigo_agencia': code,
        'direccion': 'Oficina: $agencyName$codeStr',
        'resumen': 'Oficina: $agencyName$codeStr',
      };
    }

    final personName = widget.model.personNameController.text.trim();
    final personPhone = widget.model.personPhoneController.text.trim();
    return {
      'tipo_entrega': 'persona',
      'nombre_receptor': personName,
      'telefono': personPhone,
      'direccion': 'Entrega en persona: $personName - Tel: $personPhone',
      'resumen': 'Persona: $personName - Tel: $personPhone',
    };
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    if (!widget.model.isOrderReady) {
      String message = 'Por favor, completa la información necesaria.';
      if (!widget.model.isValidLocation) {
        message = 'Por favor, completa la dirección de envío.';
      } else if (!widget.model.isValidShipping) {
        message = 'Por favor, selecciona un método de envío.';
      } else if (!widget.model.isValidPayment) {
        message = 'Por favor, completa los datos de pago.';
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: FlutterFlowTheme.of(context).titleMedium.override(
                  font: GoogleFonts.interTight(
                    fontWeight: FlutterFlowTheme.of(context).titleMedium.fontWeight,
                    fontStyle: FlutterFlowTheme.of(context).titleMedium.fontStyle,
                  ),
                  color: Colors.white,
                  letterSpacing: 0.0,
                ),
          ),
          duration: const Duration(milliseconds: 4000),
          backgroundColor: FlutterFlowTheme.of(context).primary,
        ),
      );
      return;
    }

    final storeId = StoreThemeService.instance.currentStore?.id.isNotEmpty == true
        ? StoreThemeService.instance.currentStore!.id
        : FFAppState().activeStoreId;

    if (storeId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se detectó la tienda activa. Recarga e intenta de nuevo.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // 1. Validación previa de stock para informar al usuario si algún ítem cambió
      final mensajesAjuste = await CartService.instance
          .validateAndAdjustStock(widget.model.productosSeleccionados);

      if (mensajesAjuste.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Atención: Se ajustaron cantidades por disponibilidad:\n${mensajesAjuste.join(", ")}',
            ),
            backgroundColor: Colors.orange.shade800,
            duration: const Duration(seconds: 5),
          ),
        );
      }

      final shippingAddressJson = _buildStructuredShippingAddress();
      final paymentDetails =
          Map<String, dynamic>.from(functions.prepararJsonPago(widget.model.pago));

      final normalizedPayType =
          StorePaymentMethod.normalizePaymentType(widget.model.pago?.tipo);
      final isVesPayment =
          normalizedPayType == 'pago_movil' || normalizedPayType == 'transferencia';

      final double rate = (widget.model.bcvRate != null && widget.model.bcvRate! > 0)
          ? widget.model.bcvRate!
          : 1.0;
      final double montoIngresado = widget.model.pago?.montoUsd ?? 0.0;
      final double amountUsd = isVesPayment ? (montoIngresado / rate) : montoIngresado;
      final double amountVes = isVesPayment ? montoIngresado : (montoIngresado * rate);

      final currentUserObj = SupaFlow.client.auth.currentUser;
      String emisorNombre = widget.model.pago?.nombre.trim() ?? '';
      if (emisorNombre.isEmpty || emisorNombre == 'Anónimo') {
        emisorNombre = currentUserObj?.userMetadata?['full_name']?.toString() ??
            widget.model.personNameController.text.trim();
        if (emisorNombre.isEmpty && currentUserObj != null) {
          try {
            final userRow = await SupaFlow.client
                .from('usuarios')
                .select('nombre_completo')
                .eq('id', currentUserObj.id)
                .maybeSingle();
            emisorNombre = userRow?['nombre_completo']?.toString() ?? '';
          } catch (_) {}
        }
      }
      if (emisorNombre.isEmpty) emisorNombre = 'Cliente';

      String emisorEmail = widget.model.pago?.email.trim() ?? '';
      if (emisorEmail.isEmpty || emisorEmail == 'N/A') {
        emisorEmail = currentUserObj?.email ?? '';
      }

      final String emisorTelefono = widget.model.pago?.numeroTelefono.trim().isNotEmpty == true
          ? widget.model.pago!.numeroTelefono.trim()
          : widget.model.personPhoneController.text.trim();

      // Enriquecer datos_pago con el formato que lee `crear_pedido_seguro`
      final datosPagoRpc = <String, dynamic>{
        ...paymentDetails,
        'canal': 'checkout_web',
        'tipo': widget.model.pago?.tipo ?? '',
        'moneda': isVesPayment ? 'VES' : 'USD',
        'monto': amountUsd > 0 ? amountUsd : widget.model.totalPrice,
        'amount_usd_calculated': amountUsd,
        'amount_ves': amountVes,
        'exchange_rate_applied': rate,
        'referencia': widget.model.pago?.referencia ?? '',
        'comprobante_url': widget.model.pago?.comprobanteUrl ?? '',
        'nombre_emisor': emisorNombre,
        'email_emisor': emisorEmail,
        'telefono_emisor': emisorTelefono,
        'banco_emisor': widget.model.pago?.bancoEnviado ?? '',
      };

      // 2. Separar productos nuevos vs liquidación de apartados existentes
      final productosNuevos = widget.model.productosSeleccionados
          .where((item) => item['pedido_id'] == null && ((item['cantidad'] as num?)?.toInt() ?? 0) > 0)
          .toList();
      final productosApartados = widget.model.productosSeleccionados
          .where((item) => item['pedido_id'] != null)
          .toList();

      final Set<String> pedidosApartadosIds = productosApartados
          .map((p) => p['pedido_id'].toString())
          .where((id) => id.isNotEmpty)
          .toSet();

      if (productosNuevos.isEmpty && pedidosApartadosIds.isEmpty) {
        throw Exception('No hay productos con stock disponible para finalizar la compra.');
      }

      double totalConfirmadoServidor = 0.0;

      // 3. Crear pedido seguro en el servidor vía RPC `crear_pedido_seguro` (sin manipulación de precios ni doble descuento)
      if (productosNuevos.isNotEmpty) {
        final rpcResult = await CartService.instance.createOrderSecure(
          storeId: storeId,
          items: productosNuevos
              .map((item) => {
                    'product_id': item['id'].toString(),
                    'quantity': (item['cantidad'] as num?)?.toInt() ?? 1,
                  })
              .toList(),
          shippingAddress: shippingAddressJson,
          datosPago: datosPagoRpc,
          nombreCliente: emisorNombre,
          emailCliente: emisorEmail.isEmpty ? null : emisorEmail,
          telefonoCliente: emisorTelefono.isEmpty ? null : emisorTelefono,
          esApartado: false,
          codigoCupon: widget.model.couponCode,
        );

        if (!rpcResult.success) {
          throw Exception(rpcResult.errorMessage ?? 'No se pudo registrar el pedido.');
        }

        totalConfirmadoServidor += rpcResult.total;
      }

      // 4. Registrar pago pendiente para liquidación de apartados existentes (nunca marcar pagado desde cliente ni volver a descontar stock)
      if (pedidosApartadosIds.isNotEmpty) {
        final pagoRow = await SupaFlow.client
            .from('pagos')
            .insert({
              'tienda_id': storeId,
              'pedido_id': pedidosApartadosIds.first,
              'monto': amountUsd > 0 ? amountUsd : widget.model.totalPrice,
              'amount_usd_calculated': amountUsd,
              'amount_ves': amountVes,
              'exchange_rate_applied': rate,
              'tipo': widget.model.pago?.tipo,
              'referencia': widget.model.pago?.referencia,
              'comprobante_url': widget.model.pago?.comprobanteUrl,
              'nombre_emisor': emisorNombre,
              'email_emisor': emisorEmail.isEmpty ? 'N/A' : emisorEmail,
              'telefono_emisor': emisorTelefono,
              'banco_emisor': widget.model.pago?.bancoEnviado,
              'moneda': isVesPayment ? 'VES' : 'USD',
              'estado': 'pendiente',
            })
            .select('id')
            .single();

        final relaciones = pedidosApartadosIds
            .map((pid) => {'pago_id': pagoRow['id'], 'pedido_id': pid})
            .toList();
        try {
          await SupaFlow.client.from('pago_pedidos').insert(relaciones);
        } catch (_) {}

        if (totalConfirmadoServidor == 0.0) {
          totalConfirmadoServidor = widget.model.totalPrice;
        }
      }

      // 5. Limpiar del carrito solo los productos nuevos comprados
      final productosCompradosIds =
          productosNuevos.map((p) => p['id'].toString()).toList();
      if (productosCompradosIds.isNotEmpty) {
        await CartService.instance.removePurchasedItems(productosCompradosIds);
      }

      // 6. Persistir preferencias de dirección del usuario
      await widget.model.saveUserPreferences();

      if (!mounted) return;
      context.pushNamed(
        SuccessPageWidget.routeName,
        queryParameters: {
          'orderTotal': serializeParam(totalConfirmadoServidor, ParamType.double),
        }.withoutNulls,
      );
    } catch (e, stackTrace) {
      debugPrint('Error procesando checkout seguro: $e');
      debugPrint('$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al procesar el pedido: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FFButtonWidget(
      onPressed: _isSubmitting ? null : _handleSubmit,
      text: _isSubmitting ? 'Procesando pedido...' : 'Finalizar Compra',
      options: FFButtonOptions(
        width: double.infinity,
        height: 48.0,
        padding: const EdgeInsets.all(0.0),
        iconPadding: const EdgeInsetsDirectional.fromSTEB(0.0, 0.0, 0.0, 0.0),
        color: FlutterFlowTheme.of(context).primary,
        disabledColor: FlutterFlowTheme.of(context).alternate,
        textStyle: FlutterFlowTheme.of(context).titleSmall.override(
              font: GoogleFonts.interTight(
                fontWeight: FlutterFlowTheme.of(context).titleSmall.fontWeight,
                fontStyle: FlutterFlowTheme.of(context).titleSmall.fontStyle,
              ),
              color: Colors.white,
              letterSpacing: 0.0,
            ),
        elevation: 2.0,
        borderSide: const BorderSide(
          color: Colors.transparent,
          width: 1.0,
        ),
        borderRadius: BorderRadius.circular(50.0),
        hoverColor: FlutterFlowTheme.of(context).accent1,
        hoverBorderSide: BorderSide(
          color: FlutterFlowTheme.of(context).primary,
          width: 1.0,
        ),
        hoverTextColor: FlutterFlowTheme.of(context).primary,
      ),
    );
  }
}
