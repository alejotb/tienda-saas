import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/administracion/components/admin_shell.dart';
import 'package:baul_pandora/services/isar_service.dart';
import 'package:baul_pandora/services/local_inventory_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/services/woocommerce_sync_service.dart';
import 'package:flutter/material.dart';
import 'administracion_model.dart';

export 'administracion_model.dart';

class AdministracionWidget extends StatefulWidget {
  const AdministracionWidget({super.key});

  static String routeName = 'administracion';
  static String routePath = '/administracion';

  @override
  State<AdministracionWidget> createState() => _AdministracionWidgetState();
}

class _AdministracionWidgetState extends State<AdministracionWidget> {
  late AdministracionModel _model;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => AdministracionModel());
    _initAdminDatabase();
  }

  Future<void> _initAdminDatabase() async {
    try {
      await IsarService.instance.init();
      debugPrint('Isar inicializado. Iniciando sincronización de inventario...');
      await LocalInventoryService.instance.syncProductsFromCloud();
    } catch (e) {
      debugPrint('Error inicializando DB de Admin: $e');
    }
  }

  @override
  void dispose() {
    IsarService.instance.close();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wooEnabled =
        StoreThemeService.instance.currentStore?.wooHabilitado == true;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: AdminShell(
        initialSection: AdminSection.resumen,
        floatingActionButton: wooEnabled
            ? FloatingActionButton(
                tooltip: 'Sincronizar WooCommerce',
                onPressed: () async {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          '⏳ Sincronizando catálogo en la base de datos...'),
                      duration: Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );

                  final result =
                      await WooCommerceSyncService().syncAllProducts();

                  if (context.mounted) {
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(result.message),
                        backgroundColor: result.success
                            ? const Color(0xFF16A34A)
                            : Colors.red,
                        duration: const Duration(seconds: 4),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }

                  safeSetState(() {});
                },
                backgroundColor: FlutterFlowTheme.of(context).primary,
                elevation: 4.0,
                child: const Icon(
                  Icons.sync,
                  color: Colors.white,
                  size: 26.0,
                ),
              )
            : null,
      ),
    );
  }
}
