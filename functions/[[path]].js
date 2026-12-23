/**
 * Vivarium on the web, at this address.
 *
 * One address holds it all: the web app at the root, Kindred at /kindred/ and Quest Log at /quest-log/ (which the web
 * app forwards in its turn), beside what the iPhone app needs from here. The web app is its own Pages project, built
 * from a private repository, so this relays: each request this site does not answer itself goes to it, and its answer
 * comes back as it is. No page is rewritten.
 *
 * What this site does answer: /api/bookmaster/* and /api/story, by the functions beside this one, and the paths listed
 * under "exclude" in docs/_routes.json (the install page, the privacy policy, the IPA, the update feed and the store
 * source), which never reach a function. Installed apps update through those, so they must not depend on this.
 *
 * It only ever reaches the one deployment, and only the apps' own session cookies cross.
 */
import { webOrigin } from "./_lib/web.js";

/** The web app's session and Kindred's. Nothing else set on this address is the web app's business. */
const COOKIES = ["session", "kindred_session"];

/** What a request says about the connection it came in on, and the vouching headers, which only this function writes. */
const NOT_FORWARDED =
  /^(host|cookie|connection|keep-alive|transfer-encoding|upgrade|content-length)$|^(cf-|x-forwarded-|x-real-ip|x-suite-)/i;

/** Hashed build files never change under their name, so they are worth keeping close. */
const IMMUTABLE = /\/assets\/[^/]+\.(js|css|woff2?|svg|png|jpg|webp)$/;

const nameOf = (cookie) => cookie.slice(0, cookie.indexOf("=")).trim();

const ownCookies = (header) =>
  (header ?? "")
    .split(";")
    .map((c) => c.trim())
    .filter((c) => COOKIES.includes(nameOf(c)))
    .join("; ");

export const onRequest = async ({ request, env }) => {
  const url = new URL(request.url);
  const base = webOrigin(env);
  const target = new URL(`${base}${url.pathname}${url.search}`);
  // "//elsewhere" would name another host: never an address of the caller's choosing
  if (target.origin !== new URL(base).origin) return new Response("Not found", { status: 404 });

  const headers = new Headers();
  for (const [name, value] of request.headers) if (!NOT_FORWARDED.test(name)) headers.set(name, value);
  const cookies = ownCookies(request.headers.get("cookie"));
  if (cookies) headers.set("cookie", cookies);
  // Quest Log counts wrong passphrases by who sent them, and everything forwarded reaches it from Cloudflare's own
  // addresses: so the visitor's is passed on, with the secret the web app knows this deployment by.
  const visitor = request.headers.get("cf-connecting-ip");
  if (env.VIVARIUM_SECRET && visitor) {
    headers.set("x-suite-proof", env.VIVARIUM_SECRET);
    headers.set("x-suite-client-ip", visitor);
  }

  const hasBody = request.method !== "GET" && request.method !== "HEAD";
  let upstream;
  try {
    upstream = await fetch(target, {
      method: request.method,
      headers,
      body: hasBody ? request.body : undefined,
      duplex: hasBody ? "half" : undefined,
      // the browser follows them, on this address
      redirect: "manual",
      cf:
        request.method === "GET" && IMMUTABLE.test(url.pathname)
          ? { cacheEverything: true, cacheTtl: 3600 }
          : undefined,
    });
  } catch {
    return new Response("Vivarium didn’t answer. Try again in a moment.", {
      status: 502,
      headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" },
    });
  }

  const out = new Headers();
  for (const [name, value] of upstream.headers) {
    // a cookie header can repeat, and a redirect may name the other address: both below
    if (name !== "set-cookie" && name !== "location") out.set(name, value);
  }
  const location = upstream.headers.get("location");
  if (location) {
    const to = new URL(location, target);
    out.set("location", to.origin === target.origin ? `${to.pathname}${to.search}${to.hash}` : location);
  }
  for (const line of upstream.headers.getSetCookie()) {
    if (COOKIES.includes(nameOf(line))) out.append("set-cookie", line);
  }
  return new Response(upstream.body, { status: upstream.status, statusText: upstream.statusText, headers: out });
};
