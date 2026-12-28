# Bottekia Image Proxy (`img.bottekia.com`)

Este Cloudflare Worker (Plan Gratuito: 100.000 solicitudes/día y **egress ilimitado**) actúa como CDN caché delante de Supabase Storage para reducir el consumo de egress en un **90–95%**.

## Seguridad incluida
- Solo cachea y entrega archivos de los buckets **públicos** `images` y `tiendas_branding`.
- Bloquea con HTTP `403` cualquier acceso a buckets privados (`comprobantes`), URLs firmadas (`/object/sign/`) o rutas arbitrarias.
- Aplica `Cache-Control: public, max-age=31536000, immutable` y Cloudflare Edge Cache.

## Activación en 4 pasos (sin costo)
1. Crea o abre tu cuenta gratuita en [dash.cloudflare.com](https://dash.cloudflare.com).
2. Ve a **Compute (Workers) → Create → Create Worker**, nómbralo `bottekia-image-proxy`, pega el contenido de `worker.js` y haz clic en **Deploy**.
3. En **Settings → Domains & Routes → Add → Custom Domain**, añade `img.bottekia.com` (si tu DNS de `bottekia.com` está en Cloudflare) o usa la URL `https://bottekia-image-proxy.<tu-subdominio>.workers.dev`.
4. En tu repositorio de GitHub (**Settings → Secrets and variables → Actions → Variables**), crea la variable `IMAGE_PROXY_BASE_URL` con valor `https://img.bottekia.com` (o la URL `.workers.dev`) y relanza el workflow **Deploy Web to BanaHosting**.
