/**
 * The address the visitor used, such as https://family.mason.io.
 *
 * `new URL(request.url).origin` isn't that everywhere: under `next start`
 * behind a proxy (Railway), request.url carries the server's own address,
 * https://localhost:<port>, so a redirect or callback built from it goes
 * nowhere. The proxy passes the real one in X-Forwarded-Host and
 * X-Forwarded-Proto, as Vercel does too. Run directly (local dev), there may be
 * no such headers, and the Host header and the request's own scheme stand in.
 */
export function requestOrigin(request: Request): string {
  const url = new URL(request.url);
  const first = (name: string) => request.headers.get(name)?.split(",")[0].trim() || null;
  const host = first("x-forwarded-host") ?? first("host") ?? url.host;
  const proto = first("x-forwarded-proto") ?? url.protocol.replace(/:$/, "");
  return `${proto}://${host}`;
}
