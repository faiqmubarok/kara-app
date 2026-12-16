import assert from "node:assert/strict";
import { login } from "./login.ts";

const config = {
  url: "https://test.invalid",
  publicKeys: ["public"],
  serverKey: "server",
};
const user = { id: crypto.randomUUID(), email: "staff@example.invalid" };
const tokens = { access_token: "access", refresh_token: "refresh" };

function request(username = " Staff_01 ", password = " pass ") {
  return new Request("https://test.invalid/login-username", {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: "public" },
    body: JSON.stringify({ username, password }),
  });
}

Deno.test("normalisasi username, pisahkan kunci admin dan hanya kembalikan token", async () => {
  const calls: Request[] = [];
  const response = await login(request(), config, (url, options) => {
    calls.push(new Request(url, options));
    const data = [{ allowed: true, user_id: user.id }, user, { user, ...tokens }];
    return Promise.resolve(Response.json(data[calls.length - 1]));
  });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("Cache-Control"), "no-store");
  assert.deepEqual(await response.json(), tokens);
  const [rpc, admin, auth] = calls;
  assert.deepEqual(await rpc.json(), { p_username: "staff_01", p_source: "shared" });
  assert.equal(admin.url, `${config.url}/auth/v1/admin/users/${user.id}`);
  assert.equal(admin.headers.get("apikey"), "server");
  assert.equal(auth.headers.get("apikey"), "public");
  assert.equal(auth.headers.get("authorization"), null);
  assert.deepEqual(await auth.json(), { email: user.email, password: " pass " });
});

Deno.test("akun tidak ditemukan, password salah dan UUID tidak cocok menghasilkan error sama", async () => {
  await Promise.all(["unknown", "wrong", "mismatch"].map(async (scenario) => {
    const unknown = scenario === "unknown";
    const replies = [
      Response.json({ allowed: true, user_id: unknown ? null : user.id }),
      unknown ? new Response(null, { status: 404 }) : Response.json(user),
      scenario === "mismatch"
        ? Response.json({ user: { id: crypto.randomUUID() }, ...tokens })
        : Response.json({ message: user.email }, { status: 400 }),
    ];
    const response = await login(request(), config, () => Promise.resolve(replies.shift()!));
    assert.equal(replies.length, 0);
    assert.equal(response.status, 401);
    assert.deepEqual(await response.json(), { code: "invalid_credentials" });
  }));
});

Deno.test("hentikan sebelum Auth saat kuota habis atau database gagal", async () => {
  for (const status of [429, 503]) {
    let calls = 0;
    const response = await login(request(), config, () => {
      calls++;
      return Promise.resolve(
        status === 429 ? Response.json({ allowed: false }) : new Response(null, { status: 500 }),
      );
    });
    assert.equal(calls, 1);
    assert.equal(response.status, status);
  }
});

Deno.test("tolak input invalid dan payload besar sebelum akses database", async () => {
  let calls = 0;
  for (const input of [request("a"), request(user.email), request("staff", "x".repeat(4097))]) {
    const response = await login(input, config, () => {
      calls++;
      return Promise.reject();
    });
    assert.equal(response.status, 400);
  }
  assert.equal(calls, 0);
});
