// /decorate endpoint: streams Server-Sent Events as Claude orchestrates
// Sketchfab search and/or Meshy 3D generation in response to the user prompt.
//
// Flow per request:
//   1. Receive { prompt, conversation_id, user_choice? }
//   2. Run a Claude tool-use loop. Available tools:
//        - search_sketchfab(query, max_polys?)
//        - generate_3d_meshy(prompt)
//        - ask_user(question, options[])
//        - finalize(model_url, display_name, suggested_scale_meters?)
//   3. Stream tool calls back to the iOS client as SSE events.
//   4. When Claude calls `finalize`, emit a `finalize` event and end the stream.
//
// State across `ask_user` rounds is keyed by `conversation_id` in the
// in-memory `CONVERSATIONS` map. For multi-instance deployments swap to
// Cloudflare KV / Durable Objects.

import Anthropic from "@anthropic-ai/sdk";
import { searchSketchfab, type Candidate } from "./tools/sketchfab";
import { startMeshyJob, pollMeshy } from "./tools/meshy";

interface Env {
  CLAUDE_API_KEY: string;
  CLAUDE_MODEL: string;
  SKETCHFAB_TOKEN: string;
  MESHY_API_KEY: string;
}

interface DecorateRequest {
  prompt: string;
  conversation_id: string;
  user_choice?: {
    ask_user_id?: string;
    chosen_option_id?: string;
    chosen_candidate_id?: string;
  };
}

type Msg = Anthropic.MessageParam;

const CONVERSATIONS = new Map<string, Msg[]>();
const CANDIDATE_CACHE = new Map<string, Candidate[]>();

const SYSTEM_PROMPT = `You are an interior decor assistant inside an AR app.
Given a user's natural-language description of a piece of decor, your job is to
produce ONE 3D model that they can place in their room.

Decision policy:
1. Call search_sketchfab first with a tight, descriptive query.
2. If results look like a strong match, call finalize with the best one.
3. If results are weak or the user's description is unusual/imaginary, call
   ask_user to offer them: pick one of the search results, OR generate a fresh
   3D model with Meshy (~90s).
4. Only call generate_3d_meshy after the user has consented via ask_user.
5. Always end with finalize. Provide a sensible suggested_scale_meters
   (the model's intended real-world height in meters) — e.g. 0.45 for a
   coffee table, 1.8 for a tall lamp, 0.3 for a small plant.

Be decisive. Don't call search more than twice.`;

const TOOLS: Anthropic.Tool[] = [
  {
    name: "search_sketchfab",
    description: "Search Sketchfab for downloadable 3D models matching a query.",
    input_schema: {
      type: "object",
      properties: {
        query: { type: "string", description: "Concise visual description, e.g. 'mid-century walnut coffee table'." },
        max_polys: { type: "integer", description: "Optional poly budget for mobile AR. Default 100000." },
      },
      required: ["query"],
    },
  },
  {
    name: "generate_3d_meshy",
    description: "Generate a brand-new 3D model from a text prompt via Meshy. Takes ~90s.",
    input_schema: {
      type: "object",
      properties: {
        prompt: { type: "string", description: "Detailed text-to-3D prompt." },
      },
      required: ["prompt"],
    },
  },
  {
    name: "ask_user",
    description: "Ask the user a multiple-choice question. Use when uncertain whether to use a search result or generate a new model.",
    input_schema: {
      type: "object",
      properties: {
        question: { type: "string" },
        options: {
          type: "array",
          items: {
            type: "object",
            properties: {
              id: { type: "string" },
              label: { type: "string" },
              detail: { type: "string" },
            },
            required: ["id", "label"],
          },
        },
      },
      required: ["question", "options"],
    },
  },
  {
    name: "finalize",
    description: "Terminal tool. Hand the chosen model back to the app.",
    input_schema: {
      type: "object",
      properties: {
        model_url: { type: "string" },
        display_name: { type: "string" },
        suggested_scale_meters: { type: "number", description: "Intended real-world height in meters." },
      },
      required: ["model_url", "display_name"],
    },
  },
];

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    if (req.method === "OPTIONS") return new Response(null, { headers: corsHeaders() });
    if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });

    const url = new URL(req.url);
    if (url.pathname !== "/decorate") return new Response("Not found", { status: 404 });

    const body = (await req.json()) as DecorateRequest;
    const { readable, writable } = new TransformStream();
    const writer = writable.getWriter();
    const encoder = new TextEncoder();
    const send = (event: object) =>
      writer.write(encoder.encode(`data: ${JSON.stringify(event)}\n\n`));

    const runner = env.CLAUDE_API_KEY ? runLoop : runStub;
    runner(body, env, send)
      .catch((err) => send({ kind: "error", message: String(err?.message ?? err) }))
      .finally(() => writer.close());

    return new Response(readable, {
      headers: {
        "Content-Type": "text/event-stream",
        "Cache-Control": "no-cache, no-transform",
        Connection: "keep-alive",
        ...corsHeaders(),
      },
    });
  },
};

