import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/services/team_service.dart';

/// Estudio completo de Promociones y Descuentos (`public.reglas_descuento`),
/// disponible para TODOS los administradores de tienda:
/// - Cupones promocionales (`NAVIDAD20`)
/// - Promociones por temporada (fecha inicio/fin) en toda la tienda, categorías o productos
/// - 2x1 y 3x2, Porcentaje (%) y Monto fijo ($ USD)
/// - Descuentos VIP por clientes específicos o por puntos de lealtad acumulados
class AdminDiscountsView extends StatefulWidget {
  const AdminDiscountsView({super.key});

  @override
  State<AdminDiscountsView> createState() => _AdminDiscountsViewState();
}

class _AdminDiscountsViewState extends State<AdminDiscountsView> {
  bool _isLoading = true;
  String _filter = 'todas'; // todas, activas, programadas, expiradas
  List<DiscountRule> _rules = [];
  List<CategoriasRow> _categories = [];
  List<ProductosRow> _products = [];
  String _storeId = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      _storeId = StoreThemeService.instance.currentStore?.id ??
          FFAppState().activeStoreId;
      if (_storeId.isEmpty) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final results = await Future.wait([
        DiscountService.instance.getAllRulesForStore(_storeId),
        CategoriasTable().queryRows(
          queryFn: (q) => q
              .eq('tienda_id', _storeId)
              .eq('activo', true)
              .order('nombre', ascending: true),
        ),
        ProductosTable().queryRows(
          queryFn: (q) => q
              .eq('tienda_id', _storeId)
              .eq('activo', true)
              .eq('es_variacion', false)
              .order('nombre', ascending: true),
          limit: 250,
        ),
      ]);

