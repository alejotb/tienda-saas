import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

class AdminStoreSettingsView extends StatefulWidget {
  const AdminStoreSettingsView({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  State<AdminStoreSettingsView> createState() => _AdminStoreSettingsViewState();
}

class _AdminStoreSettingsViewState extends State<AdminStoreSettingsView> {
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingLogo = false;
  bool _isUploadingBanner = false;

  StoreData? _store;
  List<StorePaymentMethod> _paymentMethods = [];
  double _liveBcvRate = 0.0;

  // Branding & Portada
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _bannerTitleCtrl = TextEditingController();
  final _bannerSubtitleCtrl = TextEditingController();
  final _shippingNoteCtrl = TextEditingController();
  final _tasaManualCtrl = TextEditingController();
  final _apartadoMinCtrl = TextEditingController();
  final _apartadoDaysCtrl = TextEditingController();

  String? _logoUrl;
  String? _bannerUrl;
  String _primaryHex = '#6366F1';
  String _secondaryHex = '#4F46E5';
  String _layoutPortada = 'clasico';
  bool _mostrarBanner = true;
  bool _mostrarCategorias = true;

  // Tasa de cambio & doble moneda (2A)
  String _tasaModo = 'bcv'; // 'bcv' (automática oficial por defecto) | 'manual'
  bool _mostrarDobleMoneda = true;

  // Módulos y envíos
  bool _permiteInvitados = true;
  bool _permiteApartados = false;
  bool _whatsappActivo = true;
  bool _wooHabilitado = false;
  bool _shopifyHabilitado = false;
  bool _deliveryLocal = true;
  bool _envioNacional = true;
  bool _retiroTienda = false;

  static const List<Map<String, String>> _paymentTypes = [
    {'id': 'pago_movil', 'label': 'Pago Móvil'},
    {'id': 'transferencia', 'label': 'Transferencia Bancaria'},
    {'id': 'zelle', 'label': 'Zelle'},
    {'id': 'binance', 'label': 'Binance Pay / USDT'},
    {'id': 'paypal', 'label': 'PayPal'},
    {'id': 'zinli', 'label': 'Zinli'},
    {'id': 'efectivo', 'label': 'Efectivo / Divisas'},
    {'id': 'otro', 'label': 'Otro'},
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _bannerTitleCtrl.dispose();
    _bannerSubtitleCtrl.dispose();
    _shippingNoteCtrl.dispose();
    _tasaManualCtrl.dispose();
    _apartadoMinCtrl.dispose();
    _apartadoDaysCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        StoreService.instance.getMyStore(),
        ExchangeRateService.instance.getBcvRate(),
      ]);
      final store = results[0] as StoreData?;
      _liveBcvRate = results[1] as double;
      _store = store;
      if (store != null) {
        _nameCtrl.text = store.nombre;
        _phoneCtrl.text = store.telefonoContacto ?? '';
        _emailCtrl.text = store.emailContacto ?? '';
        _addressCtrl.text = store.direccionFisica ?? '';
        _logoUrl = store.logoUrl;
        _bannerUrl = store.bannerUrl;
        _primaryHex = store.colorPrimario;
        _secondaryHex = store.colorSecundario;
        _layoutPortada = store.layoutPortada;
        _bannerTitleCtrl.text = store.tituloBanner;
        _bannerSubtitleCtrl.text = store.subtituloBanner;
        _mostrarBanner = store.mostrarBanner;
        _mostrarCategorias = store.mostrarCategorias;

        _tasaModo = store.tasaModo;
        _mostrarDobleMoneda = store.mostrarDobleMoneda;
        _tasaManualCtrl.text = store.tasaManual > 0
            ? store.tasaManual.toStringAsFixed(2)
            : (_liveBcvRate > 0 ? _liveBcvRate.toStringAsFixed(2) : '');
        _apartadoMinCtrl.text = store.apartadoReservaMinima.toStringAsFixed(2);
        _apartadoDaysCtrl.text = '${store.apartadoPlazoDias}';

        _permiteInvitados = store.permiteInvitados;
        _permiteApartados = store.permiteApartados;
        _whatsappActivo = store.whatsappActivo;
        _wooHabilitado = store.wooHabilitado;
        _shopifyHabilitado = store.shopifyHabilitado;

        _deliveryLocal = store.deliveryLocal;
        _envioNacional = store.envioNacional;
        _retiroTienda = store.retiroTienda;
        _shippingNoteCtrl.text = store.notaEnvio;

        _paymentMethods = await StoreService.instance.getStorePaymentMethods(
          store.id,
          onlyActive: false,
        );
      }
    } catch (e) {
      debugPrint('Error cargando configuración de tienda: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUploadImage({required bool isBanner}) async {
    if (_store == null) return;
    final picker = ImagePicker();
    final xfile = await picker.pickImage(source: ImageSource.gallery);
    if (xfile == null) return;

    setState(() {
      if (isBanner) {
        _isUploadingBanner = true;
      } else {
        _isUploadingLogo = true;
      }
    });

    try {
      final bytes = await xfile.readAsBytes();
      final url = await StoreService.instance.uploadBrandingFile(
        fileBytes: bytes,
        fileName: xfile.name,
        storeSlug: _store!.slug,
        fileType: isBanner ? 'banner' : 'logo',
      );
      if (url != null && mounted) {
        setState(() {
          if (isBanner) {
            _bannerUrl = url;
          } else {
            _logoUrl = url;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isBanner
                ? 'Banner subido y optimizado. Recuerda pulsar Guardar.'
                : 'Logo subido y optimizado. Recuerda pulsar Guardar.'),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error subiendo imagen: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingBanner = false;
          _isUploadingLogo = false;
        });
      }
    }
  }

  Future<void> _saveSettings() async {
    if (_store == null || _isSaving) return;
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El nombre de la tienda es obligatorio.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final manualRate =
        double.tryParse(_tasaManualCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    if (_tasaModo == 'manual' && manualRate <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ingresa una tasa manual válida mayor a 0.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final apartadoMin =
        double.tryParse(_apartadoMinCtrl.text.trim().replaceAll(',', '.')) ??
            2.0;
    final apartadoDays =
        (int.tryParse(_apartadoDaysCtrl.text.trim()) ?? 7).clamp(1, 90);

    setState(() => _isSaving = true);
    try {
      final mergedAppearance =
          Map<String, dynamic>.from(_store!.configApariencia)
            ..addAll({
              'layout_portada': _layoutPortada,
              'titulo_banner': _bannerTitleCtrl.text.trim(),
              'subtitulo_banner': _bannerSubtitleCtrl.text.trim(),
              'mostrar_banner': _mostrarBanner,
              'mostrar_categorias': _mostrarCategorias,
              'tasa_modo': _tasaModo,
              'tasa_manual': _tasaModo == 'manual' ? manualRate : 0.0,
              'mostrar_doble_moneda': _mostrarDobleMoneda,
              'apartado_reserva_minima': apartadoMin > 0 ? apartadoMin : 2.0,
              'apartado_plazo_dias': apartadoDays,
            });

      final mergedShipping = Map<String, dynamic>.from(_store!.reglasEnvio)
        ..addAll({
          'delivery_local': _deliveryLocal,
          'envio_nacional': _envioNacional,
          'retiro_tienda': _retiroTienda,
          'nota_envio': _shippingNoteCtrl.text.trim(),
        });

      final updated = await StoreService.instance.updateStoreSettings(
        storeId: _store!.id,
        nombre: _nameCtrl.text.trim(),
        logoUrl: _logoUrl ?? '',
        bannerUrl: _bannerUrl ?? '',
        colorPrimario: _primaryHex,
        colorSecundario: _secondaryHex,
        telefonoContacto: _phoneCtrl.text.trim(),
        emailContacto: _emailCtrl.text.trim(),
        direccionFisica: _addressCtrl.text.trim(),
        permiteInvitados: _permiteInvitados,
        permiteApartados: _permiteApartados,
        whatsappActivo: _whatsappActivo,
        wooHabilitado: _wooHabilitado,
        shopifyHabilitado: _store!.isPro ? _shopifyHabilitado : false,
        configApariencia: mergedAppearance,
        reglasEnvio: mergedShipping,
      );
      if (updated != null && mounted) {
        setState(() => _store = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Configuración guardada y aplicada a tu tienda.'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar configuración: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openPaymentMethodModal({StorePaymentMethod? existing}) async {
    if (_store == null) return;

    String tipo = existing?.tipo ?? 'pago_movil';
    final etiquetaCtrl = TextEditingController(
      text: existing?.etiqueta ?? 'Pago Móvil',
    );
    final titularCtrl = TextEditingController(text: existing?.titular ?? '');
    final cedulaCtrl = TextEditingController(text: existing?.cedulaRif ?? '');
    final bancoCtrl = TextEditingController(text: existing?.banco ?? '');
    final telefonoCtrl = TextEditingController(text: existing?.telefono ?? '');
    final correoCtrl = TextEditingController(text: existing?.correoWallet ?? '');
    final cuentaCtrl = TextEditingController(text: existing?.numeroCuenta ?? '');
    final instrCtrl = TextEditingController(text: existing?.instrucciones ?? '');
    bool visiblePublicamente = existing?.visiblePublicamente ?? true;
    bool activo = existing?.activo ?? true;
    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (context, setModalState) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Text(
              existing == null
                  ? 'Nuevo Método de Pago'
                  : 'Editar ${existing.etiqueta}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: tipo,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de método',
                        border: OutlineInputBorder(),
                      ),
                      items: _paymentTypes
                          .map((t) => DropdownMenuItem<String>(
                                value: t['id'],
                                child: Text(t['label']!),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        setModalState(() {
                          tipo = val;
                          if (existing == null) {
                            final match = _paymentTypes
                                .firstWhere((e) => e['id'] == val);
                            etiquetaCtrl.text = match['label']!;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: etiquetaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre visible *',
                        hintText: 'Ej: Pago Móvil Banesco / Zelle Principal',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titularCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Titular / Razón social',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (tipo == 'pago_movil' || tipo == 'transferencia') ...[
                      TextField(
                        controller: bancoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Banco',
                          hintText: 'Ej: Banesco (0134) / Mercantil (0105)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: cedulaCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Cédula / RIF',
                          hintText: 'Ej: V-12345678 o J-12345678-9',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (tipo == 'pago_movil') ...[
                      TextField(
                        controller: telefonoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Teléfono afiliado',
                          hintText: 'Ej: 0414-1234567',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (tipo == 'transferencia') ...[
                      TextField(
                        controller: cuentaCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Número de cuenta (20 dígitos)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (tipo == 'zelle' ||
                        tipo == 'paypal' ||
                        tipo == 'binance' ||
                        tipo == 'zinli') ...[
                      TextField(
                        controller: correoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Correo / Pay ID / Wallet',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: instrCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Instrucciones adicionales (opcional)',
                        hintText: 'Ej: Enviar captura con número de referencia.',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mostrar datos en el checkout',
                          style: TextStyle(fontSize: 13)),
                      subtitle: const Text(
                        'Si lo desactivas, los datos quedan privados y el cliente te los pedirá por WhatsApp.',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: visiblePublicamente,
                      onChanged: (v) =>
                          setModalState(() => visiblePublicamente = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Método activo',
                          style: TextStyle(fontSize: 13)),
                      value: activo,
                      onChanged: (v) => setModalState(() => activo = v),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (etiquetaCtrl.text.trim().isEmpty) return;
                        setModalState(() => saving = true);
                        final method = StorePaymentMethod(
                          id: existing?.id ?? '',
                          tiendaId: _store!.id,
                          tipo: tipo,
                          etiqueta: etiquetaCtrl.text.trim(),
                          titular: titularCtrl.text.trim().isEmpty
                              ? null
                              : titularCtrl.text.trim(),
                          cedulaRif: cedulaCtrl.text.trim().isEmpty
                              ? null
                              : cedulaCtrl.text.trim(),
                          banco: bancoCtrl.text.trim().isEmpty
                              ? null
                              : bancoCtrl.text.trim(),
                          telefono: telefonoCtrl.text.trim().isEmpty
                              ? null
                              : telefonoCtrl.text.trim(),
                          correoWallet: correoCtrl.text.trim().isEmpty
                              ? null
                              : correoCtrl.text.trim(),
                          numeroCuenta: cuentaCtrl.text.trim().isEmpty
                              ? null
                              : cuentaCtrl.text.trim(),
                          instrucciones: instrCtrl.text.trim().isEmpty
                              ? null
                              : instrCtrl.text.trim(),
                          visiblePublicamente: visiblePublicamente,
                          activo: activo,
                        );
                        final ok = await StoreService.instance
                            .saveStorePaymentMethod(method);
                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                        if (ok) {
                          await _loadData();
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text('Método de pago guardado.'),
                                backgroundColor: Color(0xFF16A34A),
                              ),
                            );
                          }
                        } else if (mounted) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'No tienes permisos o ocurrió un error al guardar el método.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Guardar'),
              ),
            ],
          ),
        ),
      );
    } finally {
      etiquetaCtrl.dispose();
      titularCtrl.dispose();
      cedulaCtrl.dispose();
      bancoCtrl.dispose();
      telefonoCtrl.dispose();
      correoCtrl.dispose();
      cuentaCtrl.dispose();
      instrCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_store == null) {
      return const Center(child: Text('No hay tienda activa seleccionada.'));
    }

    final canConfigure =
        AppStateNotifier.instance.hasPermission('configurar_tienda');
    final canManagePayments =
        AppStateNotifier.instance.hasPermission('gestionar_pagos_config');

    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Configuración de Tienda',
                          style: theme.headlineSmall
                              .override(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Marca, portada, métodos de pago privados y módulos',
                          style: theme.bodySmall
                              .override(color: theme.secondaryText),
                        ),
                      ],
                    ),
                  ),
                  if (canConfigure)
                    ElevatedButton.icon(
                      onPressed: _isSaving ? null : _saveSettings,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.save_rounded, size: 18),
                      label: Text(_isSaving ? 'Guardando...' : 'Guardar'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                ],
              ),
            ),
            TabBar(
              labelColor: theme.primary,
              unselectedLabelColor: theme.secondaryText,
              indicatorColor: theme.primary,
              tabs: const [
                Tab(icon: Icon(Icons.palette_outlined), text: 'Marca y Portada'),
                Tab(icon: Icon(Icons.account_balance_outlined), text: 'Pagos Privados'),
                Tab(icon: Icon(Icons.tune_rounded), text: 'Módulos y Envíos'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildBrandingTab(theme, canConfigure),
                  _buildPaymentsTab(theme, canManagePayments),
                  _buildModulesTab(theme, canConfigure),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandingTab(FlutterFlowTheme theme, bool canEdit) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Logo y Banner
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              SizedBox(
                width: 240,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Logo de la tienda',
                        style: theme.bodyMedium
                            .override(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: canEdit && !_isUploadingLogo
                          ? () => _pickAndUploadImage(isBanner: false)
                          : null,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 110,
                        width: 240,
                        decoration: BoxDecoration(
                          color: theme.secondaryBackground,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: theme.alternate),
                        ),
                        child: _isUploadingLogo
                            ? const Center(child: CircularProgressIndicator())
                            : (_logoUrl != null && _logoUrl!.isNotEmpty)
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: BottekiaNetworkImage(
                                      imageUrl: _logoUrl,
                                      fit: BoxFit.contain,
                                      memCacheWidth: 300,
                                    ),
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.add_photo_alternate_outlined,
                                          color: theme.primary, size: 32),
                                      const SizedBox(height: 4),
                                      Text('Subir logo',
                                          style: theme.bodySmall),
                                    ],
                                  ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 340,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Banner de portada (recomendado 16:5)',
                        style: theme.bodyMedium
                            .override(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: canEdit && !_isUploadingBanner
                          ? () => _pickAndUploadImage(isBanner: true)
                          : null,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 110,
                        width: 340,
                        decoration: BoxDecoration(
                          color: theme.secondaryBackground,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: theme.alternate),
                        ),
                        child: _isUploadingBanner
                            ? const Center(child: CircularProgressIndicator())
                            : (_bannerUrl != null && _bannerUrl!.isNotEmpty)
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: BottekiaNetworkImage(
                                      imageUrl: _bannerUrl,
                                      fit: BoxFit.cover,
                                      memCacheWidth: 700,
                                    ),
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.panorama_outlined,
                                          color: theme.primary, size: 32),
                                      const SizedBox(height: 4),
                                      Text('Subir banner promocional',
                                          style: theme.bodySmall),
                                    ],
                                  ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Distribución de Página Principal
          Text(
            'Distribución de tu página principal',
            style: theme.titleMedium.override(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _buildLayoutOptionCard(
                theme,
                id: 'clasico',
                title: 'Catálogo Clásico',
                desc: 'Cuadrícula balanceada ideal para la mayoría de tiendas.',
                icon: Icons.grid_view_rounded,
                canEdit: canEdit,
              ),
              _buildLayoutOptionCard(
                theme,
                id: 'boutique',
                title: 'Boutique Visual',
                desc: 'Fotos grandes protagonistas (moda, belleza, regalos).',
                icon: Icons.view_quilt_rounded,
                canEdit: canEdit,
              ),
              _buildLayoutOptionCard(
                theme,
                id: 'express',
                title: 'Lista Express',
                desc: 'Lista rápida compacta para pedidos veloces y comida.',
                icon: Icons.view_list_rounded,
                canEdit: canEdit,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Paleta de colores
          Text(
            'Color de marca',
            style: theme.titleMedium.override(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: StoreThemeService.presets.map((preset) {
              final selected =
                  _primaryHex.toLowerCase() == preset.primaryHex.toLowerCase();
              return ChoiceChip(
                avatar: CircleAvatar(
                  backgroundColor: preset.primaryColor,
                  radius: 10,
                ),
                label: Text(preset.name),
                selected: selected,
                onSelected: canEdit
                    ? (_) {
                        setState(() {
                          _primaryHex = preset.primaryHex;
                          _secondaryHex = preset.secondaryHex;
                        });
                      }
                    : null,
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // Textos del banner & datos de contacto
          TextField(
            controller: _nameCtrl,
            enabled: canEdit,
            decoration: const InputDecoration(
              labelText: 'Nombre de la tienda *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bannerTitleCtrl,
            enabled: canEdit,
            decoration: const InputDecoration(
              labelText: 'Título de bienvenida en portada (opcional)',
              hintText: 'Ej: Nueva colección 2026 • Envíos a todo el país',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bannerSubtitleCtrl,
            enabled: canEdit,
            decoration: const InputDecoration(
              labelText: 'Subtítulo de portada (opcional)',
              hintText: 'Ej: Atención directa por WhatsApp y pagos en Bs o USD',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mostrar banner superior en la portada'),
            value: _mostrarBanner,
            onChanged:
                canEdit ? (v) => setState(() => _mostrarBanner = v) : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mostrar carrusel de categorías destacadas'),
            value: _mostrarCategorias,
            onChanged:
                canEdit ? (v) => setState(() => _mostrarCategorias = v) : null,
          ),
          const Divider(height: 28),
          Text(
            'Contacto de la tienda',
            style: theme.titleMedium.override(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneCtrl,
            enabled: canEdit,
            decoration: const InputDecoration(
              labelText: 'WhatsApp / Teléfono de ventas',
              hintText: 'Ej: +584141234567',
              prefixIcon: Icon(Icons.phone_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emailCtrl,
            enabled: canEdit,
            decoration: const InputDecoration(
              labelText: 'Correo de contacto',
              prefixIcon: Icon(Icons.email_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressCtrl,
            enabled: canEdit,
            decoration: const InputDecoration(
              labelText: 'Dirección física / Ciudad',
              prefixIcon: Icon(Icons.location_on_outlined),
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLayoutOptionCard(
    FlutterFlowTheme theme, {
    required String id,
    required String title,
    required String desc,
    required IconData icon,
    required bool canEdit,
  }) {
    final selected = _layoutPortada == id;
    return InkWell(
      onTap: canEdit ? () => setState(() => _layoutPortada = id) : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? theme.primary.withValues(alpha: 0.1)
              : theme.secondaryBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? theme.primary : theme.alternate,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon,
                    color: selected ? theme.primary : theme.secondaryText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded,
                      size: 18, color: theme.primary),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              desc,
              style: TextStyle(fontSize: 11, color: theme.secondaryText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentsTab(FlutterFlowTheme theme, bool canManage) {
    final canConfigStore =
        AppStateNotifier.instance.hasPermission('configurar_tienda');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1) Card Stitch: Tasa de cambio y doble moneda
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.secondaryBackground,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.alternate),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.currency_exchange_rounded,
                            size: 20, color: theme.platformPrimary),
                        const SizedBox(width: 8),
                        Text(
                          'Tasa de cambio y doble moneda',
                          style: theme.titleMedium
                              .override(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.successContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'BCV hoy: Bs. ${ExchangeRateService.formatRate(_liveBcvRate)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: theme.onSuccessContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 560;
                    final bcvCard = _buildRateOptionCard(
                      theme: theme,
                      selected: _tasaModo == 'bcv',
                      title: 'Tasa oficial BCV automática (Recomendada)',
                      subtitle:
                          'Se sincroniza automáticamente desde la API oficial a Bs. ${ExchangeRateService.formatRate(_liveBcvRate)} por dólar.',
                      onTap: canConfigStore
                          ? () => setState(() => _tasaModo = 'bcv')
                          : null,
                    );
                    final manualCard = _buildRateOptionCard(
                      theme: theme,
                      selected: _tasaModo == 'manual',
                      title: 'Tasa personalizada manual (Opcional)',
                      subtitle:
                          'Úsala solo si deseas fijar una tasa propia en tu tienda.',
                      onTap: canConfigStore
                          ? () => setState(() => _tasaModo = 'manual')
                          : null,
                    );
                    return wide
                        ? Row(
                            children: [
                              Expanded(child: bcvCard),
                              const SizedBox(width: 12),
                              Expanded(child: manualCard),
                            ],
                          )
                        : Column(
                            children: [
                              bcvCard,
                              const SizedBox(height: 10),
                              manualCard,
                            ],
                          );
                  },
                ),
                if (_tasaModo == 'manual') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tasaManualCtrl,
                    enabled: canConfigStore,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Tasa manual fija (Bs. por \$1 USD)',
                      hintText: 'Ej: 38.50',
                      prefixIcon: const Icon(Icons.edit_outlined, size: 18),
                      filled: true,
                      fillColor: theme.primaryBackground,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
                const Divider(height: 24),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Mostrar precios en USD y Bs. simultáneamente',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: Text(
                    'Tus clientes verán ambas monedas en catálogo, carrito y checkout.',
                    style: TextStyle(fontSize: 12, color: theme.secondaryText),
                  ),
                  value: _mostrarDobleMoneda,
                  activeColor: theme.platformPrimary,
                  onChanged: canConfigStore
                      ? (v) => setState(() => _mostrarDobleMoneda = v)
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2) Card Stitch: Reglas de Apartado configurables
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.secondaryBackground,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.alternate),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Reglas de Apartado',
                    style: theme.titleMedium
                        .override(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'Permite a tus clientes reservar productos con un abono inicial.',
                    style: TextStyle(fontSize: 12, color: theme.secondaryText),
                  ),
                  value: _permiteApartados,
                  activeColor: theme.platformPrimary,
                  onChanged: canConfigStore
                      ? (v) => setState(() => _permiteApartados = v)
                      : null,
                ),
                if (_permiteApartados) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _apartadoMinCtrl,
                          enabled: canConfigStore,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Reserva mínima (\$ USD / ud)',
                            hintText: '2.00',
                            filled: true,
                            fillColor: theme.primaryBackground,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _apartadoDaysCtrl,
                          enabled: canConfigStore,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Plazo máximo (días)',
                            hintText: '7',
                            filled: true,
                            fillColor: theme.primaryBackground,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: theme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Tus datos bancarios (cédula, banco, teléfono, Zelle o Binance) son 100% privados de tu tienda. Solo tú y tus administradores autorizados pueden editarlos.',
                    style: theme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Métodos configurados (${_paymentMethods.length})',
                style: theme.titleMedium.override(fontWeight: FontWeight.bold),
              ),
              if (canManage)
                ElevatedButton.icon(
                  onPressed: () => _openPaymentMethodModal(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Agregar método'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.platformPrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_paymentMethods.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: theme.alternate),
              ),
              child: Column(
                children: [
                  Icon(Icons.account_balance_wallet_outlined,
                      size: 40, color: theme.secondaryText),
                  const SizedBox(height: 8),
                  const Text(
                    'Aún no has configurado métodos de pago.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Agrega tu Pago Móvil, Transferencia, Zelle, Binance o PayPal para recibir pagos directos de tus clientes.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: theme.secondaryText),
                  ),
                ],
              ),
            )
          else
            ..._paymentMethods.map((m) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.secondaryBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: m.activo
                          ? theme.alternate
                          : Colors.grey.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        m.visiblePublicamente
                            ? Icons.payments_rounded
                            : Icons.visibility_off_outlined,
                        color: m.activo ? theme.primary : Colors.grey,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                Text(
                                  m.etiqueta,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15),
                                ),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    m.activo ? 'Activo' : 'Inactivo',
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                ),
                                if (!m.visiblePublicamente)
                                  const Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      'Privado (WhatsApp)',
                                      style: TextStyle(fontSize: 10),
                                    ),
                                  ),
                              ],
                            ),
                            if (m.titular != null)
                              Text('Titular: ${m.titular}',
                                  style: const TextStyle(fontSize: 12)),
                            if (m.banco != null)
                              Text('Banco: ${m.banco}',
                                  style: const TextStyle(fontSize: 12)),
                            if (m.cedulaRif != null)
                              Text('Cédula/RIF: ${m.cedulaRif}',
                                  style: const TextStyle(fontSize: 12)),
                            if (m.telefono != null)
                              Text('Teléfono: ${m.telefono}',
                                  style: const TextStyle(fontSize: 12)),
                            if (m.correoWallet != null)
                              Text('Correo/Wallet: ${m.correoWallet}',
                                  style: const TextStyle(fontSize: 12)),
                            if (m.numeroCuenta != null)
                              Text('Cuenta: ${m.numeroCuenta}',
                                  style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                      if (canManage) ...[
                        IconButton(
                          tooltip: 'Editar',
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () => _openPaymentMethodModal(existing: m),
                        ),
                        IconButton(
                          tooltip: 'Eliminar',
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 20, color: Colors.redAccent),
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Eliminar método de pago'),
                                content: Text(
                                    '¿Seguro que deseas eliminar "${m.etiqueta}"?'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: const Text('Cancelar'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: theme.error,
                                      foregroundColor: Colors.white,
                                    ),
                                    child: const Text('Eliminar'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              final ok = await StoreService.instance
                                  .deleteStorePaymentMethod(m.id, _store!.id);
                              if (ok) await _loadData();
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  Widget _buildRateOptionCard({
    required FlutterFlowTheme theme,
    required bool selected,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? theme.platformPrimary.withValues(alpha: 0.08)
              : theme.primaryBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? theme.platformPrimary : theme.alternate,
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: selected ? theme.platformPrimary : theme.secondaryText,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: theme.secondaryText),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModulesTab(FlutterFlowTheme theme, bool canEdit) {
    final isPro = _store!.isPro;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Módulos opcionales de venta',
            style: theme.titleMedium.override(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('Permitir compras como invitado'),
            subtitle: const Text(
                'Los compradores pueden hacer pedidos sin registrarse.'),
            value: _permiteInvitados,
            onChanged:
                canEdit ? (v) => setState(() => _permiteInvitados = v) : null,
          ),
          SwitchListTile(
            title: const Text('Activar módulo de Apartados'),
            subtitle: const Text(
                'Permite a los clientes reservar productos pagando un abono inicial.'),
            value: _permiteApartados,
            onChanged:
                canEdit ? (v) => setState(() => _permiteApartados = v) : null,
          ),
          SwitchListTile(
            title: const Text('Pedidos directos por WhatsApp'),
            subtitle: const Text(
                'Muestra el botón de enviar pedido estructurado al WhatsApp de tu tienda.'),
            value: _whatsappActivo,
            onChanged:
                canEdit ? (v) => setState(() => _whatsappActivo = v) : null,
          ),
          SwitchListTile(
            title: const Text('Sincronización con WooCommerce (Opcional)'),
            subtitle: const Text(
                'Activa botones y sincronización bidireccional si ya tienes una tienda WooCommerce.'),
            value: _wooHabilitado,
            onChanged:
                canEdit ? (v) => setState(() => _wooHabilitado = v) : null,
          ),
          SwitchListTile(
            title: Row(
              children: [
                const Flexible(child: Text('Integración con Shopify')),
                const SizedBox(width: 8),
                if (!isPro)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('PRO',
                        style: TextStyle(
                            color: Colors.purple,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
            subtitle: Text(
              isPro
                  ? 'Conecta tu catálogo de Shopify desde el módulo Integraciones.'
                  : 'Disponible al actualizar al Plan Pro.',
            ),
            value: isPro && _shopifyHabilitado,
            onChanged: (canEdit && isPro)
                ? (v) => setState(() => _shopifyHabilitado = v)
                : null,
          ),
          const Divider(height: 28),
          Text(
            'Opciones y reglas de envío',
            style: theme.titleMedium.override(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('Delivery local'),
            value: _deliveryLocal,
            onChanged:
                canEdit ? (v) => setState(() => _deliveryLocal = v) : null,
          ),
          SwitchListTile(
            title: const Text('Envíos nacionales (MRW, Zoom, Tealca, Domesa)'),
            value: _envioNacional,
            onChanged:
                canEdit ? (v) => setState(() => _envioNacional = v) : null,
          ),
          SwitchListTile(
            title: const Text('Retiro en tienda física'),
            value: _retiroTienda,
            onChanged:
                canEdit ? (v) => setState(() => _retiroTienda = v) : null,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _shippingNoteCtrl,
            enabled: canEdit,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Nota o política de envíos (visible al comprador)',
              hintText: 'Ej: Despachamos de lunes a viernes antes de las 3:00 PM.',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}