async function runLoop(
  body: DecorateRequest,
  env: Env,
  send: (event: object) => Promise<void>
) {
  const client = new Anthropic({ apiKey: env.CLAUDE_API_KEY });

  let history = CONVERSATIONS.get(body.conversation_id) ?? [];

  if (body.user_choice) {
    // Continuing after an ask_user — feed the answer back as a tool_result.
    const choice = body.user_choice;
    const cached = CANDIDATE_CACHE.get(body.conversation_id) ?? [];
    const chosenCandidate = choice.chosen_candidate_id
      ? cached.find((c) => c.id === choice.chosen_candidate_id)
      : undefined;
    history.push({
      role: "user",
      content: [
        {
          type: "text",
          text: chosenCandidate
            ? `User picked candidate ${chosenCandidate.id} ("${chosenCandidate.name}", url=${chosenCandidate.download_url}).`
            : `User picked option ${choice.chosen_option_id} for ask ${choice.ask_user_id}.`,
        },
      ],
    });
  } else {
    history = [{ role: "user", content: body.prompt }];
  }

  for (let step = 0; step < 8; step++) {
    const response = await client.messages.create({
      model: env.CLAUDE_MODEL,
      max_tokens: 1024,
      system: [{ type: "text", text: SYSTEM_PROMPT, cache_control: { type: "ephemeral" } }],
      tools: TOOLS,
      messages: history,
    });

    history.push({ role: "assistant", content: response.content });

    const toolUses = response.content.filter(
      (c): c is Anthropic.ToolUseBlock => c.type === "tool_use"
    );
    if (toolUses.length === 0) {
      await send({ kind: "status", message: "Done." });
      break;
    }

    const toolResults: Anthropic.ToolResultBlockParam[] = [];

    for (const use of toolUses) {
      switch (use.name) {
        case "search_sketchfab": {
          const args = use.input as { query: string; max_polys?: number };
          await send({ kind: "status", message: `Searching Sketchfab: ${args.query}` });
          const candidates = await searchSketchfab(args.query, env.SKETCHFAB_TOKEN, {
            maxPolys: args.max_polys ?? 100_000,
          });
          CANDIDATE_CACHE.set(body.conversation_id, candidates);
          await send({
            kind: "candidates",
            candidates: { request_id: use.id, items: candidates },
          });
          toolResults.push({
            type: "tool_result",
            tool_use_id: use.id,
            content: JSON.stringify(
              candidates.map((c) => ({ id: c.id, name: c.name, attribution: c.attribution }))
            ),
          });
          break;
        }
        case "generate_3d_meshy": {
          const args = use.input as { prompt: string };
          const job = await startMeshyJob(args.prompt, env.MESHY_API_KEY);
          await send({
            kind: "generation_started",
            job: { job_id: job.id, prompt: args.prompt, estimated_seconds: job.estimatedSeconds },
          });
          let result = await pollMeshy(job.id, env.MESHY_API_KEY);
          while (result.status === "PENDING" || result.status === "IN_PROGRESS") {
            await send({ kind: "generation_progress", job_id: job.id, progress: result.progress });
            await new Promise((r) => setTimeout(r, 4000));
            result = await pollMeshy(job.id, env.MESHY_API_KEY);
          }
          if (result.status !== "SUCCEEDED" || !result.modelUrl) {
            toolResults.push({
              type: "tool_result",
              tool_use_id: use.id,
              is_error: true,
              content: `Meshy job failed: ${result.status}`,
            });
            break;
          }
          toolResults.push({
            type: "tool_result",
            tool_use_id: use.id,
            content: JSON.stringify({ model_url: result.modelUrl }),
          });
          break;
        }
        case "ask_user": {
          const args = use.input as {
            question: string;
            options: Array<{ id: string; label: string; detail?: string }>;
          };
          await send({
            kind: "ask_user",
            ask_user: { id: use.id, question: args.question, options: args.options },
          });
          // Persist history and yield — the client will call back with user_choice.
          CONVERSATIONS.set(body.conversation_id, history);
          return;
        }
        case "finalize": {
          const args = use.input as {
            model_url: string;
            display_name: string;
            suggested_scale_meters?: number;
          };
          await send({
            kind: "finalize",
            finalize: {
              model_url: args.model_url,
              display_name: args.display_name,
              suggested_scale_meters: args.suggested_scale_meters,
            },
          });
          CONVERSATIONS.delete(body.conversation_id);
          CANDIDATE_CACHE.delete(body.conversation_id);
          return;
        }
        default:
          toolResults.push({
            type: "tool_result",
            tool_use_id: use.id,
            is_error: true,
            content: `Unknown tool: ${use.name}`,
          });
      }
    }

    if (toolResults.length === 0) break;
    history.push({ role: "user", content: toolResults });
  }
}

