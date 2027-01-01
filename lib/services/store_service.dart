import 'package:flutter/foundation.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/services/image_optimizer_service.dart';

class StoreEligibility {
  final bool canCreate;
  final int currentStoreCount;
  final bool hasProPlan;
  final String? message;

  StoreEligibility({
    required this.canCreate,
    required this.currentStoreCount,
    required this.hasProPlan,
    this.message,
  });
}

class StoreData {
  final String id;
  final String duenoId;
  final String nombre;
  final String slug;
  final String? logoUrl;
  final String? bannerUrl;
  final String colorPrimario;
  final String colorSecundario;
  final String? telefonoContacto;
  final String? emailContacto;
  final String? direccionFisica;
  final String monedaPrincipal;
  final bool activa;
  final String plan;
  final bool permiteInvitados;
  final String? dominioPersonalizado;
  final String estadoDominio; // 'no_configurado', 'sin_configurar', 'pendiente', 'conectado', 'activo'
  final bool whatsappActivo;
  final bool whatsappConfirmado;
  final bool permiteApartados;
  final bool wooHabilitado;
  final bool shopifyHabilitado;
  final bool mostrarAnuncios;
  final Map<String, dynamic> configApariencia;
  final Map<String, dynamic> reglasEnvio;

  StoreData({
    required this.id,
    required this.duenoId,
    required this.nombre,
    required this.slug,
    this.logoUrl,
    this.bannerUrl,
    required this.colorPrimario,
    required this.colorSecundario,
    this.telefonoContacto,
    this.emailContacto,
    this.direccionFisica,
    required this.monedaPrincipal,
    required this.activa,
    required this.plan,
    this.permiteInvitados = true,
    this.dominioPersonalizado,
    this.estadoDominio = 'sin_configurar',
    this.whatsappActivo = true,
    this.whatsappConfirmado = false,
    this.permiteApartados = false,
    this.wooHabilitado = false,
    this.shopifyHabilitado = false,
    this.mostrarAnuncios = true,
    this.configApariencia = const {},
    this.reglasEnvio = const {},
  });

  bool get isPro =>
      plan.toLowerCase() == 'pro' || plan.toLowerCase() == 'premium';

  /// Distribución de página principal: 'clasico', 'boutique', 'express'
  String get layoutPortada {
    final raw = configApariencia['layout_portada']?.toString().toLowerCase() ?? 'clasico';
    if (raw == 'boutique' || raw == 'express' || raw == 'clasico') {
      return raw;
    }
    return 'clasico';
  }

  String get tituloBanner =>
      configApariencia['titulo_banner']?.toString().trim() ?? '';

  String get subtituloBanner =>
      configApariencia['subtitulo_banner']?.toString().trim() ?? '';

  String get textoBarraAnuncio =>
      configApariencia['texto_barra_anuncio']?.toString().trim() ?? '';

  String get ctaHeroTexto =>
      configApariencia['cta_hero_texto']?.toString().trim() ?? '';

  String get horarioAtencion =>
      configApariencia['horario_atencion']?.toString().trim() ?? '';

  bool get mostrarBanner => configApariencia['mostrar_banner'] != false;

  bool get mostrarCategorias => configApariencia['mostrar_categorias'] != false;

  /// Modo de tasa cambiaria: 'bcv' (automática oficial por defecto) o 'manual'
  String get tasaModo {
    final raw = configApariencia['tasa_modo']?.toString().toLowerCase() ?? 'bcv';
    return raw == 'manual' ? 'manual' : 'bcv';
  }

  /// Tasa manual fija (solo se aplica si `tasaModo == 'manual'` y > 0)
  double get tasaManual =>
      (configApariencia['tasa_manual'] as num?)?.toDouble() ?? 0.0;

  /// Mostrar precios en USD y Bs. simultáneamente en catálogo, carrito y checkout
  bool get mostrarDobleMoneda => configApariencia['mostrar_doble_moneda'] != false;

  /// Reglas configurables de Apartados por tienda (JSONB, sin migración SQL)
  double get apartadoReservaMinima {
    final val = (configApariencia['apartado_reserva_minima'] as num?)?.toDouble();
    return (val != null && val > 0) ? val : 2.0;
  }

  int get apartadoPlazoDias {
    final val = (configApariencia['apartado_plazo_dias'] as num?)?.toInt();
    return (val != null && val >= 1 && val <= 90) ? val : 7;
  }

  /// Lista ordenada de secciones configurables de la portada pública (8 bloques).
  /// Disponible para TODAS las tiendas (Gratis y Pro); el banner Bottekia sigue fijo en Gratis.
  List<StorefrontSectionConfig> get seccionesPortada {
    final raw = configApariencia['secciones_portada'];
    if (raw is List && raw.isNotEmpty) {
      final parsed = <StorefrontSectionConfig>[];
      final seen = <String>{};
      for (final item in raw) {
        if (item is Map) {
          final cfg = StorefrontSectionConfig.fromMap(
            Map<String, dynamic>.from(item),
          );
          if (kStorefrontBlockIds.contains(cfg.id) && !seen.contains(cfg.id)) {
            seen.add(cfg.id);
            // Catálogo principal es siempre obligatorio/visible
            parsed.add(cfg.id == 'catalogo' ? cfg.copyWith(visible: true) : cfg);
          }
        }
      }
      // Completar cualquier bloque nuevo que no estuviera guardado todavía
      for (final def in kDefaultStorefrontSections) {
        if (!seen.contains(def.id)) {
          parsed.add(def);
        }
      }
      return parsed;
    }

    // Compatibilidad retroactiva para tiendas que solo tenían mostrarBanner / mostrarCategorias
    return kDefaultStorefrontSections.map((def) {
      if (def.id == 'hero_banner') {
        return def.copyWith(visible: mostrarBanner);
      }
      if (def.id == 'categorias') {
        return def.copyWith(visible: mostrarCategorias);
      }
      if (def.id == 'barra_anuncio') {
        return def.copyWith(visible: textoBarraAnuncio.isNotEmpty || envioGratisMinimo > 0);
      }
      return def;
    }).toList();
  }

