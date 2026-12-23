import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { onRequest } from "../functions/[[path]].js";

// Vivarium on the web is served here by relaying to its own deployment. These pin what crosses, and that the paths
// installed apps depend on never go through the relay at all.

const HERE = "https://vivarium-personal.pages.dev";
const WEB = "https://bookmaster.pages.dev";

let upstream;
const answer = (body, init) => upstream.mockImplementation(async () => new Response(body, init));
beforeEach(() => {
  upstream = vi.fn(async () => new Response("ok"));
  vi.stubGlobal("fetch", upstream);
});
afterEach(() => vi.unstubAllGlobals());

const call = (path, init = {}, env = { VIVARIUM_SECRET: "bridge" }) =>
  onRequest({ request: new Request(`${HERE}${path}`, init), env, params: {} });
const sent = () => ({ url: String(upstream.mock.calls[0][0]), ...upstream.mock.calls[0][1] });

describe("the web app, relayed", () => {
  it("asks for the same path and query, and gives the answer back as it is", async () => {
    answer("<title>Vivarium</title>", {
      status: 200,
      headers: { "content-type": "text/html", "content-security-policy": "default-src 'self'", "x-frame-options": "SAMEORIGIN" },
    });
    const res = await call("/library?status=reading");
    expect(sent().url).toBe(`${WEB}/library?status=reading`);
    expect(res.headers.get("content-security-policy")).toBe("default-src 'self'");
    expect(res.headers.get("x-frame-options")).toBe("SAMEORIGIN");
    expect(await res.text()).toBe("<title>Vivarium</title>");
  });

  it("goes nowhere else, however the path is written", async () => {
    for (const path of ["//evil.example/x", "/\\evil.example", "/@evil.example", "/https://evil.example"]) {
      upstream.mockClear();
      await call(path);
      for (const [url] of upstream.mock.calls) expect(new URL(url).origin).toBe(WEB);
    }
  });

  it("carries only the apps' own sessions, both ways", async () => {
    answer("{}", {
      headers: [
        ["set-cookie", "session=new; Path=/; HttpOnly"],
        ["set-cookie", "kindred_session=k; Path=/kindred"],
        ["set-cookie", "tracker=1; Path=/"],
      ],
    });
    const res = await call("/api/auth/me", { headers: { cookie: "a=1; session=jwt; kindred_session=kjwt; b=session" } });
    expect(sent().headers.get("cookie")).toBe("session=jwt; kindred_session=kjwt");
    expect(res.headers.getSetCookie()).toEqual(["session=new; Path=/; HttpOnly", "kindred_session=k; Path=/kindred"]);
  });

  it("sends a body, and what the caller signed in with", async () => {
    await call("/quest-log/api/chat", { method: "POST", body: "{}", headers: { authorization: "Bearer t" } });
    expect(sent().method).toBe("POST");
    expect(sent().headers.get("authorization")).toBe("Bearer t");
    expect(sent().body).toBeTruthy();
  });

  it("vouches for the visitor's address, and lets no caller vouch for itself", async () => {
    const claim = { "cf-connecting-ip": "203.0.113.9", "x-suite-proof": "made-up", "x-suite-client-ip": "198.51.100.1" };
    await call("/quest-log/", { headers: claim });
    expect(sent().headers.get("x-suite-proof")).toBe("bridge");
    expect(sent().headers.get("x-suite-client-ip")).toBe("203.0.113.9");
    expect(sent().headers.get("cf-connecting-ip")).toBeNull();

    upstream.mockClear();
    await call("/quest-log/", { headers: claim }, {});
    expect(sent().headers.get("x-suite-proof")).toBeNull();
    expect(sent().headers.get("x-suite-client-ip")).toBeNull();
  });

  it("keeps a redirect on this address, and passes one elsewhere on", async () => {
    answer(null, { status: 308, headers: { location: `${WEB}/quest-log/?tab=play` } });
    expect((await call("/quest-log?tab=play")).headers.get("location")).toBe("/quest-log/?tab=play");
    expect(sent().redirect).toBe("manual");
    answer(null, { status: 302, headers: { location: "https://kindredapp.pages.dev/x" } });
    expect((await call("/x")).headers.get("location")).toBe("https://kindredapp.pages.dev/x");
  });

  it("says so when the web app does not answer", async () => {
    upstream.mockImplementation(async () => {
      throw new Error("down");
    });
    const res = await call("/library");
    expect(res.status).toBe(502);
    expect(res.headers.get("cache-control")).toBe("no-store");
  });
});

describe("what installed apps depend on", () => {
  const docs = join(import.meta.dirname, "..", "docs");
  const { include, exclude } = JSON.parse(readFileSync(join(docs, "_routes.json"), "utf8"));
  const kept = (path) => exclude.some((rule) => (rule.endsWith("/*") ? path.startsWith(rule.slice(0, -1)) : rule === path));

  it("is served from docs/ without the relay: every redirect and every page", () => {
    expect(include).toEqual(["/*"]);
    const redirects = readFileSync(join(docs, "_redirects"), "utf8")
      .split("\n")
      .filter((line) => line && !line.startsWith("#"))
      .map((line) => line.split(/\s+/)[0]);
    expect(redirects).toEqual(expect.arrayContaining(["/Vivarium.ipa", "/update.json", "/flarestore.json"]));
    for (const path of redirects) expect(kept(path), path).toBe(true);
    for (const file of readdirSync(docs).filter((f) => !f.startsWith("_") && f !== "icons")) {
      expect(kept(`/${file}`), file).toBe(true);
      if (file.endsWith(".html")) expect(kept(`/${file.slice(0, -5)}`), file).toBe(true);
    }
  });

  it("does not shadow the web app's own files", () => {
    for (const path of ["/", "/sw.js", "/manifest.webmanifest", "/theme-init.js", "/icon-192.png", "/library", "/api/auth/me"]) {
      expect(kept(path), path).toBe(false);
    }
    expect(existsSync(join(docs, "index.html"))).toBe(false);
  });
});
