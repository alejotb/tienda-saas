import 'dart:async';
import 'package:flutter/material.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/custom_functions.dart' as functions;
import 'package:intl/intl.dart';

class _UsersDirectoryPayload {
  const _UsersDirectoryPayload({
    required this.users,
    required this.spentByUserId,
  });

  final List<UsuariosRow> users;
  final Map<String, double> spentByUserId;
}

class AdminUsersView extends StatefulWidget {
  const AdminUsersView({super.key});

  @override
  State<AdminUsersView> createState() => _AdminUsersViewState();
}

class _AdminUsersViewState extends State<AdminUsersView> {
  String _searchQuery = '';
  Timer? _searchDebounce;
  Future<_UsersDirectoryPayload>? _usersFuture;

  @override
  void initState() {
    super.initState();
    _usersFuture = _loadUsersAndTotals();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      final trimmed = val.trim();
      if (trimmed == _searchQuery) return;
      setState(() {
        _searchQuery = trimmed;
        _usersFuture = _loadUsersAndTotals();
      });
    });
  }

  Future<_UsersDirectoryPayload> _loadUsersAndTotals() async {
    final safeQuery = functions.sanitizePostgrestSearch(_searchQuery);
    final users = await UsuariosTable().queryRows(
      queryFn: (q) {
        if (safeQuery.isNotEmpty) {
          q = q.or(
              'nombre_completo.ilike.%$safeQuery%,email.ilike.%$safeQuery%');
        }
        return q.order('created_at', ascending: false);
      },
      limit: 100,
    );

    final spentByUserId = <String, double>{};
    final activeStoreId = FFAppState().activeStoreId.trim();
    if (users.isNotEmpty && activeStoreId.isNotEmpty) {
      final userIds = users.map((u) => u.id).toList();
      final pedidosRes = await SupaFlow.client
          .from('pedidos')
          .select('cliente_id, total_price')
          .eq('tienda_id', activeStoreId)
          .inFilter('cliente_id', userIds)
          .inFilter('status', ['pagado', 'confirmado', 'completado']);

      for (final raw in (pedidosRes as List<dynamic>)) {
        final map = raw as Map<String, dynamic>;
        final uid = map['cliente_id']?.toString();
        if (uid == null || uid.isEmpty) continue;
        final amount = (map['total_price'] as num?)?.toDouble() ?? 0.0;
        spentByUserId[uid] = (spentByUserId[uid] ?? 0.0) + amount;
      }
    }

    return _UsersDirectoryPayload(
      users: users,
      spentByUserId: spentByUserId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Directorio de Usuarios',
            style: FlutterFlowTheme.of(context).headlineMedium.override(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 24),

          // Search Bar (con debounce de 400ms)
          TextField(
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Buscar usuario por nombre o email...',
              prefixIcon: const Icon(Icons.search),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: FlutterFlowTheme.of(context).secondaryBackground,
            ),
          ),
          const SizedBox(height: 24),

          // Users Table
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: FlutterFlowTheme.of(context).secondaryBackground,
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: FlutterFlowTheme.of(context).alternate),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildUsersTable(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsersTable() {
    return FutureBuilder<_UsersDirectoryPayload>(
      future: _usersFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting ||
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final payload = snapshot.data!;
        final users = payload.users;
        if (users.isEmpty) {
          return const Center(child: Text('No se encontraron usuarios'));
        }

        return Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: FlutterFlowTheme.of(context).primaryBackground,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Usuario',
                      style: FlutterFlowTheme.of(context)
                          .titleSmall
                          .override(fontWeight: FontWeight.bold)),
                  Text('Fecha Registro',
                      style: FlutterFlowTheme.of(context)
                          .titleSmall
                          .override(fontWeight: FontWeight.bold)),
                  Text('Total Gastado',
                      style: FlutterFlowTheme.of(context)
                          .titleSmall
                          .override(fontWeight: FontWeight.bold)),
                  Text('Acciones',
                      style: FlutterFlowTheme.of(context)
                          .titleSmall
                          .override(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: users.length,
                separatorBuilder: (context, index) =>
                    Divider(color: FlutterFlowTheme.of(context).alternate),
                itemBuilder: (context, index) {
                  final user = users[index];
                  return UserTableRow(
                    user: user,
                    totalSpent: payload.spentByUserId[user.id] ?? 0.0,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class UserTableRow extends StatelessWidget {
  final UsuariosRow user;
  final double totalSpent;

  const UserTableRow({
    super.key,
    required this.user,
    required this.totalSpent,
  });

  @override
  Widget build(BuildContext context) {
    final trimmedName = (user.nombre ?? '').trim();
    final initial = trimmedName.isNotEmpty ? trimmedName[0].toUpperCase() : 'U';
    final avatarProvider = bottekiaImageProvider(user.photoPath, maxWidth: 120);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Usuario (Avatar + Info)
          Expanded(
            flex: 3,
            child: Row(
              children: [
                CircleAvatar(
                  backgroundImage: avatarProvider,
                  child: avatarProvider == null ? Text(initial) : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trimmedName.isNotEmpty ? trimmedName : 'Sin nombre',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FlutterFlowTheme.of(context)
                            .bodyMedium
                            .override(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        user.email ?? 'Sin email',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FlutterFlowTheme.of(context).bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Fecha de Registro
          Expanded(
            flex: 1,
            child: Text(
              DateFormat('dd/MM/yyyy').format(user.createdAt),
              textAlign: TextAlign.center,
              style: FlutterFlowTheme.of(context).bodySmall,
            ),
          ),
          // Total Gastado (precalculado en batch)
          Expanded(
            flex: 1,
            child: Text(
              '\$${totalSpent.toStringAsFixed(2)}',
              textAlign: TextAlign.center,
              style: FlutterFlowTheme.of(context)
                  .bodyMedium
                  .override(fontWeight: FontWeight.w600),
            ),
          ),
          // Acciones
          Expanded(
            flex: 1,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  icon: const Icon(Icons.visibility_outlined, size: 20),
                  tooltip: 'Ver resumen',
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(
                              'Cliente: ${trimmedName.isNotEmpty ? trimmedName : user.email ?? 'Sin nombre'}')),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
