import 'package:flutter/material.dart';
import 'package:baul_pandora/pages/administracion/components/admin_shell.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({
    super.key,
    this.initialSection = AdminSection.resumen,
  });

  final AdminSection initialSection;

  static String routeName = 'adminDashboard';
  static String routePath = '/adminDashboard';

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  @override
  Widget build(BuildContext context) {
    return AdminShell(initialSection: widget.initialSection);
  }
}
