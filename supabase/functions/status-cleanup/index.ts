// Ken Messenger — Netwayaj statut ekspire yo (Edge Function)
//
// Chak 15 minit, pg_cron rele fonksyon sa a. Li fè 2 bagay:
//   1. Statut ki ekspire (24 èdtan pase): efase fichye medya a
//      (foto / videyo / vokal) nan bucket "statuses" la, apre
//      efase liy statut la (vues / J'aime / repons ale an cascade).
//   2. Fichye òfelen: nenpòt fichye nan bucket la ki gen plis pase
//      25 èdtan (timestamp la nan non fichye a) epi ki pa atache ak
//      okenn statut aktif, efase tou. Sa kouvri ka kote liy la te
//      deja efase anvan fichye a.
//
// Sekirite: fonksyon an aksepte sèlman apèl ki gen kle sekrè
// sb_secret la nan header "apikey" (pg_cron pran l nan Vault),
// oswa ansyen kle service_role la nan Authorization. Okenn sekrè
// pa ekri nan fichye sa a: SUPABASE_URL, SUPABASE_SECRET_KEYS
// (JSON pa non kle) ak SUPABASE_SERVICE_ROLE_KEY se varyab
// Supabase mete otomatikman nan chak Edge Function.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const BUCKET = "statuses";
const ORPHAN_MAX_AGE_MS = 25 * 60 * 60 * 1000; // 25 èdtan

function pathFromUrl(url: string | null): string | null {
  if (!url) return null;
  const marker = `/${BUCKET}/`;
  const i = url.indexOf(marker);
  if (i < 0) return null;
  const raw = url.slice(i + marker.length).split("?")[0];
  try {
    return decodeURIComponent(raw);
  } catch {
    return raw;
  }
}

function secretKeys(): Record<string, string> {
  try {
    const parsed = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    return parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    return {};
  }
}

Deno.serve(async (req: Request) => {
  const secrets = secretKeys();
  const secretValues = Object.values(secrets).filter(
    (v): v is string => typeof v === "string" && v.length > 0,
  );
  const legacyKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const apiKey = req.headers.get("apikey") ?? "";
  const auth = req.headers.get("Authorization") ?? "";
  const authorized =
    (apiKey.length > 0 && secretValues.includes(apiKey)) ||
    (legacyKey.length > 0 && auth === `Bearer ${legacyKey}`);
  const serviceKey = secrets["default"] ?? secretValues[0] ?? legacyKey;
  if (!authorized || !serviceKey) {
    return new Response(JSON.stringify({ error: "unauthorized" }), {
      status: 401,
      headers: { "Content-Type": "application/json" },
    });
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    serviceKey,
  );

  let deletedRows = 0;
  let deletedFiles = 0;
  const errors: string[] = [];

  // 1) Statut ekspire yo: fichye a anvan, liy la apre.
  const { data: expired, error: expiredError } = await supabase
    .from("statuses")
    .select("id, media_url")
    .lte("expires_at", new Date().toISOString())
    .limit(500);
  if (expiredError) errors.push(`expired select: ${expiredError.message}`);

  if (expired && expired.length > 0) {
    const paths = expired
      .map((row) => pathFromUrl(row.media_url as string | null))
      .filter((p): p is string => p !== null);
    for (let i = 0; i < paths.length; i += 100) {
      const chunk = paths.slice(i, i + 100);
      const { error } = await supabase.storage.from(BUCKET).remove(chunk);
      if (error) errors.push(`storage remove: ${error.message}`);
      else deletedFiles += chunk.length;
    }
    const ids = expired.map((row) => row.id as string);
    const { error: deleteError } = await supabase
      .from("statuses")
      .delete()
      .in("id", ids);
    if (deleteError) errors.push(`row delete: ${deleteError.message}`);
    else deletedRows = ids.length;
  }

  // 2) Fichye òfelen ki gen plis pase 25 èdtan.
  const { data: active } = await supabase
    .from("statuses")
    .select("media_url")
    .gt("expires_at", new Date().toISOString())
    .not("media_url", "is", null);
  const activePaths = new Set(
    (active ?? [])
      .map((row) => pathFromUrl(row.media_url as string | null))
      .filter((p): p is string => p !== null),
  );

  const now = Date.now();
  const { data: folders, error: listError } = await supabase.storage
    .from(BUCKET)
    .list("", { limit: 1000 });
  if (listError) errors.push(`bucket list: ${listError.message}`);

  const orphanPaths: string[] = [];
  for (const folder of folders ?? []) {
    // Dosye yo se id pwopriyetè yo; fichye nan rasin lan pa atann.
    if (folder.id !== null) continue;
    const { data: files } = await supabase.storage
      .from(BUCKET)
      .list(folder.name, { limit: 1000 });
    for (const file of files ?? []) {
      const stamp = Number.parseInt(file.name.split(".")[0], 10);
      if (!Number.isFinite(stamp)) continue;
      if (now - stamp <= ORPHAN_MAX_AGE_MS) continue;
      const path = `${folder.name}/${file.name}`;
      if (activePaths.has(path)) continue;
      orphanPaths.push(path);
    }
  }
  for (let i = 0; i < orphanPaths.length; i += 100) {
    const chunk = orphanPaths.slice(i, i + 100);
    const { error } = await supabase.storage.from(BUCKET).remove(chunk);
    if (error) errors.push(`orphan remove: ${error.message}`);
    else deletedFiles += chunk.length;
  }

  return new Response(
    JSON.stringify({ deletedRows, deletedFiles, errors }),
    { headers: { "Content-Type": "application/json" } },
  );
});
