import 'package:flutter/material.dart';
import 'package:baul_pandora/pages/administracion/components/admin_shell.dart';

class AdminInventarioPage extends StatelessWidget {
  const AdminInventarioPage({super.key});

  static String routeName = 'adminInventario';
  static String routePath = '/adminInventario';

  @override
  Widget build(BuildContext context) {
    return const AdminShell(initialSection: AdminSection.productos);
  }
}
