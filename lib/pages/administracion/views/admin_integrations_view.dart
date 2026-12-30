import 'package:flutter/material.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/integration_service.dart';
import 'package:baul_pandora/services/woocommerce_sync_service.dart';

class AdminIntegrationsView extends StatefulWidget {
  const AdminIntegrationsView({super.key});

  @override
  State<AdminIntegrationsView> createState() => _AdminIntegrationsViewState();
}

class _AdminIntegrationsViewState extends State<AdminIntegrationsView> {
  bool _isLoading = true;
  bool _isSavingWoo = false;
  bool _isSavingShopify = false;
  bool _isSyncing = false;
  StoreData? _store;

  // WooCommerce controllers
  final _wooUrlController = TextEditingController();
  final _wooKeyController = TextEditingController();
  final _wooSecretController = TextEditingController();
  bool _wooActive = false;

  // Shopify controllers (Plan Pro)
  final _shopifyDomainController = TextEditingController();
  final _shopifyTokenController = TextEditingController();
  bool _shopifyActive = false;

  @override
  void initState() {
    super.initState();
    _loadIntegrationsData();
  }

  @override
  void dispose() {
    _wooUrlController.dispose();
    _wooKeyController.dispose();
    _wooSecretController.dispose();
    _shopifyDomainController.dispose();
    _shopifyTokenController.dispose();
    super.dispose();
  }

  Future<void> _loadIntegrationsData() async {
    setState(() => _isLoading = true);
    try {
      final store = await StoreService.instance.getMyStore();
      _store = store;

      if (store != null) {
        final integrations =
            await IntegrationService.instance.getStoreIntegrations(store.id);

        final wooInt = integrations.firstWhere(
          (i) => i.tipo == 'woocommerce',
          orElse: () => StoreIntegration(
            id: '',
            tiendaId: store.id,
            tipo: 'woocommerce',
            activa: false,
            credenciales: {},
          ),
        );

        _wooActive = wooInt.activa;
        _wooUrlController.text = wooInt.credenciales['url']?.toString() ?? '';
        _wooKeyController.text =
            wooInt.credenciales['consumer_key']?.toString() ?? '';
        _wooSecretController.text =
            wooInt.credenciales['consumer_secret']?.toString() ?? '';

        final shopifyInt = integrations.firstWhere(
          (i) => i.tipo == 'shopify',
          orElse: () => StoreIntegration(
            id: '',
            tiendaId: store.id,
            tipo: 'shopify',
            activa: false,
            credenciales: {},
          ),
        );

        _shopifyActive = shopifyInt.activa;
        _shopifyDomainController.text =
            shopifyInt.credenciales['shop_domain']?.toString() ?? '';
        _shopifyTokenController.text =
            shopifyInt.credenciales['admin_access_token']?.toString() ?? '';
      }
    } catch (e) {
      debugPrint('Error cargando integraciones: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveWooCredentials() async {
    if (_store == null) return;
    setState(() => _isSavingWoo = true);

    try {
      final success =
          await IntegrationService.instance.saveWooCommerceIntegration(
        tiendaId: _store!.id,
        wooUrl: _wooUrlController.text,
        consumerKey: _wooKeyController.text,
        consumerSecret: _wooSecretController.text,
        activa: _wooActive,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success
                ? 'Configuración de WooCommerce guardada con éxito'
                : 'Error guardando credenciales'),
            backgroundColor: success ? const Color(0xFF16A34A) : Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingWoo = false);
    }
  }

  Future<void> _saveShopifyCredentials() async {
    if (_store == null) return;
    if (!_store!.isPro && !AppStateNotifier.instance.isSuperAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              '🔒 La integración con Shopify es una función exclusiva del Plan Pro.'),
          backgroundColor: Colors.purple,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final domain = _shopifyDomainController.text.trim();
    if (_shopifyActive && domain.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Ingresa tu dominio de Shopify (ej: mi-tienda.myshopify.com).'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSavingShopify = true);
    try {
      final success = await IntegrationService.instance.saveShopifyIntegration(
        tiendaId: _store!.id,
        shopDomain: domain,
        adminAccessToken: _shopifyTokenController.text,
        activa: _shopifyActive,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success
                ? 'Configuración de Shopify guardada con éxito'
                : 'Error guardando credenciales de Shopify'),
            backgroundColor: success ? const Color(0xFF16A34A) : Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingShopify = false);
    }
  }

  Future<void> _triggerWooSync() async {
    setState(() => _isSyncing = true);
    try {
      final result = await WooCommerceSyncService().syncAllProducts();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor:
                result.success ? const Color(0xFF16A34A) : Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error al sincronizar: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_store == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.warning_amber_rounded,
                size: 64, color: Colors.amber),
            const SizedBox(height: 16),
            const Text(
                'Debes registrar una tienda para acceder a las extensiones'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.pushNamed('storeRegister'),
              child: const Text('Registrar Tienda'),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Módulos & Extensiones',
                          style: theme.headlineMedium.override(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                          'Activa solo las plataformas externas que necesites para tu negocio',
                          style: theme.bodyMedium),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _loadIntegrationsData,
                  tooltip: 'Actualizar estado',
                ),
              ],
            ),
            const SizedBox(height: 28),