/// Dev stub: when CLAUDE_API_KEY is unset, walk through a canned SSE flow that
/// exercises every event kind using Apple's publicly hosted AR Quick Look USDZs.
/// Lets the iOS app be developed without burning Claude/Meshy credits.
async function runStub(
  body: DecorateRequest,
  _env: Env,
  send: (event: object) => Promise<void>
) {
  const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
  const APPLE = "https://developer.apple.com/augmented-reality/quick-look/models";

  // If user is answering an ask_user prompt, jump to the chosen branch.
  if (body.user_choice?.chosen_option_id === "use_match") {
    await send({
      kind: "finalize",
      finalize: {
        model_url: `${APPLE}/teapot/teapot.usdz`,
        display_name: "Teapot (stub)",
        suggested_scale_meters: 0.18,
      },
    });
    return;
  }
  if (body.user_choice?.chosen_option_id === "generate") {
    await send({ kind: "status", message: "Generating (stub)…" });
    await send({
      kind: "generation_started",
      job: { job_id: "stub", prompt: "stub", estimated_seconds: 6 },
    });
    for (const p of [0.2, 0.5, 0.8, 1.0]) {
      await sleep(800);
      await send({ kind: "generation_progress", job_id: "stub", progress: p });
    }
    await send({
      kind: "finalize",
      finalize: {
        model_url: `${APPLE}/teapot/teapot.usdz`,
        display_name: "Teapot (stub generated)",
        suggested_scale_meters: 0.25,
      },
    });
    return;
  }

  const prompt = body.prompt.toLowerCase();
  await send({ kind: "status", message: `Searching (stub): ${body.prompt}` });
  await sleep(600);

  // Toy keyword router → which Apple sample to surface.
  const pick = prompt.includes("chair") || prompt.includes("seat")
    ? { url: `${APPLE}/chair_swan/chair_swan.usdz`, name: "Swan Chair", height: 0.85 }
    : prompt.includes("lamp") || prompt.includes("light")
    ? { url: `${APPLE}/lamp/lamp.usdz`, name: "Floor Lamp", height: 1.6 }
    : prompt.includes("plant") || prompt.includes("flower")
    ? { url: `${APPLE}/flower_tulip/flower_tulip.usdz`, name: "Tulip", height: 0.3 }
    : { url: `${APPLE}/teapot/teapot.usdz`, name: "Teapot", height: 0.18 };

  // 50/50 between direct finalize and ask_user branch, deterministic by prompt length.
  if (prompt.length % 2 === 0) {
    await send({
      kind: "candidates",
      candidates: {
        request_id: "stub",
        items: [
          {
            id: "stub-1",
            name: pick.name,
            thumbnail_url: `${APPLE}/${pick.name.split(" ")[0].toLowerCase()}/thumbnail.png`,
            download_url: pick.url,
            suggested_scale_meters: pick.height,
            attribution: "Apple Quick Look samples (stub)",
          },
        ],
      },
    });
    await sleep(300);
    await send({
      kind: "finalize",
      finalize: {
        model_url: pick.url,
        display_name: pick.name,
        suggested_scale_meters: pick.height,
      },
    });
  } else {
    await send({
      kind: "ask_user",
      ask_user: {
        id: "stub-ask",
        question: "Couldn't find a perfect match. Pick one of these, or generate?",
        options: [
          { id: "use_match", label: `Use "${pick.name}"`, detail: "Closest Apple sample" },
          { id: "generate", label: "Generate with Meshy", detail: "~6s in stub mode" },
        ],
      },
    });
  }
}

function corsHeaders(): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, Accept",
  };
}
