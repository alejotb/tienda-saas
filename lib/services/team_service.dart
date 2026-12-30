import 'package:flutter/foundation.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/services/notification_service.dart';

/// Límite de administradores adicionales permitidos por tienda (reforzado también en SQL).
const int kMaxStoreAdmins = 2;

/// Claves oficiales de permisos granulares (sincronizadas con `public.tienda_miembros.permisos`).
const List<String> kAllPermissionKeys = [
  'confirmar_pagos',
  'gestionar_despachos',
  'gestionar_productos',
  'ver_metricas',
  'gestionar_pagos_config',
  'gestionar_equipo',
  'configurar_tienda',
];

const Map<String, String> kPermissionLabels = {
  'confirmar_pagos': 'Confirmar / Rechazar Pagos',
  'gestionar_despachos': 'Gestionar Despachos y Envíos',
  'gestionar_productos': 'Productos, Categorías y Stock',
  'ver_metricas': 'Ver Ventas y Métricas',
  'gestionar_pagos_config': 'Editar Métodos de Pago Privados',
  'gestionar_equipo': 'Administrar Equipo e Invitaciones',
  'configurar_tienda': 'Branding, Portada y Módulos',
};

const Map<String, String> kPermissionDescriptions = {
  'confirmar_pagos': 'Permite verificar comprobantes, aprobar o rechazar pagos y hacer cuadre de caja.',
  'gestionar_despachos': 'Permite cambiar estados de envío y cargar números de guía.',
  'gestionar_productos': 'Permite crear, editar precios, ajustar inventario e importar productos.',
  'ver_metricas': 'Permite ver el resumen financiero de ventas y pedidos.',
  'gestionar_pagos_config': 'Permite agregar o modificar cuentas bancarias, Pago Móvil, Zelle o Binance.',
  'gestionar_equipo': 'Permite invitar colaboradores y modificar sus permisos.',
  'configurar_tienda': 'Permite editar logo, banner, colores, portada y módulos de la tienda.',
};

const Map<String, String> kRoleLabels = {
  'administrador': 'Administrador',
  'cajero': 'Cajero / Pagos',
  'inventario': 'Inventario',
  'despachador': 'Despachador',
  'personalizado': 'Personalizado',
};

class StoreMember {
  final String id;
  final String tiendaId;
  final String usuarioId;
  final String rolEtiqueta;
  final Map<String, bool> permisos;
  final bool activo;
  final String nombre;
  final String email;
  final String? photoPath;
  final DateTime? createdAt;

  const StoreMember({
    required this.id,
    required this.tiendaId,
    required this.usuarioId,
    required this.rolEtiqueta,
    required this.permisos,
    required this.activo,
    required this.nombre,
    required this.email,
    this.photoPath,
    this.createdAt,
  });

  bool get isAdminRole => rolEtiqueta == 'administrador';

  factory StoreMember.fromMap(Map<String, dynamic> map) {
    final userMap = map['usuarios'] is Map
        ? Map<String, dynamic>.from(map['usuarios'] as Map)
        : <String, dynamic>{};
    final rawPerms = map['permisos'] is Map
        ? Map<String, dynamic>.from(map['permisos'] as Map)
        : <String, dynamic>{};
    final normalizedPerms = <String, bool>{
      for (final key in kAllPermissionKeys) key: rawPerms[key] == true,
    };

    return StoreMember(
      id: map['id']?.toString() ?? '',
      tiendaId: map['tienda_id']?.toString() ?? '',
      usuarioId: map['usuario_id']?.toString() ?? '',
      rolEtiqueta: map['rol_etiqueta']?.toString() ?? 'cajero',
      permisos: normalizedPerms,
      activo: map['activo'] != false,
      nombre: userMap['nombre_completo']?.toString().trim().isNotEmpty == true
          ? userMap['nombre_completo'].toString()
          : (userMap['email']?.toString() ?? 'Colaborador'),
      email: userMap['email']?.toString() ?? '',
      photoPath: userMap['photo_path']?.toString(),
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
    );
  }
}

class StoreInvitation {
  final String id;
  final String tiendaId;
  final String emailInvitado;
  final String rolEtiqueta;
  final Map<String, bool> permisos;
  final String estado;
  final DateTime? createdAt;

  const StoreInvitation({
    required this.id,
    required this.tiendaId,
    required this.emailInvitado,
    required this.rolEtiqueta,
    required this.permisos,
    required this.estado,
    this.createdAt,
  });

