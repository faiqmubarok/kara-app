type Config = {
  url?: string;
  publicKeys: (string | undefined)[];
  serverKey?: string;
};

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Cache-Control": "no-store",
};

function error(status: number, code: string) {
  return Response.json({ code }, { status, headers });
}

async function credentials(request: Request) {
  if (!request.body || request.headers.get("content-type")?.split(";")[0] !== "application/json") {
    return null;
  }
  // Tetap batasi ukuran walaupun Content-Length tidak tersedia.
  const bytes = new Uint8Array(4096);
  let size = 0;
  for await (const chunk of request.body) {
    if (size + chunk.length > bytes.length) return null;
    bytes.set(chunk, size);
    size += chunk.length;
  }
  const data = JSON.parse(
    new TextDecoder("utf-8", { fatal: true }).decode(bytes.subarray(0, size)),
  );
  if (
    typeof data?.username !== "string" ||
    !/^[a-zA-Z][a-zA-Z0-9_]{2,23}$/.test(data.username.trim()) ||
    typeof data.password !== "string" || !data.password
  ) return null;
  return { username: data.username.trim().toLowerCase(), password: data.password };
}

export async function login(request: Request, config: Config, send = fetch) {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers });
  if (request.method !== "POST") return error(405, "method_not_allowed");
  const apiKey = request.headers.get("apikey");
  if (!apiKey || !config.publicKeys.includes(apiKey)) return error(401, "unauthorized");
  const { serverKey, url } = config;
  if (!url || !serverKey) return error(503, "unavailable");
  const input = await credentials(request).catch(() => null);
  if (!input) return error(400, "invalid_request");

  const start = performance.now();
  const signal = AbortSignal.timeout(10000);
  const adminHeaders = new Headers({ apikey: serverKey, "Content-Type": "application/json" });
  if (!serverKey.startsWith("sb_secret_")) adminHeaders.set("Authorization", `Bearer ${serverKey}`);
  try {
    // Gunakan alamat dari gateway hosted. Tanpa header ini, pakai kuota bersama.
    const source = request.headers.get("cf-connecting-ip");
    const lookup = await send(`${url}/rest/v1/rpc/prepare_username_login`, {
      method: "POST",
      headers: adminHeaders,
      signal,
      body: JSON.stringify({
        p_username: input.username,
        p_source: source && /^[a-fA-F0-9:.]{2,45}$/.test(source) ? source : "shared",
      }),
    });
    if (!lookup.ok) return error(503, "unavailable");
    const result = await lookup.json();
    if (result.allowed === false) return error(429, "rate_limited");
    if (result.allowed !== true) return error(503, "unavailable");

    const id = result.user_id;
    const lookupId = id ?? crypto.randomUUID();
    const account = await send(`${url}/auth/v1/admin/users/${encodeURIComponent(lookupId)}`, {
      headers: adminHeaders,
      signal,
    });
    if (!account.ok && account.status !== 404) return error(503, "unavailable");
    const user = account.ok ? await account.json() : null;
    const email = id && user?.id === id ? user.email : null;

    // Selalu lalui Auth, juga bila username tidak ditemukan. Jangan pakai
    // kredensial admin untuk login atau mengembalikan respons Auth mentah.
    const auth = await send(`${url}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: apiKey, "Content-Type": "application/json" },
      signal,
      body: JSON.stringify({
        email: email || `${crypto.randomUUID()}@example.invalid`,
        password: email ? input.password : crypto.randomUUID(),
      }),
    });
    if (auth.status === 429) return error(429, "rate_limited");
    if (auth.status >= 500) return error(503, "unavailable");
    const session = auth.ok ? await auth.json() : null;
    if (
      email && id && session?.user?.id === id &&
      typeof session.access_token === "string" && session.access_token &&
      typeof session.refresh_token === "string" && session.refresh_token
    ) {
      return Response.json({
        access_token: session.access_token,
        refresh_token: session.refresh_token,
      }, { headers });
    }

    // Samakan pesan dan kurangi selisih waktu gagal antar akun.
    const delay = 750 + Math.random() * 150 - (performance.now() - start);
    if (delay > 0) await new Promise((resolve) => setTimeout(resolve, delay));
    return error(401, "invalid_credentials");
  } catch {
    // Jangan kirim atau catat payload, header, token, maupun detail error Auth.
    return error(503, "unavailable");
  }
}