            // Tarjeta de Extensión: WooCommerce (Opcional)
            _buildWooCommerceCard(theme),
            const SizedBox(height: 24),

            // Tarjeta de Extensión: Shopify (Plan Pro)
            _buildShopifyCard(theme),
            const SizedBox(height: 16),

            // Tarjeta de Extensión: MercadoLibre (Próximamente)
            _buildComingSoonCard(
              theme,
              'MercadoLibre',
              'Publicación directa en el marketplace de MercadoLibre',
              Icons.store_rounded,
              Colors.amber.shade800,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWooCommerceCard(FlutterFlowTheme theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: _wooActive ? theme.primary : theme.alternate,
            width: _wooActive ? 2 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.purple.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.sync_alt_rounded,
                      color: Colors.purple, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('WooCommerce Sync (Opcional)',
                              style: theme.titleLarge.override(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.bold)),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _wooActive
                                  ? Colors.green.withValues(alpha: 0.15)
                                  : theme.alternate,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _wooActive ? 'ACTIVO' : 'INACTIVO',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: _wooActive
                                    ? Colors.green
                                    : theme.secondaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                          'Sincroniza inventario, precios y productos de tu sitio WooCommerce.',
                          style: theme.bodySmall),
                    ],
                  ),
                ),
                Switch(
                  value: _wooActive,
                  activeThumbColor: theme.primary,
                  onChanged: (val) => setState(() => _wooActive = val),
                ),
              ],
            ),
            const Divider(height: 32),
            Text('Credenciales API de tu WooCommerce',
                style: theme.bodyMedium.override(fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextField(
              controller: _wooUrlController,
              decoration: InputDecoration(
                labelText: 'URL de tu Tienda WooCommerce',
                hintText: 'https://mi-tienda-woo.com',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                prefixIcon: const Icon(Icons.language_rounded),
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final keyField = TextField(
                  controller: _wooKeyController,
                  decoration: InputDecoration(
                    labelText: 'Consumer Key (ck_...)',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    prefixIcon: const Icon(Icons.key_rounded),
                  ),
                );
                final secretField = TextField(
                  controller: _wooSecretController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Consumer Secret (cs_...)',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                  ),
                );
                if (constraints.maxWidth > 600) {
                  return Row(
                    children: [
                      Expanded(child: keyField),
                      const SizedBox(width: 12),
                      Expanded(child: secretField),
                    ],
                  );
                }
                return Column(
                  children: [
                    keyField,
                    const SizedBox(height: 12),
                    secretField,
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: _isSavingWoo ? null : _saveWooCredentials,
                  icon: _isSavingWoo
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.save_rounded),
                  label: const Text('Guardar WooCommerce'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                if (_wooActive)
                  OutlinedButton.icon(
                    onPressed: _isSyncing ? null : _triggerWooSync,
                    icon: _isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync_rounded),
                    label: Text(
                        _isSyncing ? 'Sincronizando...' : 'Sincronizar Ahora'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShopifyCard(FlutterFlowTheme theme) {
    final isPro = _store!.isPro || AppStateNotifier.instance.isSuperAdmin;
    return Container(
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _shopifyActive ? Colors.green : theme.alternate,
          width: _shopifyActive ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.shopping_bag_outlined,
                      color: Colors.green, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('Shopify Integration',
                              style: theme.titleLarge.override(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.bold)),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.purple.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'PLAN PRO',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.purple,
                              ),
                            ),
                          ),
                          if (_shopifyActive)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'ACTIVO',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Conecta tu tienda Shopify (.myshopify.com) mediante Admin API Token.',
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isPro && _shopifyActive,
                  activeThumbColor: Colors.green,
                  onChanged: isPro
                      ? (val) => setState(() => _shopifyActive = val)
                      : null,
                ),
              ],
            ),
            const Divider(height: 28),
            TextField(
              controller: _shopifyDomainController,
              enabled: isPro,
              decoration: InputDecoration(
                labelText: 'Dominio Shopify (.myshopify.com)',
                hintText: 'mi-tienda.myshopify.com',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                prefixIcon: const Icon(Icons.storefront_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _shopifyTokenController,
              enabled: isPro,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Admin API Access Token (shpat_...)',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                prefixIcon: const Icon(Icons.vpn_key_outlined),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isSavingShopify ? null : _saveShopifyCredentials,
              icon: _isSavingShopify
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : Icon(isPro ? Icons.save_rounded : Icons.lock_outline_rounded),
              label: Text(isPro
                  ? 'Guardar Shopify'
                  : 'Disponible en Plan Pro'),
              style: ElevatedButton.styleFrom(
                backgroundColor: isPro ? Colors.green.shade700 : Colors.purple,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComingSoonCard(FlutterFlowTheme theme, String title,
      String subtitle, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.alternate),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style:
                        theme.bodyMedium.override(fontWeight: FontWeight.bold)),
                Text(subtitle, style: theme.bodySmall),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
                color: theme.alternate,
                borderRadius: BorderRadius.circular(12)),
            child: Text('PRÓXIMAMENTE',
                style: theme.bodySmall
                    .override(fontSize: 10, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
