import { createClient } from "npm:@supabase/supabase-js@2.121.0";
import { cleanup } from "./cleanup.ts";

Deno.test("Kegagalan Storage dapat dicoba ulang tanpa menghapus transaksi", async () => {
  let fail = true;
  const writes: Record<string, unknown>[] = [];
  const client = createClient("https://test.invalid", "test", {
    auth: { persistSession: false, autoRefreshToken: false },
    global: {
      fetch: async (input, init) => {
        const req = new Request(input, init);
        const url = new URL(req.url);
        if (url.pathname.endsWith("/expense_receipts")) {
          if (req.method === "GET") {
            const until = url.searchParams.get("expires_at");
            if (
              !until?.startsWith("lte.") ||
              url.searchParams.get("removed_at") !== "is.null"
            ) {
              throw new Error("Filter kedaluwarsa hilang");
            }
            const ms = Date.parse(until.slice(4)) - Date.now();
            if (!(ms > 3500000 && ms <= 3600000)) {
              throw new Error("Di luar jendela satu jam");
            }
            return Response.json([{ path: "test.jpg", attempts: 0 }]);
          }
          if (req.method === "PATCH") {
            writes.push(await req.json());
            return new Response(null, { status: 204 });
          }
        }
        if (
          req.method === "DELETE" &&
          url.pathname === "/storage/v1/object/expense-receipts"
        ) {
          const { prefixes } = await req.json();
          if (prefixes.join(",") !== "test.jpg") throw new Error("Objek salah");
          return fail
            ? Response.json({ message: "storage unavailable" }, { status: 503 })
            : Response.json([{ name: "test.jpg" }]);
        }
        throw new Error(
          `Permintaan tidak diharapkan: ${req.method} ${url.pathname}`,
        );
      },
    },
  });
  if (
    (await cleanup(client)).status !== 502 || writes[0].removed_at ||
    writes[0].attempts !== 1
  ) {
    throw new Error("Kegagalan tidak tercatat atau ditandai sukses");
  }
  fail = false;
  if (
    !(await cleanup(client)).ok || !writes[1].removed_at ||
    writes[1].last_error !== null
  ) {
    throw new Error("Foto belum dibersihkan saat percobaan ulang");
  }
});
