import { readFileSync } from "node:fs";

const MAX_REQUEST_BYTES = 1024 * 1024;
const MODEL_ID = /^[a-zA-Z0-9][a-zA-Z0-9_./:-]{0,127}$/;
const READ_ENDPOINTS = new Set(["/v1/models", "/api/tags", "/api/version"]);
const WRITE_ENDPOINTS = new Set(["/v1/chat/completions", "/api/chat", "/api/generate", "/api/show"]);

export function loadSettings() {
  const path = process.env.TYPEWHISPER_ROUTER_CONFIG ?? new URL("./router-settings.json", import.meta.url);
  const options = JSON.parse(readFileSync(path, "utf8"));
  for (const field of ["dictationModel", "rewriteModel", "memoryModel"]) {
    if (field !== "dictationModel" && options[field] === undefined) continue;
    const model = options[field];
    if (typeof model !== "string" || !MODEL_ID.test(model) || /:cloud$|-cloud$/i.test(model)) {
      throw new Error(`Invalid local model ID in ${field}`);
    }
  }
  for (const field of ["enableNetworkQueries", "enableReminders"]) {
    if (typeof options[field] !== "boolean") throw new Error(`Expected boolean ${field}`);
  }
  if (!Array.isArray(options.staticTriggers) || !options.staticTriggers.every(item =>
    item && typeof item.output === "string" && Array.isArray(item.phrases) &&
    item.phrases.length && item.phrases.every(phrase => typeof phrase === "string" && phrase.trim())
  )) throw new Error("Invalid staticTriggers configuration");
  return options;
}

export function requestAllowed(req, port) {
  const localHosts = [`127.0.0.1:${port}`, `localhost:${port}`];
  if (!localHosts.includes(req.headers.host) || req.headers.origin || req.headers["sec-fetch-site"]) {
    return { status: 403, message: "Only direct local requests are accepted" };
  }
  if (["GET", "HEAD"].includes(req.method) && READ_ENDPOINTS.has(req.url)) return null;
  if (req.method === "POST" && WRITE_ENDPOINTS.has(req.url)) return null;
  return { status: 404, message: "Endpoint unavailable" };
}

function inputError(status, message) {
  return Object.assign(new Error(message), { status });
}

export async function readJSONBody(req) {
  if (["GET", "HEAD"].includes(req.method)) return Buffer.alloc(0);
  if (req.headers["content-type"]?.split(";")[0].trim().toLowerCase() !== "application/json") {
    req.resume();
    throw inputError(415, "Expected application/json");
  }
  let size = 0;
  const chunks = [];
  for await (const chunk of req.iterator({ destroyOnReturn: false })) {
    size += chunk.length;
    if (size > MAX_REQUEST_BYTES) {
      req.resume();
      throw inputError(413, "Request too large");
    }
    chunks.push(chunk);
  }
  const raw = Buffer.concat(chunks, size);
  let parsed;
  try { parsed = JSON.parse(raw); }
  catch { throw inputError(400, "Invalid JSON request"); }
  if (!parsed || Array.isArray(parsed) || typeof parsed !== "object") {
    throw inputError(400, "Expected JSON object");
  }
  if (parsed.model !== undefined && (typeof parsed.model !== "string" ||
    !MODEL_ID.test(parsed.model) || /:cloud$|-cloud$/i.test(parsed.model))) {
    throw inputError(400, "Expected an installed local Ollama model");
  }
  return raw;
}
