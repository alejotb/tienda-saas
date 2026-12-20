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
      return false;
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
}
