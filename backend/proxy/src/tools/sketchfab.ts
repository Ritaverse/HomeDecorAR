// Sketchfab search + download.
//
// API docs: https://docs.sketchfab.com/data-api/
// We filter for downloadable models and prefer USDZ archives where possible.

export interface Candidate {
  id: string;
  name: string;
  thumbnail_url: string;
  download_url: string;
  suggested_scale_meters?: number;
  attribution?: string;
}

interface SearchHit {
  uid: string;
  name: string;
  thumbnails?: { images?: Array<{ url: string; size: number }> };
  user?: { displayName?: string };
  isDownloadable?: boolean;
}

export async function searchSketchfab(
  query: string,
  token: string,
  opts: { maxPolys?: number; limit?: number } = {}
): Promise<Candidate[]> {
  const params = new URLSearchParams({
    type: "models",
    q: query,
    downloadable: "true",
    archives_flavours: "false",
    sort_by: "-likeCount",
    count: String(opts.limit ?? 6),
  });
  if (opts.maxPolys) params.set("max_face_count", String(opts.maxPolys));

  const res = await fetch(`https://api.sketchfab.com/v3/search?${params}`, {
    headers: { Authorization: `Token ${token}` },
  });
  if (!res.ok) throw new Error(`Sketchfab search failed: ${res.status}`);
  const json = (await res.json()) as { results: SearchHit[] };

  const results = await Promise.all(
    json.results.filter((h) => h.isDownloadable).slice(0, opts.limit ?? 6).map(async (hit) => {
      const dl = await getDownloadURL(hit.uid, token);
      if (!dl) return null;
      const thumb = hit.thumbnails?.images?.sort((a, b) => b.size - a.size).find((i) => i.size > 200_000)
        ?? hit.thumbnails?.images?.[0];
      const candidate: Candidate = {
        id: hit.uid,
        name: hit.name,
        thumbnail_url: thumb?.url ?? "",
        download_url: dl,
        attribution: hit.user?.displayName ? `by ${hit.user.displayName}` : undefined,
      };
      return candidate;
    })
  );
  return results.filter((c): c is Candidate => c !== null);
}

async function getDownloadURL(uid: string, token: string): Promise<string | null> {
  const res = await fetch(`https://api.sketchfab.com/v3/models/${uid}/download`, {
    headers: { Authorization: `Token ${token}` },
  });
  if (!res.ok) return null;
  const json = (await res.json()) as {
    usdz?: { url: string };
    gltf?: { url: string };
    source?: { url: string };
  };
  return json.usdz?.url ?? json.gltf?.url ?? json.source?.url ?? null;
}
