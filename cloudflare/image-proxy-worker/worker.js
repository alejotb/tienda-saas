/**
 * Bottekia Image Proxy Worker (Cloudflare Free Tier)
 * --------------------------------------------------
 * Cachea en el Edge de Cloudflare (1 año, inmutable) únicamente los buckets
 * PÚBLICOS permitidos de Supabase Storage (`images`, `tiendas_branding`) para
 * reducir el egress de Supabase en ~90-95%.
 *
 * Seguridad:
 * - Solo permite GET, HEAD y OPTIONS.
 * - Bloquea con 403 cualquier bucket privado (como `comprobantes`), URLs
 *   firmadas (`/object/sign/`), path traversal (`..`) y cualquier otra ruta.
 */

const ALLOWED_PUBLIC_PATH_RE =
  /^\/storage\/v1\/object\/public\/(images|tiendas_branding)\/[^?#]+$/;

const CACHE_CONTROL_HEADER = 'public, max-age=31536000, immutable';

export default {
  async fetch(request, env, ctx) {
    if (request.method === 'OPTIONS') {
      return new Response(null, {
        status: 204,
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
          'Access-Control-Max-Age': '86400',
        },
      });
    }

    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return new Response('Method Not Allowed', { status: 405 });
    }

    const url = new URL(request.url);
    const pathname = url.pathname;

    // Bloquear traversal o cualquier ruta fuera de los buckets públicos permitidos
    if (
      pathname.includes('..') ||
      pathname.includes('//') ||
      !ALLOWED_PUBLIC_PATH_RE.test(pathname)
    ) {
      return new Response('Forbidden', { status: 403 });
    }

    const supabaseHost = (env.SUPABASE_HOST || 'oxklenzljlffrlyoavag.supabase.co').trim();
    const cache = caches.default;

    // Clave de caché normalizada (sin query params arbitrarios para evitar cache-busting DoS)
    const cacheKeyUrl = `https://${url.host}${pathname}`;
    const cacheKey = new Request(cacheKeyUrl, { method: 'GET' });

    const cached = await cache.match(cacheKey);
    if (cached) {
      const hitHeaders = new Headers(cached.headers);
      hitHeaders.set('X-Bottekia-Cache', 'HIT');
      return new Response(request.method === 'HEAD' ? null : cached.body, {
        status: cached.status,
        headers: hitHeaders,
      });
    }

    const upstreamUrl = `https://${supabaseHost}${pathname}`;
    const upstreamResponse = await fetch(upstreamUrl, {
      method: 'GET',
      cf: {
        cacheEverything: true,
        cacheTtl: 31536000,
      },
    });

    if (!upstreamResponse.ok) {
      return new Response(upstreamResponse.body, {
        status: upstreamResponse.status,
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Cache-Control': 'public, max-age=60',
          'X-Bottekia-Cache': 'BYPASS',
        },
      });
    }

    const headers = new Headers();
    const contentType = upstreamResponse.headers.get('Content-Type') || 'application/octet-stream';
    headers.set('Content-Type', contentType);

    const etag = upstreamResponse.headers.get('ETag');
    if (etag) headers.set('ETag', etag);

    const lastModified = upstreamResponse.headers.get('Last-Modified');
    if (lastModified) headers.set('Last-Modified', lastModified);

    headers.set('Cache-Control', CACHE_CONTROL_HEADER);
    headers.set('CDN-Cache-Control', CACHE_CONTROL_HEADER);
    headers.set('Access-Control-Allow-Origin', '*');
    headers.set('X-Content-Type-Options', 'nosniff');
    headers.set('X-Bottekia-Cache', 'MISS');

    const responseToCache = new Response(upstreamResponse.body, {
      status: 200,
      headers,
    });

    ctx.waitUntil(cache.put(cacheKey, responseToCache.clone()));

    return new Response(
      request.method === 'HEAD' ? null : responseToCache.body,
      {
        status: 200,
        headers,
      },
    );
  },
};
