// Meshy text-to-3D.
//
// API docs: https://docs.meshy.ai/api/text-to-3d
// Two-stage flow: preview (fast, lo-fi) → refine (slower, textured).
// For v1 we just use preview and skip refine to keep generation under ~90s.

export interface MeshyJob {
  id: string;
  estimatedSeconds: number;
}

export interface MeshyResult {
  status: "PENDING" | "IN_PROGRESS" | "SUCCEEDED" | "FAILED";
  progress: number;
  modelUrl?: string;
}

export async function startMeshyJob(prompt: string, key: string): Promise<MeshyJob> {
  const res = await fetch("https://api.meshy.ai/v2/text-to-3d", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${key}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      mode: "preview",
      prompt,
      art_style: "realistic",
      negative_prompt: "low quality, low resolution, low poly, ugly",
    }),
  });
  if (!res.ok) throw new Error(`Meshy start failed: ${res.status} ${await res.text()}`);
  const json = (await res.json()) as { result: string };
  return { id: json.result, estimatedSeconds: 90 };
}

export async function pollMeshy(jobId: string, key: string): Promise<MeshyResult> {
  const res = await fetch(`https://api.meshy.ai/v2/text-to-3d/${jobId}`, {
    headers: { Authorization: `Bearer ${key}` },
  });
  if (!res.ok) throw new Error(`Meshy poll failed: ${res.status}`);
  const json = (await res.json()) as {
    status: MeshyResult["status"];
    progress: number;
    model_urls?: { usdz?: string; glb?: string };
  };
  return {
    status: json.status,
    progress: json.progress / 100,
    modelUrl: json.model_urls?.usdz ?? json.model_urls?.glb,
  };
}
