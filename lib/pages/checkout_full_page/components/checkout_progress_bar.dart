import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';

/// Stepper de 3 pasos estilo Stitch para el Checkout con contraste accesible en Claro y Oscuro.
class CheckoutProgressBar extends StatelessWidget {
  const CheckoutProgressBar({
    super.key,
    required this.currentStep,
  });

  final int currentStep;

  static const List<String> _steps = [
    'Entrega',
    'Pago',
    'Confirmación',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.alternate),
      ),
      child: Row(
        children: List.generate(_steps.length, (index) {
          final stepIndex = index + 1;
          final isCompleted = stepIndex < currentStep;
          final isActive = stepIndex == currentStep;

          return Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: isActive
                    ? theme.primary
                    : (isCompleted ? theme.storeContainer : Colors.transparent),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: isActive
                          ? theme.onPrimary
                          : (isCompleted ? theme.primary : theme.primaryBackground),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isActive
                            ? theme.onPrimary
                            : (isCompleted ? theme.primary : theme.alternate),
                      ),
                    ),
                    child: Center(
                      child: isCompleted
                          ? Icon(Icons.check_rounded,
                              size: 14, color: theme.onPrimary)
                          : Text(
                              '$stepIndex',
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: isActive
                                    ? theme.primary
                                    : theme.secondaryText,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _steps[index],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight:
                            isActive || isCompleted ? FontWeight.w700 : FontWeight.w500,
                        color: isActive
                            ? theme.onPrimary
                            : (isCompleted ? theme.primary : theme.secondaryText),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
