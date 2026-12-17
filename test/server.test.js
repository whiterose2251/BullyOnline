import test from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import { startHttpServer } from "../src/server.js";

async function requestHealth(server) {
  const { port } = server.address();
  return new Promise((resolve, reject) => {
    http
      .get(`http://127.0.0.1:${port}/health`, (response) => {
        let body = "";
        response.setEncoding("utf8");
        response.on("data", (chunk) => {
          body += chunk;
        });
        response.on("end", () => resolve({ status: response.statusCode, body: JSON.parse(body) }));
      })
      .on("error", reject);
  });
}

for (const gameServerRunning of [true, false]) {
  test(`health endpoint reports game server running=${gameServerRunning}`, async () => {
    const server = startHttpServer({
      port: 0,
      accountApiUrl: "https://127.0.0.1:17018",
      store: {},
      getStatus: () => ({ ok: gameServerRunning, gameServerRunning })
    });

    await new Promise((resolve) => server.once("listening", resolve));
    try {
      const response = await requestHealth(server);
      assert.equal(response.status, gameServerRunning ? 200 : 503);
      assert.equal(response.body.gameServerRunning, gameServerRunning);
    } finally {
      await new Promise((resolve, reject) =>
        server.close((error) => (error ? reject(error) : resolve()))
      );
    }
  });
}
