import 'package:flutter/material.dart';
import 'package:baul_pandora/pages/administracion/components/admin_shell.dart';

class AdminAuditoriaPage extends StatelessWidget {
  const AdminAuditoriaPage({super.key});

  static String routeName = 'adminAuditoria';
  static String routePath = '/adminAuditoria';

  @override
  Widget build(BuildContext context) {
    return const AdminShell(initialSection: AdminSection.auditoria);
  }
}
