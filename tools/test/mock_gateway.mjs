// Gateway tiruan Supabase untuk uji tampilan lokal: /rest/v1 -> PostgREST, /auth/v1 sederhana.
// BUKAN untuk produksi. Jalankan: node tools/test/mock_gateway.mjs
import crypto from "node:crypto";
import http from "node:http";

const PGRST = "http://localhost:3399";
const SECRET = "goasn-local-test-secret-goasn-local-test-secret-1234";
const USERS = {
  "admin@uji.id": { pw: "password12", sub: "00000000-0000-0000-0000-0000000000a1" },
  "guru1@uji.id": { pw: "password12", sub: "00000000-0000-0000-0000-0000000000b1" },
  "guru2@uji.id": { pw: "password12", sub: "00000000-0000-0000-0000-0000000000b2" },
  "p-1@peserta.goasn.local": { pw: "SITI2026AB", sub: "00000000-0000-0000-0000-0000000000c1" },
  "p-2@peserta.goasn.local": { pw: "BUDI2026CD", sub: "00000000-0000-0000-0000-0000000000c2" },
};
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
export function sign(payload) {
  const h = b64({ alg: "HS256", typ: "JWT" }), b = b64(payload);
  return `${h}.${b}.${crypto.createHmac("sha256", SECRET).update(`${h}.${b}`).digest("base64url")}`;
}
export const ANON_KEY = sign({ role: "anon", iss: "supabase", exp: 4102444800 });
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "*",
  "Access-Control-Allow-Methods": "GET,POST,PATCH,PUT,DELETE,OPTIONS",
  "Access-Control-Expose-Headers": "Content-Range, Content-Profile",
};
const userObj = (email, sub) => ({ id: sub, email, aud: "authenticated", role: "authenticated", app_metadata: {}, user_metadata: {}, created_at: "2026-01-01T00:00:00Z" });
const read = (req) => new Promise((r) => { let d = ""; req.on("data", (c) => (d += c)); req.on("end", () => r(d)); });

http.createServer(async (req, res) => {
  if (req.method === "OPTIONS") { res.writeHead(204, cors); return res.end(); }
  const url = new URL(req.url, "http://x");
  const send = (code, body) => { res.writeHead(code, { ...cors, "Content-Type": "application/json" }); res.end(JSON.stringify(body)); };

  if (url.pathname === "/auth/v1/token") {
    const body = JSON.parse((await read(req)) || "{}");
    const u = USERS[(body.email ?? "").toLowerCase()];
    if (!u || u.pw !== body.password) return send(400, { error: "invalid_grant", error_description: "Invalid login credentials", msg: "Invalid login credentials" });
    const exp = Math.floor(Date.now() / 1000) + 3600;
    return send(200, { access_token: sign({ sub: u.sub, role: "authenticated", aud: "authenticated", email: body.email, exp }), token_type: "bearer",
      expires_in: 3600, expires_at: exp, refresh_token: "r-" + u.sub, user: userObj(body.email, u.sub) });
  }
  if (url.pathname === "/auth/v1/user") {
    const tok = (req.headers.authorization ?? "").replace("Bearer ", "");
    try {
      const p = JSON.parse(Buffer.from(tok.split(".")[1], "base64url").toString());
      if (!p.sub) return send(401, { msg: "no user" });
      return send(200, userObj(p.email, p.sub));
    } catch { return send(401, { msg: "bad token" }); }
  }
  if (url.pathname.startsWith("/auth/v1/logout")) { res.writeHead(204, cors); return res.end(); }
  if (url.pathname.startsWith("/functions/v1/")) return send(200, { error: "Edge function tidak tersedia pada uji lokal." });
  if (url.pathname.startsWith("/storage/v1/")) return send(400, { error: "Storage tidak tersedia pada uji lokal." });

  if (url.pathname.startsWith("/rest/v1")) {
    const target = PGRST + url.pathname.replace("/rest/v1", "") + url.search;
    const headers = { ...req.headers };
    delete headers.host; delete headers.apikey;
    const body = ["GET", "HEAD"].includes(req.method) ? undefined : await read(req);
    const r = await fetch(target, { method: req.method, headers, body });
    const out = Buffer.from(await r.arrayBuffer());
    const h = { ...cors };
    r.headers.forEach((v, k) => { if (!["content-encoding", "transfer-encoding", "connection"].includes(k) && !k.startsWith("access-control-")) h[k] = v; });
    res.writeHead(r.status, h);
    return res.end(out);
  }
  send(404, { error: "not found" });
}).listen(54321, () => console.log("gateway :54321\nANON_KEY=" + ANON_KEY));
