import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:intl/intl.dart';

class AdminCustomDomainView extends StatefulWidget {
  const AdminCustomDomainView({super.key});

  @override
  State<AdminCustomDomainView> createState() => _AdminCustomDomainViewState();
}

class _AdminCustomDomainViewState extends State<AdminCustomDomainView> {
  bool _isLoading = true;
  StoreData? _store;
  late TextEditingController _domainController;
  late TextEditingController _buyDomainController;
  late TextEditingController _buyNotesController;
  bool _isSaving = false;
  bool _isSubmittingPurchase = false;

  List<DomainRequest> _storeRequests = [];
  List<DomainRequest> _superAdminQueue = [];

  @override
  void initState() {
    super.initState();
    _domainController = TextEditingController();
    _buyDomainController = TextEditingController();
    _buyNotesController = TextEditingController();
    _loadStoreData();
  }

  @override
  void dispose() {
    _domainController.dispose();
    _buyDomainController.dispose();
    _buyNotesController.dispose();
    super.dispose();
  }

  Future<void> _loadStoreData() async {
    setState(() => _isLoading = true);
    try {
      final store = await StoreService.instance.getMyStore();
      _store = store;
      if (store != null) {
        _domainController.text = store.dominioPersonalizado ?? '';
        _storeRequests = await StoreService.instance.getDomainRequests(store.id);
      }
      if (AppStateNotifier.instance.isSuperAdmin) {
        _superAdminQueue =
            await StoreService.instance.getAllDomainRequestsForSuperAdmin();
      }
    } catch (e) {
      debugPrint('Error cargando dominio de la tienda: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveOwnDomain() async {
    if (_store == null || _isSaving) return;

    if (!_store!.isPro && !AppStateNotifier.instance.isSuperAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              '🔒 Conectar un dominio propio es una función exclusiva del Plan Pro.'),
          backgroundColor: Colors.purple,
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    final rawDomain = _domainController.text.trim();
    if (rawDomain.isNotEmpty && !StoreService.isValidDomainName(rawDomain)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Ingresa un dominio válido (ej: mitienda.com o www.mitienda.com).'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final success = await StoreService.instance.updateCustomDomain(
        _store!.id,
        rawDomain.isNotEmpty ? rawDomain : null,
        status: rawDomain.isNotEmpty ? 'pendiente' : 'sin_configurar',
      );

      if (success && rawDomain.isNotEmpty) {
        // Registrar la solicitud para activar SSL automático en Cloudflare for SaaS
        await StoreService.instance.submitDomainRequest(
          storeId: _store!.id,
          domain: rawDomain,
          modalidad: 'conectar_propio',
          notasUsuario: 'Dominio propio conectado por el comerciante (CNAME → tiendas.bottekia.com).',
        );
      }

      if (success) {
        await _loadStoreData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(rawDomain.isNotEmpty
                  ? '✅ Dominio "$rawDomain" registrado. Configura el CNAME abajo y nuestro equipo activará el SSL automáticamente.'
                  : 'Dominio personalizado desvinculado.'),
              backgroundColor: const Color(0xFF16A34A),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Error al guardar dominio: ${e.toString().replaceAll('Exception:', '').trim()}'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _submitAssistedPurchaseRequest() async {
    if (_store == null || _isSubmittingPurchase) return;

    if (!_store!.isPro && !AppStateNotifier.instance.isSuperAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              '🔒 La solicitud de registro de dominio está disponible en el Plan Pro.'),
          backgroundColor: Colors.purple,
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    final domain = _buyDomainController.text.trim();
    if (!StoreService.isValidDomainName(domain)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Escribe el dominio que deseas registrar (ej: mimarca.com o mitienda.net).'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmittingPurchase = true);
    try {
      await StoreService.instance.submitDomainRequest(
        storeId: _store!.id,
        domain: domain,
        modalidad: 'comprar_asistido',
        notasUsuario: _buyNotesController.text.trim(),
      );
      _buyDomainController.clear();
      _buyNotesController.clear();
      await _loadStoreData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '✅ Solicitud enviada para "$domain". El equipo de Bottekia verificará el precio real del registrador y te cotizará pronto.'),
            backgroundColor: const Color(0xFF16A34A),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Error al enviar solicitud: ${e.toString().replaceAll('Exception:', '').trim()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmittingPurchase = false);
    }
  }

  Future<void> _openSuperAdminManageDialog(DomainRequest req) async {
    String estado = req.estado;
    final priceCtrl = TextEditingController(
      text: req.precioCotizadoUsd != null
          ? req.precioCotizadoUsd!.toStringAsFixed(2)
          : '',
    );
    final notesCtrl = TextEditingController(text: req.notasAdmin ?? '');
    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (context, setModalState) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              'Gestionar ${req.dominioSolicitado}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (req.nombreTienda != null)
                      Text('Tienda: ${req.nombreTienda} (${req.slugTienda ?? ''})',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (req.notasUsuario != null && req.notasUsuario!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('Nota del cliente: ${req.notasUsuario}',
                            style: const TextStyle(fontSize: 12)),
                      ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: estado,
                      decoration: const InputDecoration(
                        labelText: 'Estado de la solicitud',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'pendiente_cotizacion',
                            child: Text('Pendiente cotización')),
                        DropdownMenuItem(
                            value: 'cotizado', child: Text('Cotizado')),
                        DropdownMenuItem(
                            value: 'pagado', child: Text('Pagado')),
                        DropdownMenuItem(
                            value: 'en_configuracion',
                            child: Text('En configuración DNS/SSL')),
                        DropdownMenuItem(
                            value: 'activo',
                            child: Text('Activo (publicado)')),
                        DropdownMenuItem(
                            value: 'rechazado', child: Text('Rechazado')),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => estado = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Precio cotizado (USD, opcional)',
                        prefixText: '\$ ',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Notas para el comerciante',
                        border: OutlineInputBorder(),
                      ),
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
                        setModalState(() => saving = true);
                        final parsedPrice = double.tryParse(
                            priceCtrl.text.trim().replaceAll(',', '.'));
                        final ok = await StoreService.instance
                            .updateDomainRequestStatus(
                          requestId: req.id,
                          storeId: req.tiendaId,
                          domain: req.dominioSolicitado,
                          estado: estado,
                          precioCotizadoUsd: parsedPrice,
                          notasAdmin: notesCtrl.text,
                        );
                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                        if (ok) {
                          await _loadStoreData();
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text('Solicitud actualizada.'),
                                backgroundColor: Color(0xFF16A34A),
                              ),
                            );
                          }
                        }
                      },
                child: const Text('Guardar'),
              ),
            ],
          ),
        ),
      );
    } finally {
      priceCtrl.dispose();
      notesCtrl.dispose();
    }
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('📋 $label copiado al portapapeles'),
          duration: const Duration(seconds: 2)),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'activo':
      case 'conectado':
        return Colors.green;
      case 'cotizado':
      case 'pagado':
        return Colors.blue;
      case 'en_configuracion':
      case 'pendiente_cotizacion':
        return Colors.orange;
      case 'rechazado':
      case 'cancelado':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pendiente_cotizacion':
        return 'Pendiente cotización';
      case 'cotizado':
        return 'Cotizado';
      case 'pagado':
        return 'Pagado';
      case 'en_configuracion':
        return 'En configuración';
      case 'activo':
        return 'Activo';
      case 'rechazado':
        return 'Rechazado';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final primaryColor = StoreThemeService.instance.primaryColor;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_store == null) {
      return const Center(
          child: Text('No se encontró información de la tienda.'));
    }

    final isPro = _store!.isPro;
    final isSuperAdmin = AppStateNotifier.instance.isSuperAdmin;
    final hasDomain = _store!.dominioPersonalizado != null &&
        _store!.dominioPersonalizado!.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dominio Personalizado',
                      style: theme.headlineMedium.override(
                          fontFamily: 'Inter', fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Conecta tu dominio propio sin contratar hosting adicional (estilo Shopify)',
                      style: theme.bodySmall
                          .override(color: theme.secondaryText),
                    ),
                  ],
                ),
                if (!isPro)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.purple),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 16, color: Colors.purple),
                        SizedBox(width: 6),
                        Text('FUNCIÓN PRO',
                            style: TextStyle(
                                color: Colors.purple,
                                fontWeight: FontWeight.bold,
                                fontSize: 11)),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),

            // Enlace gratuito permanente
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.alternate),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Enlace Gratuito Permanente',
                      style: theme.bodySmall
                          .override(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.link_rounded,
                          color: Colors.grey, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'bottekia.com/t/${_store!.slug}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _copyToClipboard(
                          StoreService.buildPublicStoreUrl(_store!.slug),
                          'Enlace',
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copiar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // MODALIDAD A: Ya tengo mi dominio
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: hasDomain
                        ? Colors.green.withValues(alpha: 0.4)
                        : theme.alternate),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Opción 1: Ya tengo mi propio dominio',
                          style: theme.titleMedium
                              .override(fontWeight: FontWeight.bold)),
                      if (hasDomain)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: _statusColor(_store!.estadoDominio)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _store!.estadoDominio.toUpperCase(),
                            style: TextStyle(
                              color: _statusColor(_store!.estadoDominio),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'No necesitas pagar hosting aparte. Solo compra tu dominio donde prefieras (Namecheap, GoDaddy, Cloudflare) y apunta el registro CNAME a Bottekia.',
                    style: theme.bodySmall
                        .override(color: theme.secondaryText, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _domainController,
                    decoration: InputDecoration(
                      labelText: 'Tu dominio o subdominio',
                      hintText: 'ej: www.mitienda.com o tienda.mimarca.com',
                      prefixIcon: const Icon(Icons.language_rounded, size: 20),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      filled: true,
                      fillColor: theme.primaryBackground,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveOwnDomain,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.save_rounded, size: 18),
                    label: Text(
                        _isSaving ? 'Guardando...' : 'Vincular Mi Dominio'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // MODALIDAD B: Solicitar compra asistida de dominio
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.purple.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.support_agent_rounded,
                          color: Colors.purple),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Opción 2: Solicitar compra de dominio asistida (Servicio Extra)',
                          style: theme.titleMedium
                              .override(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '¿No tienes dominio todavía? Dinos el nombre que deseas: revisaremos su disponibilidad y costo real anual y te enviaremos la cotización para registrarlo y configurarlo por ti.',
                    style: theme.bodySmall
                        .override(color: theme.secondaryText, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _buyDomainController,
                    decoration: InputDecoration(
                      labelText: 'Dominio deseado',
                      hintText: 'ej: botikadelsol.com',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      filled: true,
                      fillColor: theme.primaryBackground,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _buyNotesController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'WhatsApp o comentario (opcional)',
                      hintText:
                          'Ej: Si .com no está libre, también me sirve .store',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      filled: true,
                      fillColor: theme.primaryBackground,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: _isSubmittingPurchase
                        ? null
                        : _submitAssistedPurchaseRequest,
                    icon: _isSubmittingPurchase
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(_isSubmittingPurchase
                        ? 'Enviando...'
                        : 'Solicitar cotización de dominio'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.purple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Historial de solicitudes de esta tienda
            if (_storeRequests.isNotEmpty) ...[
              Text('Mis solicitudes de dominio',
                  style: theme.titleLarge.override(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              ..._storeRequests.map((req) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.secondaryBackground,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.alternate),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                req.dominioSolicitado,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _statusColor(req.estado)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _statusLabel(req.estado),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _statusColor(req.estado),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${req.modalidad == 'comprar_asistido' ? 'Compra asistida' : 'Dominio propio'}${req.precioCotizadoUsd != null ? ' • Cotización: \$${req.precioCotizadoUsd!.toStringAsFixed(2)}' : ''}${req.createdAt != null ? ' • ${DateFormat('dd/MM/yyyy').format(req.createdAt!.toLocal())}' : ''}',
                          style: TextStyle(
                              fontSize: 12, color: theme.secondaryText),
                        ),
                        if (req.notasAdmin != null &&
                            req.notasAdmin!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Respuesta Bottekia: ${req.notasAdmin}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: theme.primary,
                                  fontWeight: FontWeight.w500),
                            ),
                          ),
                      ],
                    ),
                  )),
              const SizedBox(height: 20),
            ],

            // Cola Super Admin (visible únicamente a super_admin de Bottekia)
            if (isSuperAdmin && _superAdminQueue.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.amber.shade700),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '👑 Cola Global de Dominios (Super Admin — ${_superAdminQueue.length})',
                      style: theme.titleMedium
                          .override(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    ..._superAdminQueue.map((req) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${req.dominioSolicitado} — ${req.nombreTienda ?? 'Tienda'}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${_statusLabel(req.estado)} • ${req.modalidad}${req.precioCotizadoUsd != null ? ' • \$${req.precioCotizadoUsd!.toStringAsFixed(2)}' : ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: OutlinedButton(
                            onPressed: () => _openSuperAdminManageDialog(req),
                            child: const Text('Gestionar'),
                          ),
                        )),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Instrucciones DNS
            Text('Instrucciones de Configuración DNS',
                style: theme.titleLarge.override(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              'Ingresa al panel DNS de tu proveedor de dominio (GoDaddy, Namecheap, Cloudflare, etc.) y añade estos registros:',
              style: theme.bodySmall.override(color: theme.secondaryText),
            ),
            const SizedBox(height: 16),

            _buildDnsRecordCard(
              theme: theme,
              type: 'CNAME',
              host: 'www',
              target: 'tiendas.bottekia.com',
              purpose:
                  'Apunta www.mitienda.com a Bottekia (Cloudflare for SaaS con HTTPS automático)',
            ),
            const SizedBox(height: 12),
            _buildDnsRecordCard(
              theme: theme,
              type: 'CNAME (o ALIAS)',
              host: '@',
              target: 'tiendas.bottekia.com',
              purpose:
                  'Apunta el dominio raíz (mitienda.com) sin contratar hosting adicional',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDnsRecordCard({
    required FlutterFlowTheme theme,
    required String type,
    required String host,
    required String target,
    required String purpose,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.alternate),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(type,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue,
                        fontSize: 12)),
              ),
              const SizedBox(width: 10),
              Text('Host / Nombre: ', style: theme.bodySmall),
              Text(host, style: const TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.copy_rounded, size: 16),
                onPressed: () => _copyToClipboard(target, 'Destino $type'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Valor / Destino: ', style: theme.bodySmall),
              Expanded(
                child: SelectableText(
                  target,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(purpose,
              style: theme.bodySmall
                  .override(color: theme.secondaryText, fontSize: 11)),
        ],
      ),
    );
  }
}
