import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.121.0";

export async function handleCleanup(req: Request) {
  const token = Deno.env.get("RECEIPT_CRON_TOKEN");
  if (!token || req.headers.get("authorization") !== `Bearer ${token}`) {
    return new Response("Unauthorized", { status: 401 });
  }
  if (req.method !== "POST") return new Response(null, { status: 405 });
  const client = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  return await cleanup(client);
}

export async function cleanup(client: SupabaseClient) {
  // Ambil juga berkas yang jatuh tempo sebelum jadwal berikutnya.
  const deadline = new Date(Date.now() + 3600000).toISOString();
  const { data, error } = await client.from("expense_receipts")
    .select("path,attempts").is("removed_at", null).lte("expires_at", deadline)
    .order("last_attempt", { nullsFirst: true }).order("expires_at").limit(500);
  if (error) throw error;
  let failed = 0;
  for (let i = 0; i < data.length; i += 50) {
    const batch = data.slice(i, i + 50);
    const paths = batch.map((r) => r.path);
    const now = new Date().toISOString();
    const { error: failure } = await client.storage.from("expense-receipts")
      .remove(paths);
    if (failure) {
      failed += batch.length;
      console.error("Gagal menghapus nota", failure.message);
      for (const row of batch) {
        const result = await client.from("expense_receipts").update({
          attempts: row.attempts + 1,
          last_attempt: now,
          last_error: failure.message,
        }).eq("path", row.path).is("removed_at", null);
        if (result.error) throw result.error;
      }
    } else {
      const result = await client.from("expense_receipts").update({
        removed_at: now,
        last_attempt: now,
        last_error: null,
      }).in("path", paths);
      if (result.error) throw result.error;
    }
  }
  return Response.json({ processed: data.length, failed }, {
    status: failed ? 502 : 200,
  });
}
