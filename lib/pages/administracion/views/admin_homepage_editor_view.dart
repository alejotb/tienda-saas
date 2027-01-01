import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

/// Editor Visual de Portada Reordenable (disponible para TODAS las tiendas: Gratis y Pro).
/// Permite arrastrar y soltar (o mover con flechas ↑/↓) los 8 bloques de la tienda,
/// encender/apagar visibilidad, aplicar 3 plantillas rápidas, editar textos clave y ver
/// una vista previa en vivo Móvil/Escritorio. El banner Bottekia aparece bloqueado solo en Plan Gratis.
class AdminHomepageEditorView extends StatefulWidget {
  const AdminHomepageEditorView({
    super.key,
    this.onRequestUpgradePro,
  });

  final VoidCallback? onRequestUpgradePro;

  @override
  State<AdminHomepageEditorView> createState() => _AdminHomepageEditorViewState();
}

class _AdminHomepageEditorViewState extends State<AdminHomepageEditorView> {
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isDirty = false;
  bool _previewMobile = true;
  String? _expandedBlockId;

  StoreData? _store;
  List<StorefrontSectionConfig> _sections = List.from(kDefaultStorefrontSections);
  String _layoutPortada = 'clasico';

  final _announcementCtrl = TextEditingController();
  final _heroTitleCtrl = TextEditingController();
  final _heroSubtitleCtrl = TextEditingController();
  final _heroCtaCtrl = TextEditingController();
  final _hoursCtrl = TextEditingController();
  final _freeShipMinCtrl = TextEditingController();

  static const Map<String, ({String title, String desc, IconData icon})> _blockMeta = {
    'barra_anuncio': (
      title: 'Barra de Anuncio Superior',
      desc: 'Cinta superior destacada para promociones o envío gratis',
      icon: Icons.campaign_outlined,
    ),
    'hero_banner': (
      title: 'Banner Principal (Hero)',
      desc: 'Portada visual con imagen, titular, subtítulo y botón CTA',
      icon: Icons.panorama_outlined,
    ),
    'buscador': (
      title: 'Buscador Inteligente (QR + IA)',
      desc: 'Barra de búsqueda con escáner QR, foto IA y pill de tasa BCV',
      icon: Icons.search_rounded,
    ),
    'categorias': (
      title: 'Explorar Categorías',
      desc: 'Accesos rápidos horizontales a las colecciones de tu tienda',
      icon: Icons.category_outlined,
    ),
    'destacados': (
      title: 'Carrusel "Lo más nuevo"',
      desc: 'Franja horizontal con hasta 8 artículos recién publicados',
      icon: Icons.auto_awesome_outlined,
    ),
    'catalogo': (
      title: 'Catálogo Principal (Obligatorio)',
      desc: 'Grilla o lista paginada de tus productos con filtros y orden',
      icon: Icons.grid_view_rounded,
    ),
    'beneficios': (
      title: 'Tira de Confianza (Envíos y Pagos)',
      desc: 'Badges automáticos según tus reglas de envío, pagos y apartados',
      icon: Icons.verified_user_outlined,
    ),
    'contacto': (
      title: 'Tarjeta de Contacto y WhatsApp',
      desc: 'Dirección, horario de atención y botón directo de WhatsApp',
      icon: Icons.chat_outlined,
    ),
  };

  @override
  void initState() {
    super.initState();
    _loadStore();
  }

