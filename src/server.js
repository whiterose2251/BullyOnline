import http from "node:http";
import { URL } from "node:url";
import { AccountApiError, submitSignup, validateRegistration } from "./account-api.js";

function sendJson(response, status, value) {
  const body = JSON.stringify(value);
  response.writeHead(status, {
    "Content-Type": "application/json",
    "Content-Length": Buffer.byteLength(body)
  });
  response.end(body);
}

function getRemoteIp(request) {
  const forwarded = request.headers["x-forwarded-for"];
  if (typeof forwarded === "string" && forwarded.length > 0) {
    return forwarded.split(",")[0].trim();
  }
  return request.socket.remoteAddress ?? "127.0.0.1";
}

async function readBody(request, limit = 16_384) {
  const chunks = [];
  let length = 0;
  for await (const chunk of request) {
    length += chunk.length;
    if (length > limit) throw new Error("Request body is too large.");
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString("utf8");
}

export function startHttpServer({ port, accountApiUrl, store, getStatus }) {
  const server = http.createServer(async (request, response) => {
    const url = new URL(request.url ?? "/", `http://${request.headers.host ?? "localhost"}`);

    if (request.method === "GET" && url.pathname === "/health") {
      const status = getStatus ? getStatus() : { ok: true };
      sendJson(response, status.ok ? 200 : 503, status);
      return;
    }

    if (request.method !== "POST" || url.pathname !== "/api/register") {
      sendJson(response, 404, { error: "Not found." });
      return;
    }

    try {
      const contentType = String(request.headers["content-type"] ?? "").split(";")[0];
      let data;
      if (contentType === "application/json") {
        data = JSON.parse(await readBody(request));
      } else if (
        contentType === "application/x-www-form-urlencoded" ||
        contentType === ""
      ) {
        const parameters = new URLSearchParams(await readBody(request));
        data = Object.fromEntries(parameters);
      } else {
        sendJson(response, 415, { error: "Use JSON or application/x-www-form-urlencoded." });
        return;
      }

      const username = typeof data.username === "string" ? data.username.trim() : "";
      const password = typeof data.password === "string" ? data.password : "";
      const confirm = typeof data.confirm === "string" ? data.confirm : "";
      const validationError = validateRegistration({ username, password, confirm });
      if (validationError) {
        sendJson(response, 400, { error: validationError });
        return;
      }

      const existing = await store.findByUsername(username);
      if (existing) {
        sendJson(response, 409, { error: "This game username is already registered." });
        return;
      }

      await submitSignup({
        baseUrl: accountApiUrl,
        username,
        password,
        confirm,
        remoteIp: getRemoteIp(request)
      });

      const reserved = await store.reserve(`web:${getRemoteIp(request)}:${username}`, username);
      if (!reserved.ok) {
        sendJson(response, 409, { error: reserved.reason });
        return;
      }
      sendJson(response, 201, { ok: true, username });
    } catch (error) {
      if (error instanceof AccountApiError) {
        sendJson(response, error.status, { error: error.message });
      } else if (error instanceof SyntaxError) {
        sendJson(response, 400, { error: "Invalid JSON body." });
      } else {
        console.error(error.message);
        sendJson(response, 503, { error: "Account registration service is unavailable." });
      }
    }
  });

  server.listen(port, "0.0.0.0");
  return server;
}