  /// En Plan Pro nunca se muestran anuncios; en Plan Free solo fuera del checkout.
  bool get shouldShowAds => !isPro && mostrarAnuncios;

  bool get deliveryLocal => reglasEnvio['delivery_local'] != false;
  bool get envioNacional => reglasEnvio['envio_nacional'] != false;
  bool get retiroTienda => reglasEnvio['retiro_tienda'] == true;
  String get notaEnvio => reglasEnvio['nota_envio']?.toString().trim() ?? '';
  double get envioGratisMinimo =>
      (reglasEnvio['envio_gratis_minimo'] as num?)?.toDouble() ?? 0.0;

  factory StoreData.fromMap(Map<String, dynamic> map) {
    final phone = map['telefono_contacto']?.toString();
    final hasPhone = phone != null && phone.trim().isNotEmpty;

    return StoreData(
      id: map['id']?.toString() ?? '',
      duenoId: map['dueno_id']?.toString() ?? '',
      nombre: map['nombre']?.toString() ?? 'Sin nombre',
      slug: map['slug']?.toString() ?? '',
      logoUrl: map['logo_url']?.toString(),
      bannerUrl: map['banner_url']?.toString(),
      colorPrimario: map['color_primario']?.toString() ?? '#6366F1',
      colorSecundario: map['color_secundario']?.toString() ?? '#4F46E5',
      telefonoContacto: phone,
      emailContacto: map['email_contacto']?.toString(),
      direccionFisica: map['direccion_fisica']?.toString(),
      monedaPrincipal: map['moneda_principal']?.toString() ?? 'USD',
      activa: map['activa'] == true,
      plan: map['plan']?.toString() ?? 'free',
      permiteInvitados: map['permite_invitados'] ?? true,
      dominioPersonalizado: map['dominio_personalizado']?.toString(),
      estadoDominio: map['estado_dominio']?.toString() ??
          (map['dominio_personalizado'] != null
              ? 'conectado'
              : 'sin_configurar'),
      whatsappActivo:
          map['whatsapp_activo'] == true || (map['whatsapp_activo'] == null && hasPhone),
      whatsappConfirmado: map['whatsapp_confirmado'] == true,
      permiteApartados: map['permite_apartados'] == true,
      wooHabilitado: map['woo_habilitado'] == true,
      shopifyHabilitado: map['shopify_habilitado'] == true,
      mostrarAnuncios: map['mostrar_anuncios'] ?? true,
      configApariencia: map['config_apariencia'] is Map
          ? Map<String, dynamic>.from(map['config_apariencia'] as Map)
          : const {},
      reglasEnvio: map['reglas_envio'] is Map
          ? Map<String, dynamic>.from(map['reglas_envio'] as Map)
          : const {},
    );
  }
}

class StoreService {
  static final StoreService instance = StoreService._internal();
  StoreService._internal();