  @override
  void dispose() {
    _announcementCtrl.dispose();
    _heroTitleCtrl.dispose();
    _heroSubtitleCtrl.dispose();
    _heroCtaCtrl.dispose();
    _hoursCtrl.dispose();
    _freeShipMinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStore() async {
    setState(() => _isLoading = true);
    try {
      final store = await StoreService.instance.getMyStore();
      if (!mounted) return;
      _store = store;
      if (store != null) {
        _sections = List<StorefrontSectionConfig>.from(store.seccionesPortada);
        _layoutPortada = store.layoutPortada;
        _announcementCtrl.text = store.textoBarraAnuncio;
        _heroTitleCtrl.text = store.tituloBanner;
        _heroSubtitleCtrl.text = store.subtituloBanner;
        _heroCtaCtrl.text = store.ctaHeroTexto;
        _hoursCtrl.text = store.horarioAtencion;
        _freeShipMinCtrl.text = store.envioGratisMinimo > 0
            ? store.envioGratisMinimo.toStringAsFixed(0)
            : '';
      }
    } catch (e) {
      debugPrint('Error cargando editor de portada: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyPreset(String presetId, String layout) {
    setState(() {
      _sections = storefrontPresetSections(presetId);
      _layoutPortada = layout;
      _isDirty = true;
    });
  }

  void _moveBlock(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      if (newIndex < 0 || newIndex >= _sections.length) return;
      final item = _sections.removeAt(oldIndex);
      _sections.insert(newIndex, item);
      _isDirty = true;
    });
  }

  Future<void> _saveHomepage() async {
    if (_store == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final heroVisible =
          _sections.firstWhere((s) => s.id == 'hero_banner').visible;
      final catsVisible =
          _sections.firstWhere((s) => s.id == 'categorias').visible;

      final mergedAppearance = Map<String, dynamic>.from(_store!.configApariencia)
        ..addAll({
          'layout_portada': _layoutPortada,
          'mostrar_banner': heroVisible,
          'mostrar_categorias': catsVisible,
          'texto_barra_anuncio': _announcementCtrl.text.trim(),
          'titulo_banner': _heroTitleCtrl.text.trim(),
          'subtitulo_banner': _heroSubtitleCtrl.text.trim(),
          'cta_hero_texto': _heroCtaCtrl.text.trim(),
          'horario_atencion': _hoursCtrl.text.trim(),
          'secciones_portada': _sections.map((s) => s.toMap()).toList(),
        });

      final freeShipVal =
          double.tryParse(_freeShipMinCtrl.text.trim().replaceAll(',', '.')) ??
              0.0;
      final mergedShipping = Map<String, dynamic>.from(_store!.reglasEnvio)
        ..['envio_gratis_minimo'] = freeShipVal > 0 ? freeShipVal : 0.0;

      final updated = await StoreService.instance.updateStoreSettings(
        storeId: _store!.id,
        configApariencia: mergedAppearance,
        reglasEnvio: mergedShipping,
      );

      if (updated != null && mounted) {
        setState(() {
          _store = updated;
          _isDirty = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
                'Portada guardada. El nuevo orden ya está activo en tu tienda.'),
            backgroundColor: FlutterFlowTheme.of(context).success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error guardando portada: $e'),
            backgroundColor: FlutterFlowTheme.of(context).error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final canEdit = AppStateNotifier.instance.hasPermission('configurar_tienda');

    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }
    if (_store == null) {
      return const Center(child: Text('No hay una tienda activa seleccionada.'));
    }

    final isDesktop = MediaQuery.sizeOf(context).width >= 1040;
    final activeCount = _sections.where((s) => s.visible).length;

    return Column(
      children: [
        // Encabezado + Botón Guardar
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Editor de Portada',
                        style: GoogleFonts.interTight(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: theme.primaryText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: theme.storeContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$activeCount de ${_sections.length} bloques activos',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: theme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Arrastra o usa las flechas para ordenar cómo ven tus clientes la página principal.',
                    style: GoogleFonts.inter(
                        fontSize: 13, color: theme.secondaryText),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isDesktop)
                    OutlinedButton.icon(
                      onPressed: () => _showMobilePreviewModal(theme),
                      icon: const Icon(Icons.visibility_outlined, size: 16),
                      label: const Text('Vista previa'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.primaryText,
                        side: BorderSide(color: theme.alternate),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  if (!isDesktop) const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: (canEdit && !_isSaving) ? _saveHomepage : null,
                    icon: _isSaving
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.onPrimary,
                            ),
                          )
                        : const Icon(Icons.save_outlined, size: 17),
                    label: Text(_isSaving
                        ? 'Guardando...'
                        : (_isDirty ? 'Guardar cambios*' : 'Guardar portada')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.platformPrimary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Divider(height: 1, color: theme.alternate),

        // Cuerpo principal: Split Desktop (Editor + Preview) o Stack Móvil
        Expanded(
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: _buildEditorColumn(theme, canEdit),
                    ),
                    VerticalDivider(width: 1, color: theme.alternate),
                    Expanded(
                      flex: 5,
                      child: _buildLivePreviewPanel(theme),
                    ),
                  ],
                )
              : _buildEditorColumn(theme, canEdit),
        ),
      ],
    );
  }

  Widget _buildEditorColumn(FlutterFlowTheme theme, bool canEdit) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Plantillas rápidas de 1 clic
          Text(
            'Plantillas rápidas',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: theme.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildPresetChip(
                theme,
                label: 'Boutique Visual',
                icon: Icons.auto_awesome_mosaic_outlined,
                onTap: canEdit ? () => _applyPreset('boutique', 'boutique') : null,
              ),
              _buildPresetChip(
                theme,
                label: 'Catálogo Express',
                icon: Icons.bolt_rounded,
                onTap: canEdit ? () => _applyPreset('express', 'express') : null,
              ),
              _buildPresetChip(
                theme,
                label: 'Minimalista',
                icon: Icons.crop_square_rounded,
                onTap:
                    canEdit ? () => _applyPreset('minimalista', 'clasico') : null,
              ),
              _buildPresetChip(
                theme,
                label: 'Restablecer',
                icon: Icons.restart_alt_rounded,
                onTap: canEdit ? () => _applyPreset('default', 'clasico') : null,
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Densidad del Catálogo
          Text(
            'Estilo predeterminado del catálogo',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: theme.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildLayoutOption(theme, 'clasico', 'Catálogo Clásico', canEdit),
              _buildLayoutOption(theme, 'boutique', 'Boutique Visual', canEdit),
              _buildLayoutOption(theme, 'express', 'Lista Express', canEdit),
            ],
          ),
          const SizedBox(height: 20),

          Text(
            'Orden y visibilidad de bloques',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: theme.primaryText,
            ),
          ),
          const SizedBox(height: 8),

          // Lista reordenable
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _sections.length,
            onReorder: canEdit ? _moveBlock : (_, __) {},
            itemBuilder: (context, index) {
              final section = _sections[index];
              final meta = _blockMeta[section.id] ??
                  (
                    title: section.id,
                    desc: '',
                    icon: Icons.widgets_outlined,
                  );
              final isExpanded = _expandedBlockId == section.id;

              return Container(
                key: ValueKey(section.id),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: theme.secondaryBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isExpanded ? theme.platformPrimary : theme.alternate,
                  ),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      child: Row(
                        children: [
                          if (canEdit)
                            ReorderableDragStartListener(
                              index: index,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(Icons.drag_indicator_rounded,
                                    color: theme.secondaryText, size: 20),
                              ),
                            ),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: section.visible
                                  ? theme.storeContainer
                                  : theme.primaryBackground,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              meta.icon,
                              size: 18,
                              color: section.visible
                                  ? theme.primary
                                  : theme.secondaryText,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  meta.title,
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: section.visible
                                        ? theme.primaryText
                                        : theme.secondaryText,
                                  ),
                                ),
                                Text(
                                  meta.desc,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    color: theme.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (canEdit) ...[
                            IconButton(
                              tooltip: 'Subir',
                              onPressed: index > 0
                                  ? () => _moveBlock(index, index - 1)
                                  : null,
                              icon: const Icon(Icons.arrow_upward_rounded,
                                  size: 16),
                              visualDensity: VisualDensity.compact,
                            ),
                            IconButton(
                              tooltip: 'Bajar',
                              onPressed: index < _sections.length - 1
                                  ? () => _moveBlock(index, index + 2)
                                  : null,
                              icon: const Icon(Icons.arrow_downward_rounded,
                                  size: 16),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (_hasBlockConfig(section.id))
                              IconButton(
                                tooltip: 'Ajustar texto del bloque',
                                onPressed: () {
                                  setState(() {
                                    _expandedBlockId =
                                        isExpanded ? null : section.id;
                                  });
                                },
                                icon: Icon(
                                  isExpanded
                                      ? Icons.expand_less_rounded
                                      : Icons.tune_rounded,
                                  size: 18,
                                  color: theme.platformPrimary,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                          if (section.isMandatory)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: theme.primaryBackground,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Fijo',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: theme.secondaryText,
                                ),
                              ),
                            )
                          else
                            Switch.adaptive(
                              value: section.visible,
                              activeColor: theme.platformPrimary,
                              onChanged: canEdit
                                  ? (val) {
                                      setState(() {
                                        _sections[index] =
                                            section.copyWith(visible: val);
                                        _isDirty = true;
                                      });
                                    }
                                  : null,
                            ),
                        ],
                      ),
                    ),
                    if (isExpanded)
                      _buildBlockInlineSettings(theme, section.id, canEdit),
                  ],
                ),
              );
            },
          ),

          // Bloque bloqueado del banner publicitario Bottekia (solo para Plan Gratis)
          if (_store!.shouldShowAds) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: theme.primaryBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: theme.alternate),
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_outline_rounded,
                      size: 18, color: theme.secondaryText),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Banner discreto de Bottekia (Plan Gratis)',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: theme.primaryText,
                          ),
                        ),
                        Text(
                          'Siempre visible al pie del catálogo en cuentas gratuitas (nunca en checkout).',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            color: theme.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onRequestUpgradePro != null)
                    TextButton(
                      onPressed: widget.onRequestUpgradePro,
                      child: Text(
                        'Quitar en Pro',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: theme.platformPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool _hasBlockConfig(String blockId) =>
      blockId == 'barra_anuncio' ||
      blockId == 'hero_banner' ||
      blockId == 'contacto';

  Widget _buildBlockInlineSettings(
    FlutterFlowTheme theme,
    String blockId,
    bool canEdit,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      decoration: BoxDecoration(
        color: theme.primaryBackground,
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(13)),
      ),
      child: Column(
        children: [
          if (blockId == 'barra_anuncio') ...[
            _inlineField(
              theme,
              controller: _announcementCtrl,
              label: 'Texto del anuncio superior',
              hint: 'Ej: Envíos nacionales gratis en compras mayores a \$50',
              enabled: canEdit,
            ),
            const SizedBox(height: 10),
            _inlineField(
              theme,
              controller: _freeShipMinCtrl,
              label: 'Monto mínimo para envío gratis (\$ USD, opcional)',
              hint: 'Ej: 50',
              keyboardType: TextInputType.number,
              enabled: canEdit,
            ),
          ] else if (blockId == 'hero_banner') ...[
            _inlineField(
              theme,
              controller: _heroTitleCtrl,
              label: 'Título principal del Hero',
              hint: 'Ej: Diseño funcional para tu día a día',
              enabled: canEdit,
            ),
            const SizedBox(height: 10),
            _inlineField(
              theme,
              controller: _heroSubtitleCtrl,
              label: 'Subtítulo descriptivo',
              hint: 'Ej: Paga en dólares o bolívares a tasa BCV del día',
              enabled: canEdit,
            ),
            const SizedBox(height: 10),
            _inlineField(
              theme,
              controller: _heroCtaCtrl,
              label: 'Texto del botón principal',
              hint: 'Ej: Ver novedades',
              enabled: canEdit,
            ),
          ] else if (blockId == 'contacto') ...[
            _inlineField(
              theme,
              controller: _hoursCtrl,
              label: 'Horario de atención (visible en tarjeta de contacto)',
              hint: 'Ej: Lun–Sáb 9:00 a.m. – 6:00 p.m.',
              enabled: canEdit,
            ),
          ],
        ],
      ),
    );
  }

  Widget _inlineField(
    FlutterFlowTheme theme, {
    required TextEditingController controller,
    required String label,
    required String hint,
    bool enabled = true,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: keyboardType,
      onChanged: (_) => setState(() => _isDirty = true),
      style: GoogleFonts.inter(fontSize: 13, color: theme.primaryText),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: theme.secondaryBackground,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: theme.alternate),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: theme.alternate),
        ),
      ),
    );
  }

  Widget _buildPresetChip(
    FlutterFlowTheme theme, {
    required String label,
    required IconData icon,
    VoidCallback? onTap,
  }) {
    return ActionChip(
      avatar: Icon(icon, size: 16, color: theme.platformPrimary),
      label: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: theme.primaryText,
        ),
      ),
      backgroundColor: theme.secondaryBackground,
      side: BorderSide(color: theme.alternate),
      onPressed: onTap,
    );
  }

  Widget _buildLayoutOption(
    FlutterFlowTheme theme,
    String id,
    String label,
    bool canEdit,
  ) {
    final selected = _layoutPortada == id;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: theme.platformPrimary.withValues(alpha: 0.14),
      labelStyle: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? theme.platformPrimary : theme.primaryText,
      ),
      side: BorderSide(
        color: selected ? theme.platformPrimary : theme.alternate,
      ),
      onSelected: canEdit
          ? (_) => setState(() {
                _layoutPortada = id;
                _isDirty = true;
              })
          : null,
    );
  }

  void _showMobilePreviewModal(FlutterFlowTheme theme) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.primaryBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: _buildLivePreviewPanel(theme),
      ),
    );
  }

  Widget _buildLivePreviewPanel(FlutterFlowTheme theme) {
    final store = _store!;
    final brandColor = StoreThemeService.instance.primaryColor;
    final visibleSections = _sections.where((s) => s.visible).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Vista previa en vivo',
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.smartphone_rounded, size: 15),
                    label: Text('Móvil', style: TextStyle(fontSize: 12)),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.desktop_windows_outlined, size: 15),
                    label: Text('Web', style: TextStyle(fontSize: 12)),
                  ),
                ],
                selected: {_previewMobile},
                onSelectionChanged: (set) =>
                    setState(() => _previewMobile = set.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: _previewMobile ? 330 : 520,
              margin: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.primaryBackground,
                borderRadius: BorderRadius.circular(_previewMobile ? 26 : 16),
                border: Border.all(color: theme.alternate, width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x18000000),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  // Mini barra de navegador
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    color: theme.secondaryBackground,
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: brandColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(Icons.storefront_rounded,
                              size: 13, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            store.nombre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.interTight(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: theme.primaryText,
                            ),
                          ),
                        ),
                        Icon(Icons.shopping_bag_outlined,
                            size: 16, color: theme.secondaryText),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: theme.alternate),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(10),
                      children: [
                        for (final sec in visibleSections) ...[
                          _buildMiniPreviewBlock(theme, sec.id, brandColor),
                          const SizedBox(height: 8),
                        ],
                        if (store.shouldShowAds)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: theme.secondaryBackground,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: theme.alternate),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Impulsado por Bottekia',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    color: theme.secondaryText,
                                  ),
                                ),
                                Text(
                                  'Crear tienda gratis',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: theme.platformPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniPreviewBlock(
    FlutterFlowTheme theme,
    String blockId,
    Color brandColor,
  ) {
    switch (blockId) {
      case 'barra_anuncio':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: brandColor,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            _announcementCtrl.text.trim().isNotEmpty
                ? _announcementCtrl.text.trim()
                : 'Envíos nacionales gratis • Tasa BCV',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600),
          ),
        );
      case 'hero_banner':
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.alternate),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _heroTitleCtrl.text.trim().isNotEmpty
                    ? _heroTitleCtrl.text.trim()
                    : 'Bienvenido a ${_store?.nombre ?? 'tu tienda'}',
                style: GoogleFonts.interTight(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _heroSubtitleCtrl.text.trim().isNotEmpty
                    ? _heroSubtitleCtrl.text.trim()
                    : 'Paga en USD o Bolívares a tasa BCV del día.',
                maxLines: 2,
                style: GoogleFonts.inter(
                    fontSize: 10.5, color: theme.secondaryText),
              ),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: brandColor,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  _heroCtaCtrl.text.trim().isNotEmpty
                      ? _heroCtaCtrl.text.trim()
                      : 'Ver novedades',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
      case 'buscador':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: theme.alternate),
          ),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 14, color: theme.secondaryText),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Buscar productos...',
                  style: GoogleFonts.inter(
                      fontSize: 11, color: theme.secondaryText),
                ),
              ),
              Icon(Icons.qr_code_scanner_rounded,
                  size: 14, color: theme.secondaryText),
              const SizedBox(width: 6),
              Icon(Icons.photo_camera_outlined, size: 14, color: brandColor),
            ],
          ),
        );
      case 'categorias':
        return Row(
          children: ['Todas', 'Novedades', 'Ofertas'].map((lbl) {
            final first = lbl == 'Todas';
            return Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: first ? brandColor : theme.secondaryBackground,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: first ? brandColor : theme.alternate),
              ),
              child: Text(
                lbl,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: first ? Colors.white : theme.primaryText,
                ),
              ),
            );
          }).toList(),
        );
      case 'destacados':
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: theme.alternate),
          ),
          child: Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 14, color: brandColor),
              const SizedBox(width: 6),
              Text(
                'Carrusel "Lo más nuevo" (8 artículos)',
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.primaryText),
              ),
            ],
          ),
        );
      case 'catalogo':
        final isExpress = _layoutPortada == 'express';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Catálogo completo ($_layoutPortada)',
              style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText),
            ),
            const SizedBox(height: 6),
            if (isExpress)
              Column(
                children: List.generate(
                  2,
                  (i) => Container(
                    height: 36,
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: theme.secondaryBackground,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: theme.alternate),
                    ),
                  ),
                ),
              )
            else
              Row(
                children: List.generate(
                  _previewMobile ? 2 : 3,
                  (i) => Expanded(
                    child: Container(
                      height: _layoutPortada == 'boutique' ? 92 : 76,
                      margin: EdgeInsets.only(right: i == (_previewMobile ? 1 : 2) ? 0 : 6),
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: theme.secondaryBackground,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: theme.alternate),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                color: theme.alternate.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: brandColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      case 'beneficios':
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: theme.alternate),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Icon(Icons.local_shipping_outlined, size: 15, color: brandColor),
              Icon(Icons.verified_user_outlined, size: 15, color: brandColor),
              Icon(Icons.savings_outlined, size: 15, color: brandColor),
            ],
          ),
        );
      case 'contacto':
      default:
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: theme.alternate),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '¿Dudas? Escríbenos',
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.primaryText),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.whatsappGreen,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'WhatsApp',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
    }
  }
}
