import 'package:flutter_test/flutter_test.dart';
import 'package:baul_pandora/flutter_flow/custom_functions.dart';

void main() {
  group('getProxyUrl Tests', () {
    test('Returns empty string for null, empty, or whitespace URLs (no weserv.nl)', () {
      expect(getProxyUrl(null), '');
      expect(getProxyUrl(''), '');
      expect(getProxyUrl('   '), '');
    });

    test('Returns original URL untouched when IMAGE_PROXY_BASE_URL is not set', () {
      const complexUrl =
          'https://oxklenzljlffrlyoavag.supabase.co/storage/v1/object/public/images/prod1.webp';
      expect(getProxyUrl(complexUrl, proxyBaseUrlOverride: ''), complexUrl);
    });

    test('Rewrites public images and tiendas_branding Supabase URLs to Cloudflare proxy', () {
      const prodImg =
          'https://oxklenzljlffrlyoavag.supabase.co/storage/v1/object/public/images/productos/abc.webp';
      const logoImg =
          'https://oxklenzljlffrlyoavag.supabase.co/storage/v1/object/public/tiendas_branding/logo.png';

      expect(
        getProxyUrl(prodImg, proxyBaseUrlOverride: 'https://img.bottekia.com/'),
        'https://img.bottekia.com/storage/v1/object/public/images/productos/abc.webp',
      );
      expect(
        getProxyUrl(logoImg, proxyBaseUrlOverride: 'https://img.bottekia.com'),
        'https://img.bottekia.com/storage/v1/object/public/tiendas_branding/logo.png',
      );
    });

    test('Never rewrites private comprobantes bucket, signed URLs, or external hosts', () {
      const signedProof =
          'https://oxklenzljlffrlyoavag.supabase.co/storage/v1/object/sign/comprobantes/pago1.jpg?token=secret123';
      const privateBucketPublicPath =
          'https://oxklenzljlffrlyoavag.supabase.co/storage/v1/object/public/comprobantes/pago1.jpg';
      const externalUrl = 'https://cdn.example.com/photo.jpg';

      expect(
        getProxyUrl(signedProof, proxyBaseUrlOverride: 'https://img.bottekia.com'),
        signedProof,
      );
      expect(
        getProxyUrl(privateBucketPublicPath,
            proxyBaseUrlOverride: 'https://img.bottekia.com'),
        privateBucketPublicPath,
      );
      expect(
        getProxyUrl(externalUrl, proxyBaseUrlOverride: 'https://img.bottekia.com'),
        externalUrl,
      );
    });
  });
}