  bool get isAdminRole => rolEtiqueta == 'administrador';

  factory StoreInvitation.fromMap(Map<String, dynamic> map) {
    final rawPerms = map['permisos'] is Map
        ? Map<String, dynamic>.from(map['permisos'] as Map)
        : <String, dynamic>{};
    final normalizedPerms = <String, bool>{
      for (final key in kAllPermissionKeys) key: rawPerms[key] == true,
    };
    return StoreInvitation(
      id: map['id']?.toString() ?? '',
      tiendaId: map['tienda_id']?.toString() ?? '',
      emailInvitado: map['email_invitado']?.toString() ?? '',
      rolEtiqueta: map['rol_etiqueta']?.toString() ?? 'cajero',
      permisos: normalizedPerms,
      estado: map['estado']?.toString() ?? 'pendiente',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
    );
  }
}

class TeamUserSearchResult {
  final String id;
  final String nombreCompleto;
  final String email;
  final String? photoPath;

  const TeamUserSearchResult({
    required this.id,
    required this.nombreCompleto,
    required this.email,
    this.photoPath,
  });

  factory TeamUserSearchResult.fromMap(Map<String, dynamic> map) {
    return TeamUserSearchResult(
      id: map['id']?.toString() ?? '',
      nombreCompleto: map['nombre_completo']?.toString() ?? 'Usuario',
      email: map['email']?.toString() ?? '',
      photoPath: map['photo_path']?.toString(),
    );
  }
}

class TeamService {
  static final TeamService instance = TeamService._internal();
  TeamService._internal();

  /// Devuelve el mapa de permisos predeterminados para cada rol rápido.
  static Map<String, bool> permissionsForPreset(String rolEtiqueta) {
    switch (rolEtiqueta) {
      case 'administrador':
        return {
          'confirmar_pagos': true,
          'gestionar_despachos': true,
          'gestionar_productos': true,
          'ver_metricas': true,
          'gestionar_pagos_config': true,
          'gestionar_equipo': true,
          'configurar_tienda': true,
        };
      case 'cajero':
        return {
          'confirmar_pagos': true,
          'gestionar_despachos': false,
          'gestionar_productos': false,
          'ver_metricas': true,
          'gestionar_pagos_config': false,
          'gestionar_equipo': false,
          'configurar_tienda': false,
        };
      case 'inventario':
        return {
          'confirmar_pagos': false,
          'gestionar_despachos': false,
          'gestionar_productos': true,
          'ver_metricas': false,
          'gestionar_pagos_config': false,
          'gestionar_equipo': false,
          'configurar_tienda': false,
        };
      case 'despachador':
        return {
          'confirmar_pagos': false,
          'gestionar_despachos': true,
          'gestionar_productos': false,
          'ver_metricas': false,
          'gestionar_pagos_config': false,
          'gestionar_equipo': false,
          'configurar_tienda': false,
        };
      default:
        return {for (final key in kAllPermissionKeys) key: false};
    }
  }

  /// Cuenta cuántos administradores activos + invitaciones pendientes como administrador tiene la tienda.
  static int countAllocatedAdmins(
    List<StoreMember> members,
    List<StoreInvitation> pendingInvites, {
    String? excludingMemberId,
  }) {
    final activeAdmins = members
        .where((m) =>
            m.activo &&
            m.isAdminRole &&
            (excludingMemberId == null || m.id != excludingMemberId))
        .length;
    final invitedAdmins = pendingInvites
        .where((i) => i.estado == 'pendiente' && i.isAdminRole)
        .length;
    return activeAdmins + invitedAdmins;
  }

  /// Verifica si aún hay cupo para asignar el rol `administrador` (máximo 2 por tienda).
  static bool canAssignAdminRole(
    List<StoreMember> members,
    List<StoreInvitation> pendingInvites, {
    String? excludingMemberId,
  }) {
    return countAllocatedAdmins(
          members,
          pendingInvites,
          excludingMemberId: excludingMemberId,
        ) <
        kMaxStoreAdmins;
  }

  static bool isValidEmail(String raw) {
    final trimmed = raw.trim();
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
  }

