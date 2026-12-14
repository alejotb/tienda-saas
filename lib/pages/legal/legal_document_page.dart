import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum LegalDocType { privacy, terms, security }

class LegalDocumentPage extends StatefulWidget {
  const LegalDocumentPage({
    super.key,
    required this.docType,
  });

  final LegalDocType docType;

  static const String privacyRouteName = 'privacidad';
  static const String privacyRoutePath = '/privacidad';

  static const String termsRouteName = 'terminos';
  static const String termsRoutePath = '/terminos';

  static const String securityRouteName = 'seguridad';
  static const String securityRoutePath = '/seguridad';

  @override
  State<LegalDocumentPage> createState() => _LegalDocumentPageState();
}

class _LegalDocumentPageState extends State<LegalDocumentPage> {
  late LegalDocType _activeType;

  @override
  void initState() {
    super.initState();
    _activeType = widget.docType;
  }

  String get _title {
    switch (_activeType) {
      case LegalDocType.privacy:
        return 'Política de Privacidad';
      case LegalDocType.terms:
        return 'Términos y Condiciones';
      case LegalDocType.security:
        return 'Política de Seguridad';
    }
  }

  List<_LegalSection> get _sections {
    switch (_activeType) {
      case LegalDocType.privacy:
        return const [
          _LegalSection(
            heading: '1. Información que recopilamos',
            bullets: [
              'Datos de cuenta y autenticación: nombre completo, correo electrónico, foto de perfil (si usas Google Sign-In) e ID de usuario.',
              'Datos de tiendas: nombre de tienda, slug/URL, logotipo, teléfono de contacto/WhatsApp, dirección física y catálogo publicado por el comerciante.',
              'Datos de pedidos y envíos: dirección de entrega, agencia de envío, historial de compras/apartados y comprobantes de pago cargados para verificación.',
              'Datos técnicos locales: preferencias de tema, carrito y tienda activa en tu navegador o dispositivo.',
            ],
          ),
          _LegalSection(
            heading: '2. Uso de Inicio de Sesión con Google (Google OAuth)',
            bullets: [
              'Si inicias sesión con Google, Bottekia solicita únicamente identidad básica (openid, email y profile) para crear o autenticar tu cuenta.',
              'No accedemos a tu Drive, Gmail, contactos ni calendario, y nunca vendemos tus datos a terceros.',
              'Puedes revocar el acceso desde tu Cuenta de Google o solicitar la eliminación de tu cuenta en cualquier momento.',
            ],
          ),
          _LegalSection(
            heading: '3. Finalidad y compartición de datos',
            bullets: [
              'Operar tu cuenta, procesar pedidos/apartados y enviar notificaciones de estado.',
              'Cuando compras en una tienda específica, tus datos de envío y pago se comparten únicamente con ese comercio para completar tu orden.',
              'Contacto para acceso, rectificación o eliminación de datos: soporte@bottekia.com.',
            ],
          ),
        ];
      case LegalDocType.terms:
        return const [
          _LegalSection(
            heading: '1. Naturaleza de Bottekia',
            bullets: [
              'Bottekia (https://bottekia.com) es una plataforma tecnológica SaaS donde cada comerciante crea y administra su propia tienda en línea bajo su nombre e identidad.',
              'Cada dueño de tienda es el único responsable legal de su inventario, precios, facturación, garantías y entregas.',
            ],
          ),
          _LegalSection(
            heading: '2. Qué se puede publicar y vender',
            bullets: [
              'Bienes físicos o digitales lícitos y de libre comercio (ropa, calzado, tecnología, hogar, alimentos, belleza, accesorios y servicios legales).',
              'Todas las publicaciones deben mostrar información real, precios claros y disponibilidad verificable.',
            ],
          ),
          _LegalSection(
            heading: '3. Artículos y actividades estrictamente prohibidos',
            bullets: [
              'Armas de fuego, municiones, explosivos o artículos bélicos.',
              'Drogas ilícitas, estupefacientes o medicamentos que requieran prescripción sin autorización sanitaria.',
              'Productos falsificados, réplicas no autorizadas, piratería o infracción de marcas y derechos de autor.',
              'Contenido sexual explícito, explotación o material que vulnere derechos de menores.',
              'Bienes robados, documentos oficiales falsos, fauna/flora protegida o cualquier artículo prohibido por la ley.',
              'Estafas financieras, suplantación de identidad o lavado de activos.',
            ],
          ),
          _LegalSection(
            heading: '4. Suspensión y pagos',
            bullets: [
              'Bottekia puede retirar publicaciones o suspender tiendas que incumplan estas normas sin previo aviso.',
              'Los pagos y apartados se realizan directamente entre comprador y comercio; la lectura automática de comprobantes es un apoyo sujeto a validación del vendedor.',
              'Reportes de abuso o consultas legales: soporte@bottekia.com.',
            ],
          ),
        ];
      case LegalDocType.security:
        return const [
          _LegalSection(
            heading: '1. Protección de comunicaciones y cuentas',
            bullets: [
              'Todas las comunicaciones en Bottekia viajan cifradas mediante HTTPS/TLS.',
              'Las sesiones utilizan tokens seguros y proveedores certificados (Google OAuth 2.0 y Supabase Auth), sin almacenar contraseñas en texto plano.',
            ],
          ),
          _LegalSection(
            heading: '2. Aislamiento multi-tienda y control de acceso',
            bullets: [
              'Cada tienda opera aislada por su identificador único y únicamente su titular autorizado puede gestionar productos, pedidos e integraciones.',
              'Las credenciales de integraciones externas se mantienen separadas del entorno público.',
            ],
          ),
          _LegalSection(
            heading: '3. Prevención de fraude y reporte de incidentes',
            bullets: [
              'Aplicamos controles de auditoría de inventario y verificación de comprobantes para prevenir manipulaciones.',
              'Si detectas una vulnerabilidad o actividad sospechosa, repórtala a soporte@bottekia.com.',
            ],
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);

    return Scaffold(
      backgroundColor: theme.primaryBackground,
      appBar: AppBar(
        backgroundColor: theme.secondaryBackground,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: theme.primaryText),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.goNamed('loginPage');
            }
          },
        ),
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6.0),
              child: Image.asset(
                'assets/images/bottekia_logo.png',
                width: 26.0,
                height: 26.0,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 8.0),
            Flexible(
              child: Text(
                'Bottekia · $_title',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 16.0,
                  color: theme.primaryText,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8.0,
                    runSpacing: 8.0,
                    children: [
                      _buildTabChip(
                        context,
                        label: 'Política de Privacidad',
                        icon: Icons.privacy_tip_outlined,
                        type: LegalDocType.privacy,
                      ),
                      _buildTabChip(
                        context,
                        label: 'Términos y Condiciones',
                        icon: Icons.gavel_rounded,
                        type: LegalDocType.terms,
                      ),
                      _buildTabChip(
                        context,
                        label: 'Política de Seguridad',
                        icon: Icons.shield_outlined,
                        type: LegalDocType.security,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16.0),
                  Container(
                    padding: const EdgeInsets.all(24.0),
                    decoration: BoxDecoration(
                      color: theme.secondaryBackground,
                      borderRadius: BorderRadius.circular(16.0),
                      border: Border.all(color: theme.alternate),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _title,
                          style: GoogleFonts.inter(
                            fontSize: 24.0,
                            fontWeight: FontWeight.w800,
                            color: theme.primaryText,
                          ),
                        ),
                        const SizedBox(height: 6.0),
                        Text(
                          'Última actualización: 14 de diciembre de 2026 · https://bottekia.com',
                          style: GoogleFonts.inter(
                            fontSize: 13.0,
                            color: theme.secondaryText,
                          ),
                        ),
                        const Divider(height: 28.0),
                        ..._sections.map((section) => Padding(
                              padding: const EdgeInsets.only(bottom: 20.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    section.heading,
                                    style: GoogleFonts.inter(
                                      fontSize: 16.0,
                                      fontWeight: FontWeight.w700,
                                      color: theme.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 8.0),
                                  ...section.bullets.map((b) => Padding(
                                        padding: const EdgeInsets.only(bottom: 6.0),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '•  ',
                                              style: TextStyle(
                                                color: theme.primary,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                b,
                                                style: GoogleFonts.inter(
                                                  fontSize: 14.0,
                                                  height: 1.5,
                                                  color: theme.primaryText,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabChip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required LegalDocType type,
  }) {
    final theme = FlutterFlowTheme.of(context);
    final selected = _activeType == type;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16.0,
        color: selected ? Colors.white : theme.secondaryText,
      ),
      label: Text(label),
      selected: selected,
      selectedColor: theme.primary,
      backgroundColor: theme.secondaryBackground,
      labelStyle: GoogleFonts.inter(
        fontSize: 13.0,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : theme.primaryText,
      ),
      side: BorderSide(color: selected ? theme.primary : theme.alternate),
      onSelected: (_) => setState(() => _activeType = type),
    );
  }
}

class _LegalSection {
  const _LegalSection({required this.heading, required this.bullets});
  final String heading;
  final List<String> bullets;
}
