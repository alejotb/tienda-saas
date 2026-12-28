import 'package:baul_pandora/flutter_flow/custom_functions.dart' as functions;
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Devuelve un [CachedNetworkImageProvider] con resolución de proxy CDN y caché en memoria,
/// o `null` si la URL está vacía (evita peticiones inválidas o placeholders externos).
CachedNetworkImageProvider? bottekiaImageProvider(
  String? url, {
  bool useProxy = true,
  int? maxWidth,
  int? maxHeight,
}) {
  final resolved = useProxy ? functions.getProxyUrl(url) : (url?.trim() ?? '');
  if (resolved.isEmpty) {
    return null;
  }
  return CachedNetworkImageProvider(
    resolved,
    maxWidth: maxWidth,
    maxHeight: maxHeight,
  );
}

/// Widget unificado de imagen remota para Bottekia.
/// - Usa [CachedNetworkImage] con `memCacheWidth` para evitar picos de RAM.
/// - Reescribe URLs públicas de Supabase Storage al Worker de Cloudflare cuando está activo.
/// - Renderiza un placeholder local instantáneo cuando la URL está vacía (sin peticiones de red).
class BottekiaNetworkImage extends StatelessWidget {
  const BottekiaNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.memCacheWidth = 600,
    this.memCacheHeight,
    this.useProxy = true,
    this.fallbackIcon = Icons.image_not_supported_outlined,
    this.fallbackIconSize = 32.0,
    this.placeholder,
    this.errorWidget,
    this.fadeInDuration = const Duration(milliseconds: 250),
  });

  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final bool useProxy;
  final IconData fallbackIcon;
  final double fallbackIconSize;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;
  final Duration fadeInDuration;

  Widget _buildDefaultFallback(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    return Container(
      width: width,
      height: height,
      color: theme.primaryBackground,
      alignment: Alignment.center,
      child: Icon(
        fallbackIcon,
        color: theme.secondaryText,
        size: fallbackIconSize,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolved =
        useProxy ? functions.getProxyUrl(imageUrl) : (imageUrl?.trim() ?? '');
    if (resolved.isEmpty) {
      return errorWidget != null
          ? errorWidget!(context, '', 'empty_url')
          : _buildDefaultFallback(context);
    }

    final theme = FlutterFlowTheme.of(context);
    return CachedNetworkImage(
      imageUrl: resolved,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: memCacheWidth,
      memCacheHeight: memCacheHeight,
      fadeInDuration: fadeInDuration,
      fadeOutDuration: const Duration(milliseconds: 200),
      placeholder: placeholder ??
          (context, url) => Container(
                width: width,
                height: height,
                color: theme.primaryBackground,
                alignment: Alignment.center,
                child: SizedBox(
                  width: 20.0,
                  height: 20.0,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.0,
                    valueColor: AlwaysStoppedAnimation<Color>(theme.primary),
                  ),
                ),
              ),
      errorWidget: errorWidget ?? (context, url, error) => _buildDefaultFallback(context),
    );
  }
}
