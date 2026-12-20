import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_widgets.dart';

class ResetPasswordWidget extends StatefulWidget {
  const ResetPasswordWidget({super.key});

  static String routeName = 'resetPassword';
  static String routePath = '/reset-password';

  @override
  State<ResetPasswordWidget> createState() => _ResetPasswordWidgetState();
}

class _ResetPasswordWidgetState extends State<ResetPasswordWidget> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  bool _completed = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submitNewPassword() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final session = SupaFlow.client.auth.currentSession;
    if (session == null) {
      setState(() {
        _errorMessage =
            'El enlace de recuperación ha expirado o no es válido. Solicita uno nuevo.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await SupaFlow.client.auth.updateUser(
        UserAttributes(password: _passwordController.text),
      );
      if (mounted) {
        setState(() => _completed = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('¡Tu contraseña ha sido actualizada correctamente!'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.message.toLowerCase().contains('same')
              ? 'La nueva contraseña debe ser diferente a la anterior.'
              : 'No se pudo actualizar la contraseña: ${e.message}';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'Ocurrió un error al actualizar tu contraseña. Intenta nuevamente.';
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final hasSession = SupaFlow.client.auth.currentSession != null;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: theme.primaryBackground,
        appBar: AppBar(
          backgroundColor: theme.secondaryBackground,
          elevation: 0.5,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: theme.primaryText),
            onPressed: () => context.goNamed('loginPage'),
          ),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(
                  'assets/images/bottekia_logo.png',
                  width: 26,
                  height: 26,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Restablecer contraseña',
                style: theme.titleMedium.override(
                  font: GoogleFonts.interTight(fontWeight: FontWeight.w700),
                  color: theme.primaryText,
                  letterSpacing: 0.0,
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: theme.secondaryBackground,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: theme.alternate.withValues(alpha: 0.7),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: _completed
                      ? _buildSuccessState(theme)
                      : !hasSession
                          ? _buildExpiredState(theme)
                          : _buildFormState(theme),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessState(FlutterFlowTheme theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF10B981),
            size: 38,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Contraseña actualizada',
          textAlign: TextAlign.center,
          style: theme.headlineSmall.override(
            font: GoogleFonts.interTight(fontWeight: FontWeight.bold),
            letterSpacing: 0.0,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Ya puedes iniciar sesión en Bottekia con tu nueva contraseña.',
          textAlign: TextAlign.center,
          style: theme.bodyMedium.override(
            font: GoogleFonts.inter(),
            color: theme.secondaryText,
            letterSpacing: 0.0,
          ),
        ),
        const SizedBox(height: 24),
        FFButtonWidget(
          onPressed: () => context.goNamed('loginPage'),
          text: 'Ir a Iniciar Sesión',
          options: FFButtonOptions(
            width: double.infinity,
            height: 46,
            color: theme.primary,
            textStyle: theme.titleSmall.override(
              font: GoogleFonts.interTight(fontWeight: FontWeight.w600),
              color: Colors.white,
              letterSpacing: 0.0,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ],
    );
  }

  Widget _buildExpiredState(FlutterFlowTheme theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.link_off_rounded,
            color: Colors.orange,
            size: 36,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Enlace expirado o inválido',
          textAlign: TextAlign.center,
          style: theme.headlineSmall.override(
            font: GoogleFonts.interTight(fontWeight: FontWeight.bold),
            letterSpacing: 0.0,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Abre el enlace directamente desde tu correo o solicita un nuevo correo de recuperación.',
          textAlign: TextAlign.center,
          style: theme.bodyMedium.override(
            font: GoogleFonts.inter(),
            color: theme.secondaryText,
            letterSpacing: 0.0,
          ),
        ),
        const SizedBox(height: 24),
        FFButtonWidget(
          onPressed: () => context.goNamed('forgotPassword'),
          text: 'Solicitar nuevo enlace',
          options: FFButtonOptions(
            width: double.infinity,
            height: 46,
            color: theme.primary,
            textStyle: theme.titleSmall.override(
              font: GoogleFonts.interTight(fontWeight: FontWeight.w600),
              color: Colors.white,
              letterSpacing: 0.0,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ],
    );
  }

  Widget _buildFormState(FlutterFlowTheme theme) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Crea una nueva contraseña',
            style: theme.headlineSmall.override(
              font: GoogleFonts.interTight(fontWeight: FontWeight.bold),
              letterSpacing: 0.0,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Usa al menos 8 caracteres para mantener tu cuenta segura.',
            style: theme.bodyMedium.override(
              font: GoogleFonts.inter(),
              color: theme.secondaryText,
              letterSpacing: 0.0,
            ),
          ),
          const SizedBox(height: 22),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: 'Nueva contraseña',
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.alternate, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.primary, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
              errorBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.error, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.error, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: theme.secondaryText,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Ingresa tu nueva contraseña';
              }
              if (value.length < 8) {
                return 'La contraseña debe tener al menos 8 caracteres';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmController,
            obscureText: _obscureConfirm,
            autofillHints: const [AutofillHints.newPassword],
            onFieldSubmitted: (_) => _submitNewPassword(),
            decoration: InputDecoration(
              labelText: 'Confirmar contraseña',
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.alternate, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.primary, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
              errorBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.error, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderSide: BorderSide(color: theme.error, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: theme.secondaryText,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
              ),
            ),
            validator: (value) {
              if (value != _passwordController.text) {
                return 'Las contraseñas no coinciden';
              }
              return null;
            },
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: theme.bodySmall.override(
                        font: GoogleFonts.inter(),
                        color: Colors.red.shade700,
                        letterSpacing: 0.0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          FFButtonWidget(
            onPressed: _isLoading ? null : _submitNewPassword,
            text: _isLoading ? 'Guardando...' : 'Guardar nueva contraseña',
            options: FFButtonOptions(
              width: double.infinity,
              height: 46,
              color: theme.primary,
              textStyle: theme.titleSmall.override(
                font: GoogleFonts.interTight(fontWeight: FontWeight.w600),
                color: Colors.white,
                letterSpacing: 0.0,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ],
      ),
    );
  }
}
