import 'package:flutter/material.dart';
import 'package:baul_pandora/pages/administracion/components/admin_shell.dart';

class AdminIntegracionesPage extends StatelessWidget {
  const AdminIntegracionesPage({super.key});

  static String routeName = 'adminIntegraciones';
  static String routePath = '/adminIntegraciones';

  @override
  Widget build(BuildContext context) {
    return const AdminShell(initialSection: AdminSection.integraciones);
  }
}
