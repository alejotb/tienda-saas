import 'package:flutter/foundation.dart';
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
  final String estadoDominio; // 'sin_configurar', 'pendiente', 'conectado'
  final bool whatsappActivo;
  final bool whatsappConfirmado;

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
  });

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
      estadoDominio: map['estado_dominio']?.toString() ?? (map['dominio_personalizado'] != null ? 'conectado' : 'sin_configurar'),
      whatsappActivo: map['whatsapp_activo'] == true || (map['whatsapp_activo'] == null && hasPhone),
      whatsappConfirmado: map['whatsapp_confirmado'] == true,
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
      final maxDim = fileType == 'logo'
          ? ImageOptimizerService.logoMaxDimension
          : ImageOptimizerService.bannerMaxDimension;
      final optimized = await ImageOptimizerService.optimizeImage(
        fileBytes,
        fileName: fileName,
        maxDimension: maxDim,
      );
      final baseName = fileName.contains('.')
          ? fileName.substring(0, fileName.lastIndexOf('.'))
          : fileName;
      final path =
          '$storeSlug/${fileType}_${DateTime.now().millisecondsSinceEpoch}_$baseName.${optimized.extension}';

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

  /// Crea una nueva tienda y actualiza el usuario como dueño de la misma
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

    final cleanSlug = slug.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\-]'), '').trim();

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
    };

    final res = await SupaFlow.client
        .from('tiendas')
        .insert(storePayload)
        .select()
        .single();

    final store = StoreData.fromMap(res);

    // Asegurar que el usuario existe en tabla usuarios y asignarle rol, is_admin y tienda_id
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
        'rol': 'dueno_tienda',
      };
      if (userName != null && userName.toString().trim().isNotEmpty) {
        userMap['nombre_completo'] = userName.toString().trim();
      }

      await SupaFlow.client.from('usuarios').upsert(userMap);
    } catch (e) {
      debugPrint('Nota: Actualizando / creando usuario en tabla usuarios: $e');
    }

    return store;
  }

  /// Verifica si un slug de tienda ya está en uso
  Future<bool> isSlugAvailable(String slug) async {
    try {
      final cleanSlug = slug.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\-]'), '').trim();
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

  /// Obtiene todas las tiendas asociadas al usuario actual
  Future<List<StoreData>> getMyStores({String? userId}) async {
    final uid = userId ?? SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return [];

    try {
      final res = await SupaFlow.client
          .from('tiendas')
          .select()
          .eq('dueno_id', uid)
          .order('nombre', ascending: true);

      if (res is List) {
        return (res as List).map((map) => StoreData.fromMap(map as Map<String, dynamic>)).toList();
      }
      return [];
    } catch (e) {
      debugPrint('Error obteniendo tiendas del usuario: $e');
      return [];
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
      final stores = await getMyStores(userId: uid);
      final count = stores.length;

      final hasPro = stores.any((s) =>
          s.plan.toLowerCase() == 'pro' || s.plan.toLowerCase() == 'premium');

      if (hasPro || count < 2) {
        return StoreEligibility(
          canCreate: true,
          currentStoreCount: count,
          hasProPlan: hasPro,
        );
      }

      // Usuario Free con 2 o más tiendas ya creadas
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

  /// Obtiene la tienda activa asociada al usuario actual
  Future<StoreData?> getMyStore({String? userId}) async {
    final uid = userId ?? SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return null;

    try {
      final stores = await getMyStores(userId: uid);
      if (stores.isEmpty) return null;

      // Si hay un activeStoreId configurado en AppState y coincide con una de las tiendas del usuario
      // se devuelve esa tienda, de lo contrario la primera.
      return stores.first;
    } catch (e) {
      debugPrint('Error obteniendo la tienda del usuario: $e');
      return null;
    }
  }

  /// Cambia la tienda activa del comerciante y actualiza el tema global
  void switchActiveStore(StoreData store) {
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
      final cleanDomain = domain.toLowerCase().trim();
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
    try {
      await SupaFlow.client
          .from('tiendas')
          .update({'permite_invitados': allowGuests})
          .eq('id', storeId);
      return true;
    } catch (e) {
      debugPrint('Error al actualizar preferencia de invitados: $e');
      return false;
    }
  }

  /// Actualiza el plan de suscripción de la tienda (Free vs Pro)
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

  /// Configura o elimina el dominio personalizado de una tienda
  Future<bool> updateCustomDomain(
    String storeId,
    String? domain, {
    String status = 'conectado',
  }) async {
    try {
      final cleanDomain = domain?.toLowerCase().replaceAll('https://', '').replaceAll('http://', '').trim();
      final payload = {
        'dominio_personalizado': (cleanDomain != null && cleanDomain.isNotEmpty) ? cleanDomain : null,
        'estado_dominio': (cleanDomain != null && cleanDomain.isNotEmpty) ? status : 'sin_configurar',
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