  /// Obtiene la lista de miembros activos de la tienda con sus datos de usuario.
  Future<List<StoreMember>> getTeamMembers(String storeId) async {
    if (storeId.trim().isEmpty) return [];
    try {
      final res = await SupaFlow.client
          .from('tienda_miembros')
          .select('*, usuarios(nombre_completo, email, photo_path)')
          .eq('tienda_id', storeId)
          .eq('activo', true)
          .order('created_at', ascending: true);
      return (res as List<dynamic>)
          .map((e) => StoreMember.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error obteniendo miembros del equipo: $e');
      return [];
    }
  }

  /// Obtiene las invitaciones pendientes enviadas por la tienda.
  Future<List<StoreInvitation>> getPendingInvitations(String storeId) async {
    if (storeId.trim().isEmpty) return [];
    try {
      final res = await SupaFlow.client
          .from('tienda_invitaciones')
          .select()
          .eq('tienda_id', storeId)
          .eq('estado', 'pendiente')
          .order('created_at', ascending: false);
      return (res as List<dynamic>)
          .map((e) =>
              StoreInvitation.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error obteniendo invitaciones pendientes: $e');
      return [];
    }
  }

  /// Busca usuarios registrados por nombre o correo usando el RPC seguro `buscar_usuario_para_equipo`.
  Future<List<TeamUserSearchResult>> searchUsersForTeam(
    String storeId,
    String query,
  ) async {
    final trimmed = query.trim();
    if (storeId.trim().isEmpty || trimmed.length < 3) return [];
    try {
      final res = await SupaFlow.client.rpc(
        'buscar_usuario_para_equipo',
        params: {
          'p_tienda_id': storeId,
          'p_termino': trimmed,
        },
      );
      if (res is List) {
        return res
            .map((e) =>
                TeamUserSearchResult.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('Error buscando usuarios para equipo: $e');
      rethrow;
    }
  }

  /// Agrega (o reactiva) un usuario ya registrado como colaborador de la tienda.
  Future<void> addOrUpdateMember({
    required String storeId,
    required String storeName,
    required String userId,
    required String rolEtiqueta,
    required Map<String, bool> permisos,
  }) async {
    await SupaFlow.client.from('tienda_miembros').upsert(
      {
        'tienda_id': storeId,
        'usuario_id': userId,
        'rol_etiqueta': rolEtiqueta,
        'permisos': permisos,
        'activo': true,
      },
      onConflict: 'tienda_id, usuario_id',
    );

    final roleName = kRoleLabels[rolEtiqueta] ?? rolEtiqueta;
    await NotificationService.instance.send(
      [userId],
      'Te agregaron al equipo de $storeName',
      'Ahora tienes acceso con el rol de $roleName. Ya puedes entrar al Panel de Control.',
      type: 'equipo',
      link: '/adminDashboard',
    );
  }

  /// Actualiza rol y permisos de un miembro existente.
  Future<void> updateMemberPermissions({
    required String memberId,
    required String storeId,
    required String rolEtiqueta,
    required Map<String, bool> permisos,
  }) async {
    await SupaFlow.client
        .from('tienda_miembros')
        .update({
          'rol_etiqueta': rolEtiqueta,
          'permisos': permisos,
        })
        .eq('id', memberId)
        .eq('tienda_id', storeId);
  }

  /// Elimina a un colaborador del equipo de la tienda.
  Future<void> removeMember({
    required String memberId,
    required String storeId,
  }) async {
    await SupaFlow.client
        .from('tienda_miembros')
        .delete()
        .eq('id', memberId)
        .eq('tienda_id', storeId);
  }

  /// Crea una invitación por correo para un colaborador que aún no tiene cuenta en Bottekia.
  /// Al registrarse y confirmar su correo, el trigger SQL lo vincula automáticamente.
  Future<void> inviteByEmail({
    required String storeId,
    required String email,
    required String rolEtiqueta,
    required Map<String, bool> permisos,
  }) async {
    final uid = SupaFlow.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) {
      throw Exception('Debes iniciar sesión para invitar colaboradores.');
    }
    final cleanEmail = email.trim().toLowerCase();
    if (!isValidEmail(cleanEmail)) {
      throw Exception('Ingresa un correo electrónico válido.');
    }

    await SupaFlow.client.from('tienda_invitaciones').insert({
      'tienda_id': storeId,
      'email_invitado': cleanEmail,
      'rol_etiqueta': rolEtiqueta,
      'permisos': permisos,
      'estado': 'pendiente',
      'invitado_por': uid,
    });
  }

  /// Revoca una invitación pendiente.
  Future<void> revokeInvitation({
    required String invitationId,
    required String storeId,
  }) async {
    await SupaFlow.client
        .from('tienda_invitaciones')
        .update({'estado': 'revocada'})
        .eq('id', invitationId)
        .eq('tienda_id', storeId);
  }
}
