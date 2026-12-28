import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/auth/supabase_auth/auth_util.dart';

class NotificationService {
  static final NotificationService instance = NotificationService._internal();
  NotificationService._internal();

  /// Contador reactivo único de notificaciones no leídas para el usuario activo.
  /// Evita abrir múltiples streams Realtime sin filtro por cada rebuild de UI.
  final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  StreamSubscription<List<Map<String, dynamic>>>? _unreadSub;
  String? _listeningUserId;

  String? get listeningUserId => _listeningUserId;

  /// Sincroniza el listener Realtime único con el usuario autenticado actual.
  /// Si [userId] es nulo o vacío, cierra la suscripción inmediatamente.
  void syncForUser(String? userId) {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) {
      stopListening();
      return;
    }
    if (_listeningUserId == trimmed && _unreadSub != null) {
      return;
    }
    startListening(trimmed);
  }

  /// Abre una única suscripción Realtime filtrada en servidor por `user_id`.
  void startListening(String userId) {
    final trimmed = userId.trim();
    if (trimmed.isEmpty) {
      stopListening();
      return;
    }
    stopListening();
    if (!SupaFlow.isConfigured) {
      return;
    }
    _listeningUserId = trimmed;
    try {
      _unreadSub = SupaFlow.client
          .from('notificaciones_usuario')
          .stream(primaryKey: ['id'])
          .eq('user_id', trimmed)
          .listen(
            (event) {
              unreadCountNotifier.value =
                  event.where((n) => n['leido'] == false).length;
            },
            onError: (Object e) {
              debugPrint('Nota: Stream de notificaciones no disponible: $e');
            },
          );
    } catch (e) {
      debugPrint('Nota: Error iniciando stream de notificaciones: $e');
      _listeningUserId = null;
    }
  }

  /// Cancela la suscripción Realtime activa y reinicia el contador.
  void stopListening() {
    _unreadSub?.cancel();
    _unreadSub = null;
    _listeningUserId = null;
    unreadCountNotifier.value = 0;
  }

  /// Envía una notificación creando el registro en ambas tablas.
  Future<void> send(List<String> userIds, String title, String message,
      {String type = 'sistema',
      String? link,
      Map<String, dynamic>? metadata}) async {
    try {
      // 1. Insertar en notificaciones_base
      final baseResponse = await SupaFlow.client
          .from('notificaciones_base')
          .insert({
            'titulo': title,
            'mensaje': message,
            'tipo': type,
            'link': link,
            'metadata_accion': metadata,
          })
          .select('id')
          .single();

      final notificationId = baseResponse['id'];

      // 2. Insertar en notificaciones_usuario para cada usuario
      final List<Map<String, dynamic>> userNotifications = userIds
          .map((userId) => {
                'notification_id': notificationId,
                'user_id': userId,
                'leido': false,
              })
          .toList();

      await SupaFlow.client
          .from('notificaciones_usuario')
          .insert(userNotifications);
    } catch (e) {
      debugPrint('Error sending notification: $e');
    }
  }

  /// Obtiene notificaciones no leídas haciendo JOIN con notificaciones_base.
  Future<List<Map<String, dynamic>>> getUnreadNotifications() async {
    if (!loggedIn) return [];
    try {
      final response = await SupaFlow.client
          .from('notificaciones_usuario')
          .select('id, leido, fecha_creacion, notificaciones_base!inner(*)')
          .eq('user_id', currentUserUid)
          .eq('leido', false)
          .order('fecha_creacion', ascending: false)
          .limit(50);

      return (response as List<dynamic>).map((n) {
        final map = n as Map<String, dynamic>;
        final base = map['notificaciones_base'] as Map<String, dynamic>;
        return <String, dynamic>{
          ...base,
          'leido': map['leido'],
          'rel_id': map['id']
        };
      }).toList();
    } catch (e) {
      debugPrint('Error fetching unread notifications: $e');
      return [];
    }
  }

  /// Fetches recent notifications for the current user (paginated cap = 50).
  Future<List<Map<String, dynamic>>> getAllNotifications() async {
    if (!loggedIn) return [];
    try {
      final response = await SupaFlow.client
          .from('notificaciones_usuario')
          .select('id, leido, fecha_creacion, notificaciones_base!inner(*)')
          .eq('user_id', currentUserUid)
          .order('fecha_creacion', ascending: false)
          .limit(50);

      return (response as List<dynamic>).map((n) {
        final map = n as Map<String, dynamic>;
        final base = map['notificaciones_base'] as Map<String, dynamic>;
        return <String, dynamic>{
          ...base,
          'leido': map['leido'],
          'rel_id': map['id']
        };
      }).toList();
    } catch (e) {
      debugPrint('Error fetching all notifications: $e');
      return [];
    }
  }

  /// Marca una notificación como leída (en notificaciones_usuario).
  Future<void> markNotificationAsRead(String relId) async {
    try {
      await SupaFlow.client
          .from('notificaciones_usuario')
          .update({
            'leido': true,
            'fecha_lectura': DateTime.now().toIso8601String()
          })
          .eq('id', relId)
          .eq('user_id', currentUserUid);
      if (unreadCountNotifier.value > 0) {
        unreadCountNotifier.value = unreadCountNotifier.value - 1;
      }
    } catch (e) {
      debugPrint('Error marking notification as read: $e');
    }
  }

  /// Marca todas las notificaciones como leídas para el usuario actual.
  Future<void> markAllAsRead() async {
    if (!loggedIn) return;
    try {
      await SupaFlow.client
          .from('notificaciones_usuario')
          .update({
            'leido': true,
            'fecha_lectura': DateTime.now().toIso8601String()
          })
          .eq('user_id', currentUserUid)
          .eq('leido', false);
      unreadCountNotifier.value = 0;
    } catch (e) {
      debugPrint('Error marking all as read: $e');
    }
  }

  /// Returns a server-filtered stream of unread notification count for the current user.
  /// Prefer listening to [unreadCountNotifier] to avoid opening duplicate streams on rebuild.
  Stream<int> getUnreadCountStream() {
    if (!loggedIn || currentUserUid.isEmpty || !SupaFlow.isConfigured) {
      return Stream.value(0);
    }
    try {
      return SupaFlow.client
          .from('notificaciones_usuario')
          .stream(primaryKey: ['id'])
          .eq('user_id', currentUserUid)
          .map((event) => event.where((n) => n['leido'] == false).length)
          .handleError((e) {
            debugPrint('Nota: Stream de notificaciones no disponible: $e');
            return 0;
          });
    } catch (e) {
      debugPrint('Nota: Error iniciando stream de notificaciones: $e');
      return Stream.value(0);
    }
  }
}
