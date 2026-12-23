// Ken Messenger — Edge Function send-push
// Voye notifikasyon Firebase (FCM HTTP v1) pou mesaj + apèl entrant
// lè app resevè a fèmen/background, ak son.
// Sekirite: itilizatè otantifye sèlman, epi li dwe se moun ki voye
// mesaj la / ki rele a vre (verifye sou sèvè a, pa janm kwè kliyan an).
// Sekrè: FCM_SERVICE_ACCOUNT_JSON nan sekrè Supabase sèlman
// (JSON kont sèvis Firebase la, pa janm nan APK/chat).
// Tit notifikasyon an respekte règ kontak la: non anrejistre resevè a
// chwazi a, sinon nimewo a sèlman (pa janm non piblik la).

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function secretKeys(): Record<string, string> {
  try {
    const parsed = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    return parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    return {};
  }
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const body = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s/g, "");
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

let cachedAccessToken: { token: string; expiresAt: number } | null = null;

async function fcmAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedAccessToken && cachedAccessToken.expiresAt > now + 60) {
    return cachedAccessToken.token;
  }
  const header = base64Url(
    new TextEncoder().encode(JSON.stringify({ alg: "RS256", typ: "JWT" })),
  );
  const claims = base64Url(
    new TextEncoder().encode(
      JSON.stringify({
        iss: sa.client_email,
        scope: "https://www.googleapis.com/auth/firebase.messaging",
        aud: "https://oauth2.googleapis.com/token",
        iat: now,
        exp: now + 3600,
      }),
    ),
  );
  const unsigned = `${header}.${claims}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const jwt = `${unsigned}.${base64Url(new Uint8Array(signature))}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!res.ok) throw new Error(`FCM auth failed: ${res.status}`);
  const data = await res.json();
  cachedAccessToken = {
    token: data.access_token,
    expiresAt: now + (data.expires_in ?? 3600),
  };
  return cachedAccessToken.token;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }
  try {
    const saRaw = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON") ?? "";
    if (!saRaw) {
      return jsonResponse({ error: "FCM secret not configured" }, 500);
    }
    const sa = JSON.parse(saRaw) as ServiceAccount;

    const authHeader = req.headers.get("Authorization") ?? "";
    const jwt = authHeader.match(/^Bearer\s+(.+)$/i)?.[1]?.trim() ?? "";
    if (!jwt) return jsonResponse({ error: "Missing authorization" }, 401);

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey =
      Deno.env.get("SUPABASE_ANON_KEY") ?? req.headers.get("apikey") ?? "";
    const secrets = secretKeys();
    const serviceKey =
      secrets["default"] ??
      Object.values(secrets)[0] ??
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
      "";
    if (!supabaseUrl || !anonKey || !serviceKey) {
      return jsonResponse({ error: "Supabase environment missing" }, 500);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: `Bearer ${jwt}` } },
    });
    const {
      data: { user },
      error: authError,
    } = await userClient.auth.getUser(jwt);
    if (authError || !user) {
      return jsonResponse({ error: "Unauthorized user" }, 401);
    }
    const admin = createClient(supabaseUrl, serviceKey);

    const body = (await req.json().catch(() => ({}))) as Record<
      string,
      unknown
    >;
    const type = typeof body.type === "string" ? body.type : "";

    let recipientId = "";
    let title = "";
    let text = "";
    let channelId = "ken_messages";
    const data: Record<string, string> = { type };

    if (type === "message") {
      const messageId =
        typeof body.message_id === "string" ? body.message_id : "";
      if (!messageId) return jsonResponse({ error: "Missing message_id" }, 400);
      const { data: msg } = await admin
        .from("messages")
        .select("id, conversation_id, sender_id, kind, body")
        .eq("id", messageId)
        .maybeSingle();
      if (!msg) return jsonResponse({ error: "Message not found" }, 404);
      if (msg.sender_id !== user.id) {
        return jsonResponse({ error: "Forbidden" }, 403);
      }
      const { data: conv } = await admin
        .from("conversations")
        .select("id, user_low, user_high")
        .eq("id", msg.conversation_id)
        .maybeSingle();
      if (!conv) return jsonResponse({ error: "Conversation not found" }, 404);
      recipientId = conv.user_low === user.id ? conv.user_high : conv.user_low;
      text =
        msg.kind === "photo"
          ? "📷 Photo"
          : msg.kind === "video"
            ? "🎥 Vidéo"
            : msg.kind === "voice"
              ? "🎤 Message vocal"
              : msg.kind === "screenshot"
                ? "📸 Capture d’écran dans la discussion"
                : String(msg.body ?? "").slice(0, 160);
      data.conversation_id = String(msg.conversation_id);
      data.message_id = String(msg.id);
    } else if (type === "call") {
      const callId = typeof body.call_id === "string" ? body.call_id : "";
      if (!callId) return jsonResponse({ error: "Missing call_id" }, 400);
      const { data: call } = await admin
        .from("calls")
        .select("id, caller_id, callee_id, call_type, status")
        .eq("id", callId)
        .maybeSingle();
      if (!call) return jsonResponse({ error: "Call not found" }, 404);
      if (call.caller_id !== user.id) {
        return jsonResponse({ error: "Forbidden" }, 403);
      }
      if (call.status !== "ringing") {
        return jsonResponse({ sent: 0, skipped: "not ringing" });
      }
      recipientId = String(call.callee_id);
      channelId = "ken_calls_v2";
      text =
        call.call_type === "video"
          ? "Appel vidéo entrant"
          : "Appel vocal entrant";
      data.call_id = String(call.id);
      data.call_type = String(call.call_type ?? "audio");
    } else if (type === "game_invite") {
      const sessionId =
        typeof body.session_id === "string" ? body.session_id : "";
      if (!sessionId) return jsonResponse({ error: "Missing session_id" }, 400);
      const { data: game } = await admin
        .from("game_sessions")
        .select(
          "id, conversation_id, status, inviter_id, invitee_id, rematch_requested_by, game",
        )
        .eq("id", sessionId)
        .maybeSingle();
      if (!game) return jsonResponse({ error: "Game not found" }, 404);
      const isInvite = game.status === "invited" && game.inviter_id === user.id;
      const isRematch =
        game.status === "finished" && game.rematch_requested_by === user.id;
      if (!isInvite && !isRematch) {
        return jsonResponse({ error: "Forbidden" }, 403);
      }
      recipientId =
        game.inviter_id === user.id
          ? String(game.invitee_id)
          : String(game.inviter_id);
      // Vrè non jwèt la (pa Tic-Tac-Toe pou tout jwèt yo).
      const gameNames: Record<string, string> = {
        tic_tac_toe: "Tic-Tac-Toe",
        kat: "Cartes",
        balon: "Flèche Ballon",
        ludo: "Ken Ludo",
        knife_hit: "Knife Hit",
        kesyon_ke: "Questions du cœur",
        vrai_amour: "Vrai Amour",
      };
      const gameName = gameNames[String(game.game ?? "")] ?? "Ken Messenger";
      text = isRematch
        ? `🎮 vous invite à une revanche · ${gameName}`
        : `🎮 vous invite à jouer · ${gameName}`;
      data.game = String(game.game ?? "");
      data.conversation_id = String(game.conversation_id);
      data.session_id = String(game.id);
    } else {
      return jsonResponse({ error: "Unknown type" }, 400);
    }

    if (!recipientId || recipientId === user.id) {
      return jsonResponse({ sent: 0 });
    }

    // Blokaj: si resevè a bloke emetè a, okenn push (mesaj,
    // apèl, jwèt) pa ale.
    const { data: blockRow } = await admin
      .from("chat_blocks")
      .select("blocked_id")
      .eq("blocker_id", recipientId)
      .eq("blocked_id", user.id)
      .maybeSingle();
    if (blockRow) return jsonResponse({ sent: 0, skipped: "blocked" });

    // Preferans notifikasyon resevè a (metadata kont lan,
    // menm kote app la sove yo): koupe = okenn push kalite sa a.
    const { data: recipientUser } = await admin.auth.admin.getUserById(
      recipientId,
    );
    const prefs = (recipientUser?.user?.user_metadata ?? {}) as Record<
      string,
      unknown
    >;
    const prefKey = type === "message"
      ? "notif_messages"
      : type === "call"
        ? "notif_calls"
        : "notif_games";
    if (prefs[prefKey] === false) {
      return jsonResponse({ sent: 0, skipped: "preference" });
    }

    // Tit la: non resevè a te anrejistre pou moun sa a, sinon nimewo a.
    const { data: senderProfile } = await admin
      .from("profiles")
      .select("id, phone, photo_url")
      .eq("id", user.id)
      .maybeSingle();
    const senderPhone = String(senderProfile?.phone ?? "");
    title = senderPhone || "Ken Messenger";
    if (senderPhone) {
      const { data: contact } = await admin
        .from("contacts")
        .select("contact_name")
        .eq("owner_id", recipientId)
        .eq("contact_phone", senderPhone)
        .maybeSingle();
      const saved = String(contact?.contact_name ?? "").trim();
      if (saved) title = saved;
    }
    data.title = title;
    data.body = text;
    data.sender_id = user.id;
    data.sender_phone = senderPhone;
    data.sender_photo = String(senderProfile?.photo_url ?? "");

    const { data: tokenRows } = await admin
      .from("push_tokens")
      .select("token")
      .eq("user_id", recipientId);
    const tokens = (tokenRows ?? [])
      .map((r) => String(r.token ?? ""))
      .filter((t) => t.length > 0);
    if (tokens.length === 0) return jsonResponse({ sent: 0 });

    const accessToken = await fcmAccessToken(sa);
    let sent = 0;
    for (const token of tokens) {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message:
              type === "call"
                ? {
                    // Data-only: app la montre notifikasyon apèl la li
                    // menm (ringtone + full-screen), pa son mesaj la.
                    token,
                    data,
                    android: { priority: "high", ttl: "60s" },
                  }
                : {
                    token,
                    notification: { title, body: text },
                    data,
                    android: {
                      priority: "high",
                      notification: {
                        channel_id: channelId,
                        sound: "default",
                        notification_priority: "PRIORITY_HIGH",
                        visibility: "PUBLIC",
                      },
                    },
                  },
          }),
        },
      );
      if (res.ok) {
        sent++;
      } else if (res.status === 404 || res.status === 400) {
        // Token mouri (app dezinstale): retire l sou sèvè a.
        await admin.from("push_tokens").delete().eq("token", token);
      }
    }
    return jsonResponse({ sent });
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
