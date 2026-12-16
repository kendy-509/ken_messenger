// Edge Function optionnelle pour fournir des credentials TURN éphémères
// (Cloudflare Calls TURN ou Metered.ca) afin que les appels WebRTC passent
// aussi sur les réseaux mobiles stricts (4G/5G CGNAT / NAT symétrique).
// Aucun secret n'est jamais stocké dans l'APK.

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const cfKeyId = Deno.env.get('CLOUDFLARE_TURN_KEY_ID');
    const cfToken = Deno.env.get('CLOUDFLARE_TURN_API_TOKEN');
    if (cfKeyId && cfToken) {
      const resp = await fetch(
        `https://rtc.live.cloudflare.com/v1/turn/keys/${cfKeyId}/credentials/generate-ice-servers`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${cfToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ ttl: 3600 }),
        },
      );
      if (resp.ok) {
        const data = await resp.json();
        return new Response(JSON.stringify(data), {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
    }

    const meteredDomain = Deno.env.get('METERED_TURN_DOMAIN');
    const meteredKey = Deno.env.get('METERED_TURN_API_KEY');
    if (meteredDomain && meteredKey) {
      const resp = await fetch(
        `https://${meteredDomain}/api/v1/turn/credentials?apiKey=${encodeURIComponent(meteredKey)}`,
      );
      if (resp.ok) {
        const list = await resp.json();
        return new Response(JSON.stringify({ iceServers: list }), {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
    }

    return new Response(JSON.stringify({ iceServers: [] }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(JSON.stringify({ iceServers: [], error: String(err) }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
