const http = require("http");

const host = "0.0.0.0";
const port = Number(process.env.PORT || 8787);

const models = [
  {
    id: "chair",
    name: "Modern Chair",
    url: "https://developer.apple.com/augmented-reality/quick-look/models/chair_swan/chair_swan.usdz",
    thumbnailURL: "https://developer.apple.com/augmented-reality/quick-look/models/chair_swan/chair_swan_2x.jpg",
    source: "Apple AR Quick Look",
    license: "Sample",
  },
  {
    id: "lamp",
    name: "Table Lamp",
    url: "https://developer.apple.com/augmented-reality/quick-look/models/gramophone/gramophone.usdz",
    thumbnailURL: "https://developer.apple.com/augmented-reality/quick-look/models/gramophone/gramophone_2x.jpg",
    source: "Apple AR Quick Look",
    license: "Sample",
  },
  {
    id: "plant",
    name: "Tulip Pot",
    url: "https://developer.apple.com/augmented-reality/quick-look/models/tulip/flower_tulip.usdz",
    thumbnailURL: "https://developer.apple.com/augmented-reality/quick-look/models/tulip/flower_tulip_2x.jpg",
    source: "Apple AR Quick Look",
    license: "Sample",
  },
];

function sendJSON(res, status, body) {
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "access-control-allow-origin": "*",
    "access-control-allow-methods": "GET,POST,OPTIONS",
    "access-control-allow-headers": "content-type",
  });
  res.end(JSON.stringify(body, null, 2));
}

function sendSSE(res, event) {
  res.write(`data: ${JSON.stringify(event)}\n\n`);
}

function handleDecorate(req, res) {
  let raw = "";
  req.on("data", chunk => {
    raw += chunk;
  });
  req.on("end", () => {
    let prompt = "decor item";
    try {
      const body = JSON.parse(raw || "{}");
      prompt = String(body.prompt || prompt);
    } catch {}

    const lower = prompt.toLowerCase();
    const picked =
      lower.includes("plant") || lower.includes("flower") ? models[2] :
      lower.includes("lamp") || lower.includes("light") ? models[1] :
      models[0];

    res.writeHead(200, {
      "content-type": "text/event-stream; charset=utf-8",
      "cache-control": "no-cache, no-transform",
      "connection": "keep-alive",
      "access-control-allow-origin": "*",
    });

    sendSSE(res, { type: "status", message: `Searching for "${prompt}"...` });
    setTimeout(() => sendSSE(res, { type: "candidates", candidates: models }), 250);
    setTimeout(() => sendSSE(res, {
      type: "finalize",
      modelURL: picked.url,
      displayName: picked.name,
      suggestedScaleMeters: picked.id === "plant" ? 0.45 : 0.8,
    }), 500);
    setTimeout(() => res.end(), 650);
  });
}

const server = http.createServer((req, res) => {
  if (req.method === "OPTIONS") {
    res.writeHead(204, {
      "access-control-allow-origin": "*",
      "access-control-allow-methods": "GET,POST,OPTIONS",
      "access-control-allow-headers": "content-type",
    });
    res.end();
    return;
  }

  if (req.method === "GET" && req.url === "/") {
    sendJSON(res, 200, {
      ok: true,
      service: "HomeDecorAR local stub proxy",
      decorateEndpoint: "POST /decorate",
      examples: ["blue armchair", "warm table lamp", "small plant"],
    });
    return;
  }

  if (req.method === "POST" && req.url === "/decorate") {
    handleDecorate(req, res);
    return;
  }

  sendJSON(res, 404, { error: "Not found" });
});

server.listen(port, host, () => {
  console.log(`HomeDecorAR stub proxy listening on http://10.0.0.15:${port}`);
  console.log(`Also reachable on http://localhost:${port} from this Mac`);
});