      if (!mounted) return;
      setState(() {
        _rules = results[0] as List<DiscountRule>;
        _categories = results[1] as List<CategoriasRow>;
        _products = results[2] as List<ProductosRow>;
      });
    } catch (e) {
      debugPrint('Error cargando promociones: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<DiscountRule> get _filteredRules {
    final now = DateTime.now();
    switch (_filter) {
      case 'activas':
        return _rules.where((r) => r.isCurrentlyValid(now: now)).toList();
      case 'programadas':
        return _rules.where((r) => r.isScheduled(now: now)).toList();
      case 'expiradas':
        return _rules.where((r) => r.isExpired(now: now)).toList();
      case 'todas':
      default:
        return _rules;
    }
  }

  String _generateRandomCoupon() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random();
    final suffix =
        List.generate(6, (_) => chars[rng.nextInt(chars.length)]).join();
    return 'PROMO$suffix';
  }

  Future<void> _openPromoEditor({DiscountRule? existing}) async {
    if (_storeId.isEmpty) return;

    final nameCtrl = TextEditingController(text: existing?.nombre ?? '');
    final codeCtrl = TextEditingController(text: existing?.codigoCupon ?? '');
    final valueCtrl = TextEditingController(
      text: existing != null && existing.valor > 0
          ? existing.valor.toStringAsFixed(
              existing.valor == existing.valor.roundToDouble() ? 0 : 2)
          : '15',
    );
    final minAmountCtrl = TextEditingController(
      text: existing != null && existing.montoMinimo > 0
          ? existing.montoMinimo.toStringAsFixed(2)
          : '',
    );
    final minPointsCtrl = TextEditingController(
      text: existing != null && existing.puntosRequeridos > 0
          ? '${existing.puntosRequeridos}'
          : '',
    );
    final limitUsesCtrl = TextEditingController(
      text: existing != null && existing.limiteUsos > 0
          ? '${existing.limiteUsos}'
          : '',
    );
    final searchTargetCtrl = TextEditingController();

    String tipoAlcance = existing?.tipoAlcance ?? 'tienda';
    String tipoValor = existing?.tipoValor ?? 'porcentaje';
    final selectedIds = <String>{...?existing?.aplicaAIds};
    DateTime? fechaInicio = existing?.fechaInicio ?? DateTime.now();
    DateTime? fechaFin = existing?.fechaFin;
    bool activo = existing?.activo ?? true;
    bool isSaving = false;
    List<TeamUserSearchResult> userMatches = [];
    bool searchingUsers = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final theme = FlutterFlowTheme.of(dialogCtx);
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isBundle = tipoValor == '2x1' || tipoValor == '3x2';
            final previewVal =
                double.tryParse(valueCtrl.text.trim().replaceAll(',', '.')) ??
                    0.0;
            final previewBadge = tipoValor == '2x1'
                ? '2x1'
                : (tipoValor == '3x2'
                    ? '3x2'
                    : (tipoValor == 'monto_fijo'
                        ? '-\$${previewVal.toStringAsFixed(0)}'
                        : '-${previewVal.toStringAsFixed(0)}%'));

            return Dialog(
              backgroundColor: theme.secondaryBackground,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
                child: Column(
                  children: [
                    // Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: theme.storeContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(Icons.local_offer_rounded,
                                color: theme.primary, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  existing != null
                                      ? 'Editar Promoción'
                                      : 'Nueva Promoción o Descuento',
                                  style: GoogleFonts.interTight(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: theme.primaryText,
                                  ),
                                ),
                                Text(
                                  'Se aplica automáticamente en tu catálogo, carrito y checkout.',
                                  style: GoogleFonts.inter(
                                      fontSize: 12, color: theme.secondaryText),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: theme.error,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              previewBadge,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: theme.alternate),

                    // Form body
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: nameCtrl,
                              decoration: _fieldDeco(
                                theme,
                                label: 'Nombre de la campaña o promoción *',
                                hint:
                                    'Ej: Descuento de Navidad, 2x1 Camisas, Clientes VIP',
                              ),
                            ),
                            const SizedBox(height: 16),

                            // 1) Tipo de beneficio
                            Text(
                              '1. Tipo de beneficio',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: theme.primaryText),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: kDiscountValueTypeLabels.entries
                                  .map((entry) {
                                final selected = tipoValor == entry.key;
                                return ChoiceChip(
                                  label: Text(entry.value),
                                  selected: selected,
                                  selectedColor: theme.platformPrimary
                                      .withValues(alpha: 0.14),
                                  labelStyle: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? theme.platformPrimary
                                        : theme.primaryText,
                                  ),
                                  side: BorderSide(
                                    color: selected
                                        ? theme.platformPrimary
                                        : theme.alternate,
                                  ),
                                  onSelected: (_) =>
                                      setModalState(() => tipoValor = entry.key),
                                );
                              }).toList(),
                            ),
                            if (!isBundle) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: valueCtrl,
                                keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true),
                                onChanged: (_) => setModalState(() {}),
                                decoration: _fieldDeco(
                                  theme,
                                  label: tipoValor == 'porcentaje'
                                      ? 'Porcentaje de descuento (%) *'
                                      : 'Descuento fijo (\$ USD) *',
                                  hint: tipoValor == 'porcentaje' ? '20' : '5.00',
                                ),
                              ),
                            ],

                            const SizedBox(height: 18),
                            // 2) Alcance
                            Text(
                              '2. ¿A qué productos o clientes aplica?',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: theme.primaryText),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: kDiscountScopeLabels.entries.map((entry) {
                                final selected = tipoAlcance == entry.key;
                                return ChoiceChip(
                                  label: Text(entry.value),
                                  selected: selected,
                                  selectedColor: theme.platformPrimary
                                      .withValues(alpha: 0.14),
                                  labelStyle: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? theme.platformPrimary
                                        : theme.primaryText,
                                  ),
                                  side: BorderSide(
                                    color: selected
                                        ? theme.platformPrimary
                                        : theme.alternate,
                                  ),
                                  onSelected: (_) {
                                    setModalState(() {
                                      if (tipoAlcance != entry.key) {
                                        selectedIds.clear();
                                        searchTargetCtrl.clear();
                                      }
                                      tipoAlcance = entry.key;
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),

                            // Selector específico según alcance
                            if (tipoAlcance == 'cupon') ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: codeCtrl,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      decoration: _fieldDeco(
                                        theme,
                                        label: 'Código de cupón *',
                                        hint: 'Ej: NAVIDAD20',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      setModalState(() {
                                        codeCtrl.text = _generateRandomCoupon();
                                      });
                                    },
                                    icon: const Icon(Icons.auto_awesome_rounded,
                                        size: 16),
                                    label: const Text('Generar'),
                                  ),
                                ],
                              ),
                            ] else if (tipoAlcance == 'categoria') ...[
                              Text(
                                'Selecciona las categorías incluidas (${selectedIds.length} elegidas):',
                                style: GoogleFonts.inter(
                                    fontSize: 12, color: theme.secondaryText),
                              ),
                              const SizedBox(height: 8),
                              if (_categories.isEmpty)
                                Text(
                                  'Aún no tienes categorías creadas en esta tienda.',
                                  style: GoogleFonts.inter(
                                      fontSize: 12.5, color: theme.warning),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _categories.map((cat) {
                                    final checked =
                                        selectedIds.contains(cat.id);
                                    return FilterChip(
                                      label: Text(cat.nombre ?? 'Categoría'),
                                      selected: checked,
                                      selectedColor: theme.platformPrimary
                                          .withValues(alpha: 0.16),
                                      checkmarkColor: theme.platformPrimary,
                                      onSelected: (v) {
                                        setModalState(() {
                                          if (v) {
                                            selectedIds.add(cat.id);
                                          } else {
                                            selectedIds.remove(cat.id);
                                          }
                                        });
                                      },
                                    );
                                  }).toList(),
                                ),
                            ] else if (tipoAlcance == 'producto') ...[
                              TextField(
                                controller: searchTargetCtrl,
                                onChanged: (_) => setModalState(() {}),
                                decoration: _fieldDeco(
                                  theme,
                                  label:
                                      'Buscar productos para incluir (${selectedIds.length} seleccionados)',
                                  hint: 'Escribe el nombre o SKU...',
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                constraints:
                                    const BoxConstraints(maxHeight: 180),
                                decoration: BoxDecoration(
                                  color: theme.primaryBackground,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: theme.alternate),
                                ),
                                child: ListView(
                                  shrinkWrap: true,
                                  children: _products.where((p) {
                                    final q = searchTargetCtrl.text
                                        .trim()
                                        .toLowerCase();
                                    if (q.isEmpty) return true;
                                    return (p.nombre ?? '')
                                            .toLowerCase()
                                            .contains(q) ||
                                        (p.sku ?? '').toLowerCase().contains(q);
                                  }).take(40).map((p) {
                                    final checked = selectedIds.contains(p.id);
                                    return CheckboxListTile(
                                      dense: true,
                                      value: checked,
                                      activeColor: theme.platformPrimary,
                                      title: Text(
                                        p.nombre ?? 'Producto',
                                        style: GoogleFonts.inter(
                                            fontSize: 13,
                                            color: theme.primaryText),
                                      ),
                                      subtitle: Text(
                                        '\$${(p.precio ?? 0).toStringAsFixed(2)}',
                                        style: GoogleFonts.inter(
                                            fontSize: 11.5,
                                            color: theme.secondaryText),
                                      ),
                                      onChanged: (v) {
                                        setModalState(() {
                                          if (v == true) {
                                            selectedIds.add(p.id);
                                          } else {
                                            selectedIds.remove(p.id);
                                          }
                                        });
                                      },
                                    );
                                  }).toList(),
                                ),
                              ),
                            ] else if (tipoAlcance == 'usuario') ...[
                              TextField(
                                controller: minPointsCtrl,
                                keyboardType: TextInputType.number,
                                decoration: _fieldDeco(
                                  theme,
                                  label:
                                      'Mínimo de puntos de lealtad requeridos (opcional)',
                                  hint: 'Ej: 500 puntos (0 = solo usuarios elegidos)',
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: searchTargetCtrl,
                                      decoration: _fieldDeco(
                                        theme,
                                        label:
                                            'Buscar cliente VIP por nombre o correo (${selectedIds.length})',
                                        hint: 'Ej: maria@correo.com',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: searchingUsers
                                        ? null
                                        : () async {
                                            final q =
                                                searchTargetCtrl.text.trim();
                                            if (q.length < 3) return;
                                            setModalState(
                                                () => searchingUsers = true);
                                            try {
                                              final found = await TeamService
                                                  .instance
                                                  .searchUsersForTeam(
                                                _storeId,
                                                q,
                                              );
                                              setModalState(
                                                  () => userMatches = found);
                                            } finally {
                                              setModalState(
                                                  () => searchingUsers = false);
                                            }
                                          },
                                    child: Text(
                                        searchingUsers ? '...' : 'Buscar'),
                                  ),
                                ],
                              ),
                              if (userMatches.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                ...userMatches.map((u) {
                                  final checked = selectedIds.contains(u.id);
                                  return CheckboxListTile(
                                    dense: true,
                                    value: checked,
                                    activeColor: theme.platformPrimary,
                                    title: Text(u.nombreCompleto),
                                    subtitle: Text(u.email),
                                    onChanged: (v) {
                                      setModalState(() {
                                        if (v == true) {
                                          selectedIds.add(u.id);
                                        } else {
                                          selectedIds.remove(u.id);
                                        }
                                      });
                                    },
                                  );
                                }),
                              ],
                            ],

                            const SizedBox(height: 18),
                            // 3) Vigencia y límites
                            Text(
                              '3. Vigencia de temporada y límites (opcional)',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: theme.primaryText),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: ctx,
                                        initialDate:
                                            fechaInicio ?? DateTime.now(),
                                        firstDate: DateTime(2024),
                                        lastDate: DateTime(2032),
                                      );
                                      if (picked != null) {
                                        setModalState(
                                            () => fechaInicio = picked);
                                      }
                                    },
                                    icon: const Icon(
                                        Icons.calendar_today_outlined,
                                        size: 15),
                                    label: Text(
                                      fechaInicio != null
                                          ? 'Inicio: ${DateFormat('dd/MM/yy').format(fechaInicio!)}'
                                          : 'Fecha inicio',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: ctx,
                                        initialDate: fechaFin ??
                                            DateTime.now()
                                                .add(const Duration(days: 15)),
                                        firstDate: DateTime(2024),
                                        lastDate: DateTime(2032),
                                      );
                                      if (picked != null) {
                                        setModalState(() => fechaFin = DateTime(
                                            picked.year,
                                            picked.month,
                                            picked.day,
                                            23,
                                            59,
                                            59));
                                      }
                                    },
                                    icon: const Icon(Icons.event_outlined,
                                        size: 15),
                                    label: Text(
                                      fechaFin != null
                                          ? 'Fin: ${DateFormat('dd/MM/yy').format(fechaFin!)}'
                                          : 'Sin vencimiento',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: minAmountCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: _fieldDeco(
                                      theme,
                                      label: 'Compra mínima (\$ USD)',
                                      hint: '0 = sin mínimo',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: limitUsesCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: _fieldDeco(
                                      theme,
                                      label: 'Límite de usos',
                                      hint: '0 = ilimitado',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                'Promoción activa',
                                style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.primaryText),
                              ),
                              value: activo,
                              activeColor: theme.platformPrimary,
                              onChanged: (v) => setModalState(() => activo = v),
                            ),
                          ],
                        ),
                      ),
                    ),

                    Divider(height: 1, color: theme.alternate),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('Cancelar'),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: isSaving
                                ? null
                                : () async {
                                    final name = nameCtrl.text.trim();
                                    final val = double.tryParse(valueCtrl.text
                                            .trim()
                                            .replaceAll(',', '.')) ??
                                        0.0;
                                    if (name.isEmpty) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                              'Ingresa un nombre para la promoción.'),
                                        ),
                                      );
                                      return;
                                    }
                                    if (!isBundle && val <= 0) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                              'El valor del descuento debe ser mayor a 0.'),
                                        ),
                                      );
                                      return;
                                    }
                                    if (tipoAlcance == 'cupon' &&
                                        codeCtrl.text.trim().isEmpty) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                              'Ingresa o genera un código de cupón.'),
                                        ),
                                      );
                                      return;
                                    }
                                    if ((tipoAlcance == 'categoria' ||
                                            tipoAlcance == 'producto') &&
                                        selectedIds.isEmpty) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                              'Selecciona al menos un producto o categoría.'),
                                        ),
                                      );
                                      return;
                                    }

                                    setModalState(() => isSaving = true);
                                    try {
                                      final rule = DiscountRule(
                                        id: existing?.id ?? '',
                                        tiendaId: _storeId,
                                        nombre: name,
                                        codigoCupon: tipoAlcance == 'cupon'
                                            ? codeCtrl.text.trim().toUpperCase()
                                            : null,
                                        tipoAlcance: tipoAlcance,
                                        tipoValor: tipoValor,
                                        valor: isBundle ? 0.0 : val,
                                        aplicaAIds: selectedIds.toList(),
                                        montoMinimo: double.tryParse(
                                                minAmountCtrl.text
                                                    .trim()
                                                    .replaceAll(',', '.')) ??
                                            0.0,
                                        puntosRequeridos: int.tryParse(
                                                minPointsCtrl.text.trim()) ??
                                            0,
                                        limiteUsos: int.tryParse(
                                                limitUsesCtrl.text.trim()) ??
                                            0,
                                        activo: activo,
                                        fechaInicio: fechaInicio,
                                        fechaFin: fechaFin,
                                      );
                                      await DiscountService.instance
                                          .saveRule(rule);
                                      if (ctx.mounted) {
                                        Navigator.of(ctx).pop(true);
                                      }
                                    } catch (e) {
                                      setModalState(() => isSaving = false);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                                'Error guardando promoción: $e'),
                                            backgroundColor: theme.error,
                                          ),
                                        );
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.platformPrimary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(isSaving
                                ? 'Guardando...'
                                : (existing != null
                                    ? 'Guardar cambios'
                                    : 'Crear promoción')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    codeCtrl.dispose();
    valueCtrl.dispose();
    minAmountCtrl.dispose();
    minPointsCtrl.dispose();
    limitUsesCtrl.dispose();
    searchTargetCtrl.dispose();

    if (saved == true) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Promoción guardada correctamente.'),
            backgroundColor: FlutterFlowTheme.of(context).success,
          ),
        );
      }
    }
  }

  InputDecoration _fieldDeco(
    FlutterFlowTheme theme, {
    required String label,
    required String hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: theme.primaryBackground,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: theme.alternate),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: theme.alternate),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final canManage =
        AppStateNotifier.instance.hasPermission('gestionar_productos') ||
            AppStateNotifier.instance.hasPermission('configurar_tienda');

    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }

    final activeCount = _rules.where((r) => r.isCurrentlyValid()).length;
    final couponCount =
        _rules.where((r) => r.isCoupon && r.isCurrentlyValid()).length;
    final totalUses = _rules.fold<int>(0, (s, r) => s + r.usosActuales);
    final visibleRules = _filteredRules;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Promociones y Descuentos',
                    style: GoogleFonts.interTight(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                  Text(
                    'Crea cupones, ofertas de temporada, 2x1, 3x2 y descuentos VIP por cliente o puntos.',
                    style: GoogleFonts.inter(
                        fontSize: 13, color: theme.secondaryText),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: canManage ? () => _openPromoEditor() : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nueva Promoción'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.platformPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // KPI Strip
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _kpiPill(theme, 'Promociones activas', '$activeCount',
                  Icons.local_offer_outlined, theme.success),
              _kpiPill(theme, 'Cupones vigentes', '$couponCount',
                  Icons.confirmation_number_outlined, theme.platformPrimary),
              _kpiPill(theme, 'Usos acumulados', '$totalUses',
                  Icons.trending_up_rounded, theme.warning),
            ],
          ),
          const SizedBox(height: 18),

          // Filtros
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in const [
                ('todas', 'Todas'),
                ('activas', 'Activas'),
                ('programadas', 'Programadas'),
                ('expiradas', 'Pausadas / Expiradas'),
              ])
                ChoiceChip(
                  label: Text(f.$2),
                  selected: _filter == f.$1,
                  selectedColor: theme.platformPrimary.withValues(alpha: 0.14),
                  labelStyle: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight:
                        _filter == f.$1 ? FontWeight.w700 : FontWeight.w500,
                    color: _filter == f.$1
                        ? theme.platformPrimary
                        : theme.primaryText,
                  ),
                  side: BorderSide(
                    color: _filter == f.$1
                        ? theme.platformPrimary
                        : theme.alternate,
                  ),
                  onSelected: (_) => setState(() => _filter = f.$1),
                ),
            ],
          ),
          const SizedBox(height: 16),

          if (visibleRules.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.alternate),
              ),
              child: Column(
                children: [
                  Icon(Icons.local_offer_outlined,
                      size: 44, color: theme.secondaryText),
                  const SizedBox(height: 12),
                  Text(
                    'Aún no tienes promociones en esta vista',
                    style: GoogleFonts.interTight(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Lanza un descuento de temporada, un 2x1 en categorías o un cupón para atraer más ventas.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                        fontSize: 13, color: theme.secondaryText),
                  ),
                ],
              ),
            )
          else
            ...visibleRules.map((rule) => _buildRuleCard(theme, rule, canManage)),
        ],
      ),
    );
  }

  Widget _kpiPill(
    FlutterFlowTheme theme,
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.alternate),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 11.5, color: theme.secondaryText)),
                Text(
                  value,
                  style: GoogleFonts.interTight(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: theme.primaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRuleCard(
    FlutterFlowTheme theme,
    DiscountRule rule,
    bool canManage,
  ) {
    final valid = rule.isCurrentlyValid();
    final scheduled = rule.isScheduled();
    final statusLabel = valid
        ? 'Activa'
        : (scheduled ? 'Programada' : (rule.activo ? 'Expirada' : 'Pausada'));
    final statusBg = valid
        ? theme.successContainer
        : (scheduled ? theme.warningContainer : theme.errorContainer);
    final statusFg = valid
        ? theme.onSuccessContainer
        : (scheduled ? theme.onWarningContainer : theme.onErrorContainer);

    final scopeLabel = kDiscountScopeLabels[rule.tipoAlcance] ?? rule.tipoAlcance;
    final dateSummary = rule.fechaFin != null
        ? 'Hasta ${DateFormat('dd/MM/yyyy').format(rule.fechaFin!)}'
        : 'Sin fecha de vencimiento';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.alternate),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: theme.error,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              rule.shortBadgeLabel,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      rule.nombre,
                      style: GoogleFonts.interTight(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: theme.primaryText,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        statusLabel,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: statusFg,
                        ),
                      ),
                    ),
                    if (rule.codigoCupon != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: theme.primaryBackground,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: theme.alternate),
                        ),
                        child: Text(
                          'CUPÓN: ${rule.codigoCupon}',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: theme.platformPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    scopeLabel,
                    if (rule.aplicaAIds.isNotEmpty)
                      '${rule.aplicaAIds.length} seleccionado(s)',
                    if (rule.puntosRequeridos > 0)
                      '≥ ${rule.puntosRequeridos} pts',
                    if (rule.montoMinimo > 0)
                      'Mín. \$${rule.montoMinimo.toStringAsFixed(0)}',
                    dateSummary,
                    if (rule.limiteUsos > 0)
                      'Usos: ${rule.usosActuales}/${rule.limiteUsos}',
                  ].join(' • '),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: theme.secondaryText,
                  ),
                ),
              ],
            ),
          ),
          if (canManage) ...[
            Switch.adaptive(
              value: rule.activo,
              activeColor: theme.platformPrimary,
              onChanged: (v) async {
                await DiscountService.instance.toggleRuleActive(
                  ruleId: rule.id,
                  storeId: _storeId,
                  active: v,
                );
                await _loadData();
              },
            ),
            IconButton(
              tooltip: 'Editar',
              onPressed: () => _openPromoEditor(existing: rule),
              icon: Icon(Icons.edit_outlined,
                  size: 18, color: theme.primaryText),
            ),
            IconButton(
              tooltip: 'Eliminar',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Eliminar promoción'),
                    content: Text(
                        '¿Seguro que deseas eliminar "${rule.nombre}"? Esta acción no se puede deshacer.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancelar')),
                      ElevatedButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: theme.error,
                            foregroundColor: Colors.white),
                        child: const Text('Eliminar'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await DiscountService.instance
                      .deleteRule(ruleId: rule.id, storeId: _storeId);
                  await _loadData();
                }
              },
              icon: Icon(Icons.delete_outline_rounded,
                  size: 18, color: theme.error),
            ),
          ],
        ],
      ),
    );
  }
}
