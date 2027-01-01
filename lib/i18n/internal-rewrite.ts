/**
 * Keep next-intl's rewrites inside this app.
 *
 * `/en/shop` is served by the route `/en/acheter`, through an
 * `x-middleware-rewrite` header that holds an absolute URL. Next calls the rewrite
 * internal only when that URL has the origin Next gave the request, and proxies it
 * over the network otherwise. The two differ on a self-hosted server: Auth.js
 * replaces the request's origin with `AUTH_URL`'s before next-intl reads it, while
 * Next's own is the address it listens on (`https://0.0.0.0:3000`). Every page whose
 * English path differs from the French one answered 500 in the Docker image.
 *
 * On Vercel, and wherever `AUTH_URL` is the address Next listens on (CI), the
 * origins are the same and this changes nothing.
 *
 * Every rewrite this app makes is one of its own routes, so the path is all of it
 * that counts.
 */
export function keepRewriteInternal(response: Response, requestOrigin: string): void {
  const rewrite = response.headers.get("x-middleware-rewrite");
  if (rewrite === null) return;
  const { pathname, search } = new URL(rewrite, requestOrigin);
  response.headers.set("x-middleware-rewrite", `${requestOrigin}${pathname}${search}`);
}
