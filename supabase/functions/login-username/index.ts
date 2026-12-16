import { login } from "./login.ts";

const config = {
  url: Deno.env.get("SUPABASE_URL"),
  publicKeys: [
    Deno.env.get("SUPABASE_ANON_KEY"),
    ...Object.values<string>(
      JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") || "{}"),
    ),
  ],
  serverKey: JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}").default ||
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
};

Deno.serve((request) => login(request, config));
