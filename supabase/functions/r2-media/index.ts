import { AwsClient } from "npm:aws4fetch@1.0.20";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, x-client-info, content-type, x-region",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const uuid = /^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i;
const folders = ["receipts", "groups", "avatars", "vaults"];
const maxSize = 10 * 1024 * 1024;
const reply = (body: object, status = 200) =>
  Response.json(body, {
    status,
    headers: { ...cors, "Cache-Control": "no-store" },
  });

export function ownedKey(input: unknown, base: string, user: string) {
  if (typeof input !== "string" || !input.startsWith(base + "/")) return null;
  const key = input.slice(base.length + 1);
  const parts = key.split("/");
  if (
    parts.length !== 4 || parts[0] !== "media" || !folders.includes(parts[1]) ||
    parts[2] !== user || !uuid.test(parts[3].split(".")[0]) ||
    !/^[a-f0-9-]+\.(jpg|png|webp|gif|heic)$/.test(parts[3])
  ) return null;
  return key;
}

export function imageType(b: Uint8Array) {
  const at = (offset: number, s: string) =>
    [...s].every((c, i) => b[offset + i] === c.charCodeAt(0));
  if (b.length < 12) return null;
  if (at(0, "\xff\xd8\xff")) return ["jpg", "image/jpeg"];
  if (at(0, "\x89PNG\r\n\x1a\n")) return ["png", "image/png"];
  if (at(0, "RIFF") && at(8, "WEBP")) return ["webp", "image/webp"];
  if (at(0, "GIF89a") || at(0, "GIF87a")) return ["gif", "image/gif"];
  if (
    at(4, "ftyp") &&
    ["heic", "heix", "hevc", "hevx", "mif1"].some((t) => at(8, t))
  ) return ["heic", "image/heic"];
  return null;
}

export async function handle(req: Request) {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  const fail = (status: number) =>
    reply({ error: "Media request failed" }, status);
  if (req.method !== "POST") return fail(405);
  const authorization = req.headers.get("authorization");
  if (!authorization?.startsWith("Bearer ")) return fail(401);
  try {
    const env = (key: string) => Deno.env.get(key) || "";
    const supabase = env("SUPABASE_URL");
    const headers = { authorization, apikey: env("SUPABASE_ANON_KEY") };
    const auth = await fetch(supabase + "/auth/v1/user", { headers });
    if (!auth.ok) return fail(401);
    const { id, is_anonymous } = await auth.json();
    if (!uuid.test(id) || is_anonymous) return fail(403);
    const account = env("R2_ACCOUNT_ID"), bucket = env("R2_BUCKET_NAME");
    const base = env("R2_PUBLIC_BASE_URL").replace(/\/+$/, "");
    const accessKeyId = env("R2_ACCESS_KEY_ID"),
      secretAccessKey = env("R2_SECRET_ACCESS_KEY");
    if (
      !/^[a-f0-9]{32}$/.test(account) || !/^[a-z0-9-]{3,63}$/.test(bucket) ||
      !/^https:\/\/[a-z0-9.-]+$/i.test(base) || !accessKeyId || !secretAccessKey
    ) return fail(503);
    const s3 = new AwsClient({
      accessKeyId,
      secretAccessKey,
      region: "auto",
      service: "s3",
      retries: 1,
    });
    const endpoint = "https://" + account + ".r2.cloudflarestorage.com/" +
      bucket + "/";
    const deleting =
      req.headers.get("content-type")?.split(";")[0] === "application/json";
    const limit = deleting ? 2048 : maxSize;
    const length = Number(req.headers.get("content-length"));
    if (length > limit) return fail(413);
    if (!req.body) return fail(400);
    let size = 0;
    const reader = req.body.getReader();
    const chunks: Uint8Array[] = [];
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > limit) {
        await reader.cancel();
        return fail(413);
      }
      chunks.push(value);
    }
    const data = new Uint8Array(size);
    let offset = 0;
    for (const c of chunks) {
      data.set(c, offset);
      offset += c.length;
    }
    if (deleting) {
      const key = ownedKey(
        JSON.parse(new TextDecoder().decode(data))?.delete,
        base,
        id,
      );
      if (!key) return fail(403);
      const response = await s3.fetch(endpoint + key, {
        method: "DELETE",
        redirect: "error",
      });
      return response.ok ? reply({ deleted: true }) : fail(502);
    }
    const params = new URL(req.url).searchParams;
    const folder = params.get("folder") ?? "";
    if (!folders.includes(folder)) return fail(400);
    const type = imageType(data);
    if (!type) return fail(415);
    if (folder === "vaults") {
      const group = params.get("group") ?? "";
      if (!uuid.test(group)) return fail(400);
      const member = await fetch(
        supabase + "/rest/v1/split_members?select=id&limit=1&group_id=eq." +
          group + "&user_id=eq." + id,
        { headers },
      );
      if (!member.ok || !(await member.json()).length) return fail(403);
    }
    const key = ["media", folder, id, crypto.randomUUID() + "." + type[0]].join(
      "/",
    );
    const response = await s3.fetch(endpoint + key, {
      method: "PUT",
      body: data,
      headers: { "Content-Type": type[1] },
      redirect: "error",
    });
    return response.ok ? reply({ url: base + "/" + key }) : fail(502);
  } catch (e) {
    return fail(e instanceof SyntaxError ? 400 : 502);
  }
}
if (import.meta.main || Deno.env.get("DENO_DEPLOYMENT_ID")) Deno.serve(handle);
