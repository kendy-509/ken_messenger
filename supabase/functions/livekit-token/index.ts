// Ken Messenger — Edge Function livekit-token
// Délivre un token JWT LiveKit à durée limitée, restreint à une seule room
// (id de l'appel public.calls) pour l'utilisateur Supabase authentifié.
// Aucun secret LiveKit n'est jamais exposé côté APK :
// LIVEKIT_URL, LIVEKIT_API_KEY et LIVEKIT_API_SECRET vivent uniquement dans
// les secrets d'environnement Supabase.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const TERMINAL_STATUSES = new Set([
  "declined",
  "busy",
  "missed",
  "ended",
  "failed",
]);

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function normalizeLiveKitUrl(raw: string): string {
  const trimmed = raw.trim().replace(/\/+$/, "");
  if (!trimmed) return "";
  if (trimmed.startsWith("https://")) {
    return `wss://${trimmed.slice("https://".length)}`;
  }
  if (trimmed.startsWith("http://")) {
    return `ws://${trimmed.slice("http://".length)}`;
  }
  if (trimmed.startsWith("wss://") || trimmed.startsWith("ws://")) {
    return trimmed;
  }
  return `wss://${trimmed}`;
}

function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary)
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");
}

async function createLiveKitJwt(params: {
  apiKey: string;
  apiSecret: string;
  identity: string;
  roomName: string;
  ttlSeconds?: number;
}): Promise<string> {
  const encoder = new TextEncoder();
  const now = Math.floor(Date.now() / 1000);
  const ttl = params.ttlSeconds ?? 3600;

  const header = { alg: "HS256", typ: "JWT" };
  const payload = {
    iss: params.apiKey,
    sub: params.identity,
    jti: params.identity,
    nbf: now - 5,
    exp: now + ttl,
    video: {
      room: params.roomName,
      roomJoin: true,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    },
  };

  const encodedHeader = base64UrlEncode(encoder.encode(JSON.stringify(header)));
  const encodedPayload = base64UrlEncode(
    encoder.encode(JSON.stringify(payload)),
  );
  const signingInput = `${encodedHeader}.${encodedPayload}`;

  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(params.apiSecret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    encoder.encode(signingInput),
  );

  return `${signingInput}.${base64UrlEncode(new Uint8Array(signature))}`;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    const liveKitUrl = normalizeLiveKitUrl(Deno.env.get("LIVEKIT_URL") ?? "");
    const apiKey = (Deno.env.get("LIVEKIT_API_KEY") ?? "").trim();
    const apiSecret = (Deno.env.get("LIVEKIT_API_SECRET") ?? "").trim();
    if (!liveKitUrl || !apiKey || !apiSecret) {
      return jsonResponse(
        { error: "LiveKit server secrets are not configured" },
        500,
      );
    }

    const authHeader = req.headers.get("Authorization") ?? "";
    const match = authHeader.match(/^Bearer\s+(.+)$/i);
    const jwt = match?.[1]?.trim() ?? "";
    if (!jwt) {
      return jsonResponse({ error: "Missing authorization token" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey =
      Deno.env.get("SUPABASE_ANON_KEY") ?? req.headers.get("apikey") ?? "";
    if (!supabaseUrl || !supabaseAnonKey) {
      return jsonResponse({ error: "Supabase environment missing" }, 500);
    }

    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: `Bearer ${jwt}` } },
    });

    const {
      data: { user },
      error: authError,
    } = await supabase.auth.getUser(jwt);
    if (authError || !user) {
      return jsonResponse({ error: "Unauthorized user" }, 401);
    }

    let body: Record<string, unknown>;
    try {
      body = (await req.json()) as Record<string, unknown>;
    } catch {
      return jsonResponse({ error: "Invalid JSON body" }, 400);
    }

    const rawCallId = body?.call_id;
    const callId = typeof rawCallId === "string" ? rawCallId.trim() : "";
    if (!callId) {
      return jsonResponse({ error: "Missing call_id" }, 400);
    }

    const { data: callRow, error: callError } = await supabase
      .from("calls")
      .select("id, caller_id, callee_id, status, ended_at")
      .eq("id", callId)
      .maybeSingle();

    if (callError) {
      return jsonResponse({ error: "Failed to verify call" }, 500);
    }
    if (!callRow) {
      return jsonResponse({ error: "Call not found" }, 404);
    }

    const isParticipant =
      callRow.caller_id === user.id || callRow.callee_id === user.id;
    if (!isParticipant) {
      return jsonResponse(
        { error: "Forbidden: user is not a participant of this call" },
        403,
      );
    }

    if (
      TERMINAL_STATUSES.has(String(callRow.status ?? "")) ||
      callRow.ended_at !== null
    ) {
      return jsonResponse({ error: "Call has already ended" }, 409);
    }

    const roomName = String(callRow.id);
    const token = await createLiveKitJwt({
      apiKey,
      apiSecret,
      identity: user.id,
      roomName,
    });

    return jsonResponse({
      url: liveKitUrl,
      token,
      room: roomName,
      identity: user.id,
    });
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