  /// Sube un archivo de branding (Logo o Banner) a Supabase Storage bucket 'tiendas_branding'
  Future<String?> uploadBrandingFile({
    required Uint8List fileBytes,
    required String fileName,
    required String storeSlug,
    required String fileType, // 'logo' o 'banner'
  }) async {
    try {
      final safeSlug = storeSlug
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9\-_]'), '')
          .trim();
      final safeType = fileType == 'banner' ? 'banner' : 'logo';
      if (safeSlug.isEmpty) {
        throw Exception('Slug de tienda inválido para subir archivo.');
      }

      final maxDim = safeType == 'logo'
          ? ImageOptimizerService.logoMaxDimension
          : ImageOptimizerService.bannerMaxDimension;
      final optimized = await ImageOptimizerService.optimizeImage(
        fileBytes,
        fileName: fileName,
        maxDimension: maxDim,
      );
      final rawBase = fileName.contains('.')
          ? fileName.substring(0, fileName.lastIndexOf('.'))
          : fileName;
      final safeBase = rawBase
          .replaceAll(RegExp(r'[^a-zA-Z0-9\-_]'), '_')
          .replaceAll(RegExp(r'_+'), '_')
          .trim();
      final finalBase = safeBase.isEmpty ? 'asset' : safeBase.substring(0, safeBase.length.clamp(0, 40));
      final path =
          '$safeSlug/${safeType}_${DateTime.now().millisecondsSinceEpoch}_$finalBase.${optimized.extension}';

      await SupaFlow.client.storage.from('tiendas_branding').uploadBinary(
            path,
            optimized.bytes,
            fileOptions: FileOptions(
              contentType: optimized.contentType,
              cacheControl: '31536000',
            ),
          );

      final publicUrl = SupaFlow.client.storage
          .from('tiendas_branding')
          .getPublicUrl(path);

      return publicUrl;
    } catch (e) {
      debugPrint('Error subiendo imagen de branding ($fileType): $e');
      return null;
    }
  }

  /// Crea una nueva tienda; el trigger de Postgres promueve automáticamente al dueño.
  Future<StoreData?> registerStore({
    required String nombreStore,
    required String slug,
    String? logoUrl,
    String? bannerUrl,
    required String colorPrimarioHex,
    required String colorSecundarioHex,
    String? telefonoContacto,
    String? emailContacto,
    String? direccionFisica,
    String monedaPrincipal = 'USD',
  }) async {
    final user = SupaFlow.client.auth.currentUser;
    if (user == null) {
      throw Exception('Debes iniciar sesión para registrar una tienda.');
    }

    final cleanSlug =
        slug.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\-]'), '').trim();

    final storePayload = {
      'dueno_id': user.id,
      'nombre': nombreStore.trim(),
      'slug': cleanSlug,
      'logo_url': logoUrl,
      'banner_url': bannerUrl,
      'color_primario': colorPrimarioHex,
      'color_secundario': colorSecundarioHex,
      'telefono_contacto': telefonoContacto?.trim(),
      'email_contacto': emailContacto?.trim() ?? user.email,
      'direccion_fisica': direccionFisica?.trim(),
      'moneda_principal': monedaPrincipal,
      'activa': true,
      'plan': 'free',
      'permite_invitados': true,
      'permite_apartados': false,
      'woo_habilitado': false,
      'shopify_habilitado': false,
    };

    final res = await SupaFlow.client
        .from('tiendas')
        .insert(storePayload)
        .select()
        .single();

    final store = StoreData.fromMap(res);

    // Asegurar que la fila del usuario exista sin intentar escribir `rol` (gestionado por trigger)
    try {
      final userMetadata = user.userMetadata ?? {};
      final userName = userMetadata['display_name'] ??
          userMetadata['full_name'] ??
          userMetadata['name'] ??
          userMetadata['nombre'];

      final userMap = <String, dynamic>{
        'id': user.id,
        'email': user.email,
        'tienda_id': store.id,
      };
      if (userName != null && userName.toString().trim().isNotEmpty) {
        userMap['nombre_completo'] = userName.toString().trim();
      } else {
        userMap['nombre_completo'] =
            (user.email ?? 'Usuario').split('@').first;
      }

      await SupaFlow.client.from('usuarios').upsert(userMap);
    } catch (e) {
      debugPrint('Nota: Sincronizando usuario en tabla usuarios: $e');
    }

    return store;
  }

  /// Verifica si un slug de tienda ya está en uso
  Future<bool> isSlugAvailable(String slug) async {
    try {
      final cleanSlug =
          slug.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\-]'), '').trim();
      final res = await SupaFlow.client
          .from('tiendas')
          .select('id')
          .eq('slug', cleanSlug)
          .maybeSingle();

      return res == null;
    } catch (e) {
      debugPrint('Error verificando disponibilidad de slug: $e');
      return false;
    }
  }

  /// Alias para verificar si un slug ya existe (devuelve true si ya existe)
  Future<bool> checkSlugExists(String slug) async {
    final available = await isSlugAvailable(slug);
    return !available;
  }

  /// Obtiene todas las tiendas que el usuario posee o administra como miembro activo
  Future<List<StoreData>> getMyStores({String? userId}) async {
    final uid = userId ?? SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return [];

    try {
      final ownedRes = await SupaFlow.client
          .from('tiendas')
          .select()
          .eq('dueno_id', uid)
          .order('nombre', ascending: true);

      final Map<String, StoreData> byId = {};
      for (final map in (ownedRes as List)) {
        final store = StoreData.fromMap(Map<String, dynamic>.from(map as Map));
        if (store.id.isNotEmpty) {
          byId[store.id] = store;
        }
      }

      // También incluir tiendas donde el usuario sea miembro activo del equipo
      try {
        final memberRes = await SupaFlow.client
            .from('tienda_miembros')
            .select('tienda_id, tiendas(*)')
            .eq('usuario_id', uid)
            .eq('activo', true);

        for (final row in (memberRes as List)) {
          final storeMap = row['tiendas'];
          if (storeMap is Map) {
            final store =
                StoreData.fromMap(Map<String, dynamic>.from(storeMap));
            if (store.id.isNotEmpty && !byId.containsKey(store.id)) {
              byId[store.id] = store;
            }
          }
        }
      } catch (e) {
        debugPrint('Nota al consultar membresías de equipo: $e');
      }

      final stores = byId.values.toList()
        ..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
      return stores;
    } catch (e) {
      debugPrint('Error obteniendo tiendas del usuario: $e');
      return [];
    }
  }

  /// Obtiene los permisos efectivos del usuario actual sobre una tienda específica
  Future<Map<String, bool>> getMyPermissionsForStore(
    String storeId, {
    String? userId,
    bool isSuperAdmin = false,
  }) async {
    const allTrue = {
      'confirmar_pagos': true,
      'gestionar_despachos': true,
      'gestionar_productos': true,
      'ver_metricas': true,
      'gestionar_pagos_config': true,
      'gestionar_equipo': true,
      'configurar_tienda': true,
    };

    if (storeId.isEmpty) return const {};
    if (isSuperAdmin) return allTrue;

    final uid = userId ?? SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return const {};

    try {
      final store = await getStoreById(storeId);
      if (store != null && store.duenoId == uid) {
        return allTrue;
      }

      final member = await SupaFlow.client
          .from('tienda_miembros')
          .select('rol_etiqueta, permisos, activo')
          .eq('tienda_id', storeId)
          .eq('usuario_id', uid)
          .eq('activo', true)
          .maybeSingle();

      if (member == null) return const {};
      if (member['rol_etiqueta'] == 'administrador') {
        return allTrue;
      }

      final rawPerms = member['permisos'] is Map
          ? Map<String, dynamic>.from(member['permisos'] as Map)
          : const <String, dynamic>{};

      return {
        'confirmar_pagos': rawPerms['confirmar_pagos'] == true,
        'gestionar_despachos': rawPerms['gestionar_despachos'] == true,
        'gestionar_productos': rawPerms['gestionar_productos'] == true,
        'ver_metricas': rawPerms['ver_metricas'] == true,
        'gestionar_pagos_config': rawPerms['gestionar_pagos_config'] == true,
        'gestionar_equipo': rawPerms['gestionar_equipo'] == true,
        'configurar_tienda': rawPerms['configurar_tienda'] == true,
      };
    } catch (e) {
      debugPrint('Error consultando permisos de tienda: $e');
      return const {};
    }
  }

  /// Verifica la elegibilidad de un usuario para crear una nueva tienda según su plan
  Future<StoreEligibility> checkStoreCreationEligibility({String? userId}) async {
    final uid = userId ?? SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) {
      return StoreEligibility(
        canCreate: true,
        currentStoreCount: 0,
        hasProPlan: false,
      );
    }

    try {
      final ownedRes = await SupaFlow.client
          .from('tiendas')
          .select('id, plan')
          .eq('dueno_id', uid);

      final ownedList = (ownedRes as List);
      final count = ownedList.length;
      final hasPro = ownedList.any((s) {
        final plan = (s['plan']?.toString() ?? 'free').toLowerCase();
        return plan == 'pro' || plan == 'premium';
      });

      if (hasPro || count < 2) {
        return StoreEligibility(
          canCreate: true,
          currentStoreCount: count,
          hasProPlan: hasPro,
        );
      }

      return StoreEligibility(
        canCreate: false,
        currentStoreCount: count,
        hasProPlan: false,
        message:
            'Las cuentas con Plan Free están limitadas a un máximo de 2 tiendas. Para crear 3 o más tiendas con una misma cuenta, actualiza al Plan Pro.',
      );
    } catch (e) {
      debugPrint('Error verificando elegibilidad de creación de tienda: $e');
      return StoreEligibility(
        canCreate: true,
        currentStoreCount: 0,
        hasProPlan: false,
      );
    }
  }

  /// Obtiene la tienda activa asociada al usuario actual respetando FFAppState().activeStoreId
  Future<StoreData?> getMyStore({String? userId}) async {
    final uid = userId ?? SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return null;

    try {
      final stores = await getMyStores(userId: uid);
      if (stores.isEmpty) return null;

      final preferredId = FFAppState().activeStoreId;
      if (preferredId.isNotEmpty) {
        for (final s in stores) {
          if (s.id == preferredId) {
            return s;
          }
        }
      }

      return stores.first;
    } catch (e) {
      debugPrint('Error obteniendo la tienda del usuario: $e');
      return null;
    }
  }

  /// Cambia la tienda activa del comerciante y actualiza el tema global y AppState
  void switchActiveStore(StoreData store) {
    FFAppState().activeStoreId = store.id;
    FFAppState().activeStoreSlug = store.slug;
    StoreThemeService.instance.setStore(store);
  }

  /// Obtiene una tienda por su slug
  Future<StoreData?> getStoreBySlug(String slug) async {
    try {
      final cleanSlug = slug.toLowerCase().trim();
      final res = await SupaFlow.client
          .from('tiendas')
          .select()
          .eq('slug', cleanSlug)
          .maybeSingle();

      if (res != null) {
        return StoreData.fromMap(res);
      }
      return null;
    } catch (e) {
      debugPrint('Error obteniendo tienda por slug: $e');
      return null;
    }
  }

  /// Obtiene una tienda por su dominio personalizado
  Future<StoreData?> getStoreByDomain(String domain) async {
    try {
      final cleanDomain = domain
          .toLowerCase()
          .replaceAll(RegExp(r'^www\.'), '')
          .trim();
      final res = await SupaFlow.client
          .from('tiendas')
          .select()
          .eq('dominio_personalizado', cleanDomain)
          .maybeSingle();

      if (res != null) {
        return StoreData.fromMap(res);
      }
      return null;
    } catch (e) {
      debugPrint('Error obteniendo tienda por dominio: $e');
      return null;
    }
  }

  /// Obtiene una tienda por su ID
  Future<StoreData?> getStoreById(String storeId) async {
    try {
      final res = await SupaFlow.client
          .from('tiendas')
          .select()
          .eq('id', storeId)
          .maybeSingle();

      if (res != null) {
        return StoreData.fromMap(res);
      }
      return null;
    } catch (e) {
      debugPrint('Error obteniendo tienda por ID: $e');
      return null;
    }
  }

  /// Actualiza la preferencia del comerciante para permitir o no compras como invitado
  Future<bool> updateGuestSetting(String storeId, bool allowGuests) async {
    return updateStoreModules(storeId, permiteInvitados: allowGuests);
  }

  /// Actualiza módulos opcionales de la tienda (apartados, invitados, WooCommerce, Shopify)
  Future<bool> updateStoreModules(
    String storeId, {
    bool? permiteInvitados,
    bool? permiteApartados,
    bool? wooHabilitado,
    bool? shopifyHabilitado,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (permiteInvitados != null) payload['permite_invitados'] = permiteInvitados;
      if (permiteApartados != null) payload['permite_apartados'] = permiteApartados;
      if (wooHabilitado != null) payload['woo_habilitado'] = wooHabilitado;
      if (shopifyHabilitado != null) payload['shopify_habilitado'] = shopifyHabilitado;
      if (payload.isEmpty) return true;

      await SupaFlow.client.from('tiendas').update(payload).eq('id', storeId);
      final updated = await getStoreById(storeId);
      if (updated != null && StoreThemeService.instance.currentStore?.id == storeId) {
        StoreThemeService.instance.setStore(updated);
      }
      return true;
    } catch (e) {
      debugPrint('Error actualizando módulos de la tienda: $e');
      return false;
    }
  }

  /// Actualiza el plan de suscripción (protegido por trigger en BD: solo super_admin o service_role)
  Future<bool> updateStorePlan(String storeId, String newPlan) async {
    try {
      final cleanPlan = newPlan.toLowerCase().trim();
      await SupaFlow.client
          .from('tiendas')
          .update({'plan': cleanPlan})
          .eq('id', storeId);
      return true;
    } catch (e) {
      debugPrint('Error al actualizar plan de la tienda: $e');
      return false;
    }
  }

  /// Actualiza la configuración integral de la tienda (branding, portada, contacto, módulos y envío).
  Future<StoreData?> updateStoreSettings({
    required String storeId,
    String? nombre,
    String? logoUrl,
    String? bannerUrl,
    String? colorPrimario,
    String? colorSecundario,
    String? telefonoContacto,
    String? emailContacto,
    String? direccionFisica,
    bool? permiteInvitados,
    bool? permiteApartados,
    bool? whatsappActivo,
    bool? wooHabilitado,
    bool? shopifyHabilitado,
    Map<String, dynamic>? configApariencia,
    Map<String, dynamic>? reglasEnvio,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (nombre != null && nombre.trim().isNotEmpty) {
        payload['nombre'] = nombre.trim();
      }
      if (logoUrl != null) payload['logo_url'] = logoUrl.trim().isEmpty ? null : logoUrl.trim();
      if (bannerUrl != null) payload['banner_url'] = bannerUrl.trim().isEmpty ? null : bannerUrl.trim();
      if (colorPrimario != null && colorPrimario.trim().isNotEmpty) {
        payload['color_primario'] = colorPrimario.trim();
      }
      if (colorSecundario != null && colorSecundario.trim().isNotEmpty) {
        payload['color_secundario'] = colorSecundario.trim();
      }
      if (telefonoContacto != null) {
        payload['telefono_contacto'] =
            telefonoContacto.trim().isEmpty ? null : telefonoContacto.trim();
      }
      if (emailContacto != null) {
        payload['email_contacto'] =
            emailContacto.trim().isEmpty ? null : emailContacto.trim();
      }
      if (direccionFisica != null) {
        payload['direccion_fisica'] =
            direccionFisica.trim().isEmpty ? null : direccionFisica.trim();
      }
      if (permiteInvitados != null) payload['permite_invitados'] = permiteInvitados;
      if (permiteApartados != null) payload['permite_apartados'] = permiteApartados;
      if (whatsappActivo != null) payload['whatsapp_activo'] = whatsappActivo;
      if (wooHabilitado != null) payload['woo_habilitado'] = wooHabilitado;
      if (shopifyHabilitado != null) payload['shopify_habilitado'] = shopifyHabilitado;
      if (configApariencia != null) payload['config_apariencia'] = configApariencia;
      if (reglasEnvio != null) payload['reglas_envio'] = reglasEnvio;

      if (payload.isEmpty) {
        return getStoreById(storeId);
      }

      await SupaFlow.client.from('tiendas').update(payload).eq('id', storeId);
      final updated = await getStoreById(storeId);
      if (updated != null && StoreThemeService.instance.currentStore?.id == storeId) {
        StoreThemeService.instance.setStore(updated);
      }
      return updated;
    } catch (e) {
      debugPrint('Error actualizando configuración de tienda: $e');
      rethrow;
    }
  }

  /// Valida sintácticamente un dominio personalizado (ej. `mitienda.com` o `www.mitienda.com`).
  /// Rechaza IPs, URLs con protocolo inválido y subdominios de bottekia.com.
  static bool isValidDomainName(String raw) {
    final clean = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'^https?://'), '')
        .replaceAll(RegExp(r'/.*$'), '')
        .trim();
    if (clean.isEmpty || clean.length > 253) return false;
    if (clean == 'bottekia.com' || clean.endsWith('.bottekia.com')) return false;
    if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(clean)) return false;
    return RegExp(
      r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$',
    ).hasMatch(clean);
  }

  /// Lista las solicitudes de dominio de una tienda específica.
  Future<List<DomainRequest>> getDomainRequests(String storeId) async {
    if (storeId.trim().isEmpty) return [];
    try {
      final res = await SupaFlow.client
          .from('solicitudes_dominio')
          .select()
          .eq('tienda_id', storeId)
          .order('created_at', ascending: false)
          .limit(30);
      return (res as List<dynamic>)
          .map((e) => DomainRequest.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error listando solicitudes de dominio: $e');
      return [];
    }
  }

  /// Lista todas las solicitudes de dominio de la plataforma (solo RLS `super_admin`).
  Future<List<DomainRequest>> getAllDomainRequestsForSuperAdmin() async {
    try {
      final res = await SupaFlow.client
          .from('solicitudes_dominio')
          .select('*, tiendas(nombre, slug, plan)')
          .order('created_at', ascending: false)
          .limit(50);
      return (res as List<dynamic>)
          .map((e) => DomainRequest.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error listando cola de solicitudes de dominio: $e');
      return [];
    }
  }

  /// Actualiza cotización/estado de una solicitud de dominio (solo `super_admin`).
  /// Si pasa a `activo`, vincula automáticamente el dominio en la tabla `tiendas`.
  Future<bool> updateDomainRequestStatus({
    required String requestId,
    required String storeId,
    required String domain,
    required String estado,
    double? precioCotizadoUsd,
    String? notasAdmin,
  }) async {
    try {
      final payload = <String, dynamic>{
        'estado': estado,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (precioCotizadoUsd != null) {
        payload['precio_cotizado_usd'] = precioCotizadoUsd;
      }
      if (notasAdmin != null) {
        payload['notas_admin'] = notasAdmin.trim();
      }

      await SupaFlow.client
          .from('solicitudes_dominio')
          .update(payload)
          .eq('id', requestId);

      if (estado == 'activo') {
        await updateCustomDomain(storeId, domain, status: 'activo');
      } else if (estado == 'en_configuracion' || estado == 'pagado') {
        await updateCustomDomain(storeId, domain, status: 'pendiente');
      }
      return true;
    } catch (e) {
      debugPrint('Error actualizando solicitud de dominio: $e');
      return false;
    }
  }

  /// Registra una solicitud de dominio propio (conectar existente o compra asistida)
  /// El trigger en BD notifica automáticamente a todos los super_admin.
  Future<bool> submitDomainRequest({
    required String storeId,
    required String domain,
    required String modalidad, // 'comprar_asistido' o 'conectar_propio'
    String? notasUsuario,
  }) async {
    final uid = SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return false;

    try {
      final cleanDomain = domain
          .toLowerCase()
          .replaceAll('https://', '')
          .replaceAll('http://', '')
          .replaceAll('/', '')
          .trim();

      if (!isValidDomainName(cleanDomain)) {
        throw Exception('El dominio "$domain" no tiene un formato válido.');
      }

      await SupaFlow.client.from('solicitudes_dominio').insert({
        'tienda_id': storeId,
        'solicitante_id': uid,
        'dominio_solicitado': cleanDomain,
        'modalidad': modalidad,
        'estado': modalidad == 'comprar_asistido'
            ? 'pendiente_cotizacion'
            : 'en_configuracion',
        'notas_usuario': notasUsuario?.trim(),
      });
      return true;
    } catch (e) {
      debugPrint('Error enviando solicitud de dominio: $e');
      rethrow;
    }
  }

  /// Configura o elimina el dominio personalizado de una tienda
  Future<bool> updateCustomDomain(
    String storeId,
    String? domain, {
    String status = 'conectado',
  }) async {
    try {
      final cleanDomain = domain
          ?.toLowerCase()
          .replaceAll('https://', '')
          .replaceAll('http://', '')
          .replaceAll('/', '')
          .trim();
      final payload = {
        'dominio_personalizado':
            (cleanDomain != null && cleanDomain.isNotEmpty) ? cleanDomain : null,
        'estado_dominio': (cleanDomain != null && cleanDomain.isNotEmpty)
            ? status
            : 'sin_configurar',
      };

      await SupaFlow.client
          .from('tiendas')
          .update(payload)
          .eq('id', storeId);
      return true;
    } catch (e) {
      debugPrint('Error al actualizar dominio personalizado: $e');
      return false;
    }
  }

  /// Actualiza la configuración y confirmación de WhatsApp de la tienda
  Future<bool> updateStoreWhatsApp({
    required String storeId,
    required String phone,
    required bool activo,
    required bool confirmado,
  }) async {
    try {
      final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '').trim();
      final payload = {
        'telefono_contacto': cleanPhone,
        'whatsapp_activo': activo,
        'whatsapp_confirmado': confirmado,
      };

      await SupaFlow.client
          .from('tiendas')
          .update(payload)
          .eq('id', storeId);

      final updated = await getStoreById(storeId);
      if (updated != null) {
        StoreThemeService.instance.setStore(updated);
      }
      return true;
    } catch (e) {
      debugPrint('Error al actualizar WhatsApp de la tienda: $e');
      return false;
    }
  }

  /// Construye la URL pública oficial de una tienda (dominio propio si está activo o https://bottekia.com/t/<slug>)
  static String buildPublicStoreUrl(String slug, {String? customDomain}) {
    final cleanDomain = customDomain
        ?.trim()
        .toLowerCase()
        .replaceAll(RegExp(r'^https?://'), '')
        .replaceAll(RegExp(r'/+$'), '');
    if (cleanDomain != null && cleanDomain.isNotEmpty) {
      return 'https://$cleanDomain';
    }
    return 'https://bottekia.com/t/${slug.trim().toLowerCase()}';
  }

  /// Construye la URL pública compartible de un producto específico
  static String buildPublicProductUrl(
    String slug,
    String productId, {
    String? customDomain,
  }) {
    final cleanSlug = slug.trim().toLowerCase();
    final cleanDomain = customDomain
        ?.trim()
        .toLowerCase()
        .replaceAll(RegExp(r'^https?://'), '')
        .replaceAll(RegExp(r'/+$'), '');
    if (cleanDomain != null && cleanDomain.isNotEmpty) {
      return 'https://$cleanDomain/t/$cleanSlug/p/$productId';
    }
    return 'https://bottekia.com/t/$cleanSlug/p/$productId';
  }

  /// Determina si un host corresponde a un dominio personalizado de tienda (y no a la plataforma Bottekia ni local)
  static bool isCustomStoreHost(String host) {
    final normalized = host.trim().toLowerCase().replaceAll(RegExp(r'^www\.'), '');
    if (normalized.isEmpty) return false;
    const platformHosts = {
      'bottekia.com',
      'tiendas.bottekia.com',
      'localhost',
      '127.0.0.1',
      '0.0.0.0',
    };
    if (platformHosts.contains(normalized)) return false;
    if (normalized.endsWith('.bottekia.com')) return false;
    // Descartar IPs literales (IPv4)
    if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(normalized)) return false;
    return normalized.contains('.');
  }

  /// Obtiene los métodos de pago privados/configurados por la tienda desde `tienda_metodos_pago`
  Future<List<StorePaymentMethod>> getStorePaymentMethods(
    String storeId, {
    bool onlyActive = true,
  }) async {
    if (storeId.trim().isEmpty) return [];
    try {
      var query = SupaFlow.client
          .from('tienda_metodos_pago')
          .select()
          .eq('tienda_id', storeId);
      if (onlyActive) {
        query = query.eq('activo', true);
      }
      final res = await query.order('created_at', ascending: true);
      return (res as List)
          .map((e) => StorePaymentMethod.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error obteniendo métodos de pago de tienda $storeId: $e');
      return [];
    }
  }

  /// Crea o actualiza un método de pago de la tienda (RLS: solo dueño y admins)
  Future<bool> saveStorePaymentMethod(StorePaymentMethod method) async {
    try {
      final payload = method.toMap();
      if (method.id.isNotEmpty) {
        await SupaFlow.client
            .from('tienda_metodos_pago')
            .update(payload)
            .eq('id', method.id)
            .eq('tienda_id', method.tiendaId);
      } else {
        await SupaFlow.client.from('tienda_metodos_pago').insert(payload);
      }
      return true;
    } catch (e) {
      debugPrint('Error guardando método de pago de tienda: $e');
      return false;
    }
  }

  /// Elimina un método de pago de la tienda
  Future<bool> deleteStorePaymentMethod(String methodId, String storeId) async {
    try {
      await SupaFlow.client
          .from('tienda_metodos_pago')
          .delete()
          .eq('id', methodId)
          .eq('tienda_id', storeId);
      return true;
    } catch (e) {
      debugPrint('Error eliminando método de pago de tienda: $e');
      return false;
    }
  }

  /// Persiste una solicitud real de cambio/actualización de plan notificando a los super_admin.
  Future<bool> submitPlanUpgradeRequest({
    required StoreData store,
    required String targetPlan,
    String? notes,
  }) async {
    try {
      final superAdmins = await SupaFlow.client
          .from('usuarios')
          .select('id')
          .eq('rol', 'super_admin');

      final noteClean = (notes ?? '').trim();
      final actionLabel =
          targetPlan == 'pro' ? 'actualización a Plan Pro (\$14.99/mes)' : 'cambio a Plan Gratuito';
      final body = StringBuffer(
        'La tienda "${store.nombre}" (bottekia.com/t/${store.slug}) solicitó $actionLabel.',
      );
      if (noteClean.isNotEmpty) {
        body.write(' Contacto / Notas: $noteClean');
      }

      final baseRes = await SupaFlow.client
          .from('notificaciones_base')
          .insert({
            'titulo': targetPlan == 'pro'
                ? 'Solicitud de Plan Pro: ${store.nombre}'
                : 'Solicitud de cambio de plan: ${store.nombre}',
            'mensaje': body.toString(),
            'tipo': 'plan_upgrade_request',
          })
          .select('id')
          .single();

      final notifId = baseRes['id']?.toString();
      if (notifId != null && superAdmins is List && superAdmins.isNotEmpty) {
        final rows = superAdmins
            .map((u) => {
                  'user_id': u['id'].toString(),
                  'notificacion_id': notifId,
                  'leido': false,
                })
            .toList();
        await SupaFlow.client.from('notificaciones_usuario').insert(rows);
      }
      return true;
    } catch (e) {
      debugPrint('Error enviando solicitud de cambio de plan: $e');
      return false;
    }
  }
}

/// IDs oficiales de los 8 bloques reordenables de la portada pública (disponibles en TODOS los planes).
const List<String> kStorefrontBlockIds = [
  'barra_anuncio',
  'hero_banner',
  'buscador',
  'categorias',
  'destacados',
  'catalogo',
  'beneficios',
  'contacto',
];

/// Configuración individual de un bloque de portada en `tiendas.config_apariencia.secciones_portada`.
class StorefrontSectionConfig {
  final String id;
  final bool visible;
  final Map<String, dynamic> config;

  const StorefrontSectionConfig({
    required this.id,
    this.visible = true,
    this.config = const {},
  });

  bool get isMandatory => id == 'catalogo';

  StorefrontSectionConfig copyWith({
    String? id,
    bool? visible,
    Map<String, dynamic>? config,
  }) {
    return StorefrontSectionConfig(
      id: id ?? this.id,
      visible: (id ?? this.id) == 'catalogo' ? true : (visible ?? this.visible),
      config: config ?? this.config,
    );
  }

  factory StorefrontSectionConfig.fromMap(Map<String, dynamic> map) {
    final id = map['id']?.toString() ?? 'catalogo';
    return StorefrontSectionConfig(
      id: id,
      visible: id == 'catalogo' ? true : (map['visible'] != false),
      config: map['config'] is Map
          ? Map<String, dynamic>.from(map['config'] as Map)
          : const {},
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'visible': isMandatory ? true : visible,
        'config': config,
      };
}

const List<StorefrontSectionConfig> kDefaultStorefrontSections = [
  StorefrontSectionConfig(id: 'barra_anuncio', visible: true),
  StorefrontSectionConfig(id: 'hero_banner', visible: true),
  StorefrontSectionConfig(id: 'buscador', visible: true),
  StorefrontSectionConfig(id: 'categorias', visible: true),
  StorefrontSectionConfig(id: 'destacados', visible: true),
  StorefrontSectionConfig(id: 'catalogo', visible: true),
  StorefrontSectionConfig(id: 'beneficios', visible: true),
  StorefrontSectionConfig(id: 'contacto', visible: true),
];

/// Plantillas rápidas de 1 clic para el Editor de Portada Reordenable.
List<StorefrontSectionConfig> storefrontPresetSections(String presetId) {
  switch (presetId) {
    case 'boutique':
      return const [
        StorefrontSectionConfig(id: 'barra_anuncio', visible: true),
        StorefrontSectionConfig(id: 'hero_banner', visible: true),
        StorefrontSectionConfig(id: 'categorias', visible: true),
        StorefrontSectionConfig(id: 'destacados', visible: true),
        StorefrontSectionConfig(id: 'buscador', visible: true),
        StorefrontSectionConfig(id: 'catalogo', visible: true),
        StorefrontSectionConfig(id: 'beneficios', visible: true),
        StorefrontSectionConfig(id: 'contacto', visible: true),
      ];
    case 'express':
      return const [
        StorefrontSectionConfig(id: 'buscador', visible: true),
        StorefrontSectionConfig(id: 'categorias', visible: true),
        StorefrontSectionConfig(id: 'catalogo', visible: true),
        StorefrontSectionConfig(id: 'barra_anuncio', visible: true),
        StorefrontSectionConfig(id: 'beneficios', visible: true),
        StorefrontSectionConfig(id: 'contacto', visible: true),
        StorefrontSectionConfig(id: 'hero_banner', visible: false),
        StorefrontSectionConfig(id: 'destacados', visible: false),
      ];
    case 'minimalista':
      return const [
        StorefrontSectionConfig(id: 'hero_banner', visible: true),
        StorefrontSectionConfig(id: 'buscador', visible: true),
        StorefrontSectionConfig(id: 'catalogo', visible: true),
        StorefrontSectionConfig(id: 'contacto', visible: true),
        StorefrontSectionConfig(id: 'barra_anuncio', visible: false),
        StorefrontSectionConfig(id: 'categorias', visible: false),
        StorefrontSectionConfig(id: 'destacados', visible: false),
        StorefrontSectionConfig(id: 'beneficios', visible: false),
      ];
    default:
      return List<StorefrontSectionConfig>.from(kDefaultStorefrontSections);
  }
}

/// Método de pago configurado por cada tienda (`public.tienda_metodos_pago`)
class StorePaymentMethod {
  final String id;
  final String tiendaId;
  final String tipo; // pago_movil, transferencia, zelle, binance, paypal, zinli, efectivo, otro
  final String etiqueta;
  final String? titular;
  final String? cedulaRif;
  final String? banco;
  final String? telefono;
  final String? correoWallet;
  final String? numeroCuenta;
  final String? instrucciones;
  final bool visiblePublicamente;
  final bool activo;

  const StorePaymentMethod({
    this.id = '',
    required this.tiendaId,
    required this.tipo,
    required this.etiqueta,
    this.titular,
    this.cedulaRif,
    this.banco,
    this.telefono,
    this.correoWallet,
    this.numeroCuenta,
    this.instrucciones,
    this.visiblePublicamente = true,
    this.activo = true,
  });

  factory StorePaymentMethod.fromMap(Map<String, dynamic> map) {
    return StorePaymentMethod(
      id: map['id']?.toString() ?? '',
      tiendaId: map['tienda_id']?.toString() ?? '',
      tipo: map['tipo']?.toString() ?? 'otro',
      etiqueta: map['etiqueta']?.toString() ?? 'Método de pago',
      titular: map['titular']?.toString(),
      cedulaRif: map['cedula_rif']?.toString(),
      banco: map['banco']?.toString(),
      telefono: map['telefono']?.toString(),
      correoWallet: map['correo_wallet']?.toString(),
      numeroCuenta: map['numero_cuenta']?.toString(),
      instrucciones: map['instrucciones']?.toString(),
      visiblePublicamente: map['visible_publicamente'] != false,
      activo: map['activo'] != false,
    );
  }

  Map<String, dynamic> toMap() => {
        'tienda_id': tiendaId,
        'tipo': tipo,
        'etiqueta': etiqueta,
        'titular': titular,
        'cedula_rif': cedulaRif,
        'banco': banco,
        'telefono': telefono,
        'correo_wallet': correoWallet,
        'numero_cuenta': numeroCuenta,
        'instrucciones': instrucciones,
        'visible_publicamente': visiblePublicamente,
        'activo': activo,
      };

  /// Normaliza nombres de tipo de pago entre UI, IA y BD (`pago_movil`, `paypal`, `binance`, etc.)
  static String normalizePaymentType(String? raw) {
    final s = (raw ?? '')
        .toLowerCase()
        .replaceAll('ó', 'o')
        .replaceAll('í', 'i')
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('ú', 'u')
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (s.contains('pagomovil') || s == 'movil') return 'pago_movil';
    if (s.contains('transferencia')) return 'transferencia';
    if (s.contains('binance')) return 'binance';
    if (s.contains('paypal')) return 'paypal';
    if (s.contains('zelle')) return 'zelle';
    if (s.contains('zinli')) return 'zinli';
    if (s.contains('efectivo') || s.contains('divisa')) return 'efectivo';
    return s;
  }

  bool matchesPaymentType(String? uiPaymentType) {
    final target = normalizePaymentType(uiPaymentType);
    if (target.isEmpty) return false;
    return normalizePaymentType(tipo) == target ||
        normalizePaymentType(etiqueta).contains(target);
  }
}

/// Solicitud de dominio propio (`public.solicitudes_dominio`)
class DomainRequest {
  final String id;
  final String tiendaId;
  final String solicitanteId;
  final String dominioSolicitado;
  final String modalidad; // 'comprar_asistido' | 'conectar_propio'
  final String estado;
  final double? precioCotizadoUsd;
  final String? notasUsuario;
  final String? notasAdmin;
  final DateTime? createdAt;
  final String? nombreTienda;
  final String? slugTienda;

  const DomainRequest({
    required this.id,
    required this.tiendaId,
    required this.solicitanteId,
    required this.dominioSolicitado,
    required this.modalidad,
    required this.estado,
    this.precioCotizadoUsd,
    this.notasUsuario,
    this.notasAdmin,
    this.createdAt,
    this.nombreTienda,
    this.slugTienda,
  });

  factory DomainRequest.fromMap(Map<String, dynamic> map) {
    final storeMap = map['tiendas'] is Map
        ? Map<String, dynamic>.from(map['tiendas'] as Map)
        : null;
    return DomainRequest(
      id: map['id']?.toString() ?? '',
      tiendaId: map['tienda_id']?.toString() ?? '',
      solicitanteId: map['solicitante_id']?.toString() ?? '',
      dominioSolicitado: map['dominio_solicitado']?.toString() ?? '',
      modalidad: map['modalidad']?.toString() ?? 'conectar_propio',
      estado: map['estado']?.toString() ?? 'pendiente_cotizacion',
      precioCotizadoUsd: (map['precio_cotizado_usd'] as num?)?.toDouble(),
      notasUsuario: map['notas_usuario']?.toString(),
      notasAdmin: map['notas_admin']?.toString(),
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      nombreTienda: storeMap?['nombre']?.toString(),
      slugTienda: storeMap?['slug']?.toString(),
    );
  }
}
