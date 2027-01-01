import 'package:flutter/material.dart';
import 'package:baul_pandora/app_state.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/backend/supabase/supabase.dart';
import '../product_create_model.dart';

class ProductCategoriesSection extends StatelessWidget {
  final ProductCreateModel model;
  final VoidCallback onStateChanged;

  const ProductCategoriesSection({
    super.key,
    required this.model,
    required this.onStateChanged,
  });

  @override
  Widget build(BuildContext context) {
    final activeStoreId = FFAppState().activeStoreId;
    final theme = FlutterFlowTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Categorías del Producto',
          style: theme.headlineSmall,
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.alternate),
          ),
          padding: const EdgeInsets.all(16),
          child: activeStoreId.isEmpty
              ? const Text('Selecciona una tienda activa para cargar categorías.')
              : FutureBuilder<List<CategoriasRow>>(
                  future: CategoriasTable().queryRows(
                    queryFn: (q) => q
                        .eq('tienda_id', activeStoreId)
                        .eq('activo', true)
                        .order('nombre', ascending: true),
                  ),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text(
                        'No se pudieron cargar las categorías.',
                        style: TextStyle(color: theme.error),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    }
                    final categoriasList = snapshot.data!;
                    if (categoriasList.isEmpty) {
                      return const Text('No hay categorías disponibles en esta tienda.');
                    }
                    return Wrap(
                      spacing: 8.0,
                      runSpacing: 8.0,
                      children: List.generate(categoriasList.length, (index) {
                        final categoria = categoriasList[index];
                        final isSelected =
                            model.categoriasSeleccionadas.contains(categoria.id);

                        return FilterChip(
                          label: Text(
                            categoria.nombre ?? 'Sin nombre',
                            style: theme.bodyMedium.override(
                              fontFamily: 'Inter',
                              color: isSelected
                                  ? theme.onPrimary
                                  : theme.primaryText,
                            ),
                          ),
                          selected: isSelected,
                          onSelected: (bool selected) {
                            if (selected) {
                              model.addToCategoriasSeleccionadas(categoria.id);
                            } else {
                              model.removeFromCategoriasSeleccionadas(categoria.id);
                            }
                            onStateChanged();
                          },
                          selectedColor: theme.primary,
                          backgroundColor: theme.secondaryBackground,
                          checkmarkColor: theme.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: isSelected ? theme.primary : theme.alternate,
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
