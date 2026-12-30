import 'dart:async';
import 'package:flutter/material.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/team_service.dart';
import 'package:intl/intl.dart';

class AdminTeamView extends StatefulWidget {
  const AdminTeamView({super.key});

  @override
  State<AdminTeamView> createState() => _AdminTeamViewState();
}

class _AdminTeamViewState extends State<AdminTeamView> {
  bool _isLoading = true;
  StoreData? _store;
  List<StoreMember> _members = [];
  List<StoreInvitation> _invitations = [];

  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _isSearching = false;
  List<TeamUserSearchResult> _searchResults = [];
  String? _searchError;

  @override
  void initState() {
    super.initState();
    _loadTeamData();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTeamData() async {
    setState(() => _isLoading = true);
    try {
      final store = await StoreService.instance.getMyStore();
      _store = store;
      if (store != null) {
        final results = await Future.wait([
          TeamService.instance.getTeamMembers(store.id),
          TeamService.instance.getPendingInvitations(store.id),
        ]);
        _members = results[0] as List<StoreMember>;
        _invitations = results[1] as List<StoreInvitation>;
      }
    } catch (e) {
      debugPrint('Error cargando equipo de tienda: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    final trimmed = val.trim();
    if (trimmed.length < 3) {
      setState(() {
        _searchResults = [];
        _searchError = null;
        _isSearching = false;
      });
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 400), () async {
      if (!mounted || _store == null) return;
      setState(() {
        _isSearching = true;
        _searchError = null;
      });
      try {
        final res =
            await TeamService.instance.searchUsersForTeam(_store!.id, trimmed);
        if (!mounted) return;
        // Filtrar al dueño de la tienda de los resultados
        setState(() {
          _searchResults =
              res.where((u) => u.id != _store!.duenoId).toList();
          _isSearching = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _searchResults = [];
          _searchError = 'No se pudo completar la búsqueda: $e';
          _isSearching = false;
        });
      }
    });
  }

  Future<void> _openPermissionsDialog({
    TeamUserSearchResult? newUser,
    StoreMember? existingMember,
    String? inviteEmail,
  }) async {
    if (_store == null) return;

    final bool isEdit = existingMember != null;
    final bool isEmailInvite = inviteEmail != null && inviteEmail.isNotEmpty;

    String selectedRole = existingMember?.rolEtiqueta ?? 'cajero';
    Map<String, bool> permissions = existingMember != null
        ? Map<String, bool>.from(existingMember.permisos)
        : TeamService.permissionsForPreset(selectedRole);

    final canAddAdmin = TeamService.canAssignAdminRole(
      _members,
      _invitations,
      excludingMemberId: existingMember?.id,
    );

    bool isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setModalState) {
          final theme = FlutterFlowTheme.of(context);
          final bool adminBlocked =
              selectedRole == 'administrador' && !canAddAdmin;

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Text(
              isEdit
                  ? 'Permisos de ${existingMember.nombre}'
                  : isEmailInvite
                      ? 'Invitar a $inviteEmail'
                      : 'Agregar a ${newUser?.nombreCompleto ?? 'Colaborador'}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isEmailInvite)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: Colors.blue.withValues(alpha: 0.3)),
                        ),
                        child: const Text(
                          'Esta persona aún no tiene cuenta en Bottekia. Guardaremos su invitación y al registrarse con este correo recibirá automáticamente los permisos seleccionados.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    Text(
                      'Perfil rápido (Rol)',
                      style: theme.bodyMedium
                          .override(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: kRoleLabels.entries.map((entry) {
                        final isSelected = selectedRole == entry.key;
                        final disabledAdmin =
                            entry.key == 'administrador' && !canAddAdmin;
                        return ChoiceChip(
                          label: Text(
                            disabledAdmin
                                ? '${entry.value} (Límite 2/2)'
                                : entry.value,
                          ),
                          selected: isSelected,
                          onSelected: disabledAdmin
                              ? null
                              : (sel) {
                                  if (!sel) return;
                                  setModalState(() {
                                    selectedRole = entry.key;
                                    if (entry.key != 'personalizado') {
                                      permissions =
                                          TeamService.permissionsForPreset(
                                              entry.key);
                                    }
                                  });
                                },
                        );
                      }).toList(),
                    ),
                    if (adminBlocked) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Ya alcanzaste el máximo de 2 administradores adicionales por tienda. Elige otro rol (Cajero, Inventario, Despachador o Personalizado).',
                        style: TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),
                    Text(
                      'Permisos granulares',
                      style: theme.bodyMedium
                          .override(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    ...kAllPermissionKeys.map((key) {
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: permissions[key] == true,
                        title: Text(
                          kPermissionLabels[key] ?? key,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          kPermissionDescriptions[key] ?? '',
                          style: TextStyle(
                              fontSize: 11, color: theme.secondaryText),
                        ),
                        onChanged: (val) {
                          setModalState(() {
                            permissions[key] = val == true;
                            if (selectedRole != 'administrador') {
                              selectedRole = 'personalizado';
                            }
                          });
                        },
                      );
                    }),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                onPressed: (isSaving || adminBlocked)
                    ? null
                    : () async {
                        setModalState(() => isSaving = true);
                        try {
                          if (isEdit) {
                            await TeamService.instance.updateMemberPermissions(
                              memberId: existingMember.id,
                              storeId: _store!.id,
                              rolEtiqueta: selectedRole,
                              permisos: permissions,
                            );
                          } else if (isEmailInvite) {
                            await TeamService.instance.inviteByEmail(
                              storeId: _store!.id,
                              email: inviteEmail,
                              rolEtiqueta: selectedRole,
                              permisos: permissions,
                            );
                          } else if (newUser != null) {
                            await TeamService.instance.addOrUpdateMember(
                              storeId: _store!.id,
                              storeName: _store!.nombre,
                              userId: newUser.id,
                              rolEtiqueta: selectedRole,
                              permisos: permissions,
                            );
                          }

                          if (dialogCtx.mounted) {
                            Navigator.of(dialogCtx).pop();
                          }
                          _searchController.clear();
                          setState(() => _searchResults = []);
                          await _loadTeamData();
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isEdit
                                      ? 'Permisos actualizados correctamente.'
                                      : isEmailInvite
                                          ? 'Invitación creada para $inviteEmail.'
                                          : 'Colaborador agregado al equipo.',
                                ),
                                backgroundColor: const Color(0xFF16A34A),
                              ),
                            );
                          }
                        } catch (e) {
                          if (dialogCtx.mounted) {
                            ScaffoldMessenger.of(dialogCtx).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'No se pudo guardar: ${e.toString().replaceAll('Exception:', '').trim()}'),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        } finally {
                          if (dialogCtx.mounted) {
                            setModalState(() => isSaving = false);
                          }
                        }
                      },
                icon: isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  isEdit
                      ? 'Guardar cambios'
                      : isEmailInvite
                          ? 'Guardar invitación'
                          : 'Agregar al equipo',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmRemoveMember(StoreMember member) async {
    if (_store == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitar colaborador'),
        content: Text(
            '¿Deseas revocar el acceso de ${member.nombre} (${member.email}) a "${_store!.nombre}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Quitar acceso'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await TeamService.instance.removeMember(
        memberId: member.id,
        storeId: _store!.id,
      );
      await _loadTeamData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Acceso revocado correctamente.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al revocar: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_store == null) {
      return const Center(child: Text('No hay tienda activa seleccionada.'));
    }

    final canManageTeam = AppStateNotifier.instance.hasPermission('gestionar_equipo');
    if (!canManageTeam) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No tienes permisos para administrar el equipo de esta tienda.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final allocatedAdmins =
        TeamService.countAllocatedAdmins(_members, _invitations);
    final rawQuery = _searchController.text.trim();
    final canOfferEmailInvite = !_isSearching &&
        _searchResults.isEmpty &&
        TeamService.isValidEmail(rawQuery) &&
        !_invitations
            .any((i) => i.emailInvitado.toLowerCase() == rawQuery.toLowerCase()) &&
        !_members
            .any((m) => m.email.toLowerCase() == rawQuery.toLowerCase());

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
                      'Equipo y Permisos',
                      style: theme.headlineMedium.override(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Asigna cajeros, encargados de inventario, despachadores o hasta $kMaxStoreAdmins administradores.',
                      style: theme.bodySmall.override(color: theme.secondaryText),
                    ),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: (allocatedAdmins >= kMaxStoreAdmins
                            ? Colors.orange
                            : theme.primary)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: allocatedAdmins >= kMaxStoreAdmins
                          ? Colors.orange
                          : theme.primary,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 16,
                        color: allocatedAdmins >= kMaxStoreAdmins
                            ? Colors.orange
                            : theme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Admins: $allocatedAdmins / $kMaxStoreAdmins',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: allocatedAdmins >= kMaxStoreAdmins
                              ? Colors.orange.shade800
                              : theme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Buscador / Invitación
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
                  Text(
                    'Agregar o invitar colaborador',
                    style:
                        theme.titleMedium.override(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Busca por nombre o correo electrónico (mín. 3 letras). Si la persona aún no está registrada, ingresa su correo completo para dejarle una invitación.',
                    style: theme.bodySmall.override(
                      color: theme.secondaryText,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Ej: Maria Perez o cajero@correo.com',
                      prefixIcon: const Icon(Icons.person_search_rounded),
                      suffixIcon: _isSearching
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : (_searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchChanged('');
                                  },
                                )
                              : null),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: theme.primaryBackground,
                    ),
                  ),
                  if (_searchError != null) ...[
                    const SizedBox(height: 8),
                    Text(_searchError!,
                        style: const TextStyle(color: Colors.red, fontSize: 12)),
                  ],
                  if (_searchResults.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ..._searchResults.map((u) {
                      final alreadyMember =
                          _members.any((m) => m.usuarioId == u.id);
                      final avatar =
                          bottekiaImageProvider(u.photoPath, maxWidth: 100);
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        leading: CircleAvatar(
                          backgroundImage: avatar,
                          child: avatar == null
                              ? Text(u.nombreCompleto.isNotEmpty
                                  ? u.nombreCompleto[0].toUpperCase()
                                  : 'U')
                              : null,
                        ),
                        title: Text(u.nombreCompleto,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(u.email,
                            style: const TextStyle(fontSize: 12)),
                        trailing: alreadyMember
                            ? const Chip(
                                label: Text('Ya en equipo',
                                    style: TextStyle(fontSize: 11)),
                              )
                            : ElevatedButton.icon(
                                onPressed: () =>
                                    _openPermissionsDialog(newUser: u),
                                icon: const Icon(Icons.person_add_rounded,
                                    size: 16),
                                label: const Text('Asignar'),
                              ),
                      );
                    }),
                  ],
                  if (canOfferEmailInvite) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.primary.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: theme.primary.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.mail_outline_rounded,
                              color: theme.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '"$rawQuery" aún no tiene cuenta en Bottekia. Puedes enviarle una invitación con permisos preasignados.',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () =>
                                _openPermissionsDialog(inviteEmail: rawQuery),
                            child: const Text('Invitar'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Lista de miembros activos
            Text(
              'Colaboradores activos (${_members.length})',
              style: theme.titleLarge.override(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (_members.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: theme.secondaryBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.alternate),
                ),
                child: Column(
                  children: [
                    Icon(Icons.groups_outlined,
                        size: 40, color: theme.secondaryText),
                    const SizedBox(height: 8),
                    const Text(
                      'Aún no has agregado colaboradores.',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Puedes añadir cajeros para confirmar pagos sin darles acceso al resto de la tienda.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: theme.secondaryText),
                    ),
                  ],
                ),
              )
            else
              ..._members.map((member) {
                final avatar =
                    bottekiaImageProvider(member.photoPath, maxWidth: 100);
                final activePermLabels = member.permisos.entries
                    .where((e) => e.value)
                    .map((e) => kPermissionLabels[e.key] ?? e.key)
                    .toList();

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.secondaryBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.alternate),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundImage: avatar,
                            child: avatar == null
                                ? Text(member.nombre.isNotEmpty
                                    ? member.nombre[0].toUpperCase()
                                    : 'C')
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      member.nombre,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: (member.isAdminRole
                                                ? Colors.purple
                                                : theme.primary)
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        kRoleLabels[member.rolEtiqueta] ??
                                            member.rolEtiqueta,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: member.isAdminRole
                                              ? Colors.purple
                                              : theme.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  member.email,
                                  style: TextStyle(
                                      fontSize: 12, color: theme.secondaryText),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Editar permisos',
                            icon: const Icon(Icons.tune_rounded),
                            onPressed: () =>
                                _openPermissionsDialog(existingMember: member),
                          ),
                          IconButton(
                            tooltip: 'Quitar del equipo',
                            icon: const Icon(Icons.person_remove_outlined,
                                color: Colors.redAccent),
                            onPressed: () => _confirmRemoveMember(member),
                          ),
                        ],
                      ),
                      if (activePermLabels.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: activePermLabels
                              .map((label) => Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: theme.primaryBackground,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: theme.alternate),
                                    ),
                                    child: Text(label,
                                        style: const TextStyle(fontSize: 11)),
                                  ))
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                );
              }),

            // Invitaciones pendientes
            if (_invitations.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Invitaciones pendientes (${_invitations.length})',
                style: theme.titleLarge.override(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ..._invitations.map((inv) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.secondaryBackground,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.mark_email_unread_outlined,
                            color: Colors.orange),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                inv.emailInvitado,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'Rol: ${kRoleLabels[inv.rolEtiqueta] ?? inv.rolEtiqueta}${inv.createdAt != null ? ' • ${DateFormat('dd/MM/yyyy').format(inv.createdAt!.toLocal())}' : ''}',
                                style: TextStyle(
                                    fontSize: 12, color: theme.secondaryText),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            await TeamService.instance.revokeInvitation(
                              invitationId: inv.id,
                              storeId: _store!.id,
                            );
                            await _loadTeamData();
                          },
                          icon: const Icon(Icons.cancel_outlined,
                              size: 16, color: Colors.red),
                          label: const Text('Revocar',
                              style: TextStyle(color: Colors.red)),
                        ),
                      ],
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }
}
