import { spawn } from "node:child_process";
import path from "node:path";
import { AccountStore } from "./account-store.js";
import { startDiscordBot } from "./discord-bot.js";
import { startHttpServer } from "./server.js";

const httpPort = Number(process.env.HTTP_PORT ?? 3000);
const accountApiUrl = process.env.ACCOUNT_API_URL ?? "https://127.0.0.1:17018";
const store = new AccountStore(
  process.env.ACCOUNT_STORE_FILE ?? path.join(process.cwd(), "data/accounts-map.json")
);

await store.init();

let gameRunning = false;

const httpServer = startHttpServer({
  port: httpPort,
  accountApiUrl,
  store,
  launcherVersion: process.env.LAUNCHER_VERSION,
  launcherExecutablePath:
    process.env.LAUNCHER_EXE_PATH ?? path.join(process.cwd(), "launcher", "BullyOnlineLauncher.exe"),
  getStatus: () => ({
    ok: gameRunning,
    gameServerRunning: gameRunning
  })
});
const discordClient = await startDiscordBot({ store, accountApiUrl });

const gameServer = spawn("./derpy_script_server", [], {
  cwd: "/server",
  stdio: "inherit"
});
gameServer.on("spawn", () => {
  gameRunning = true;
  console.log("Game server started.");
});

gameServer.on("error", (error) => {
  console.error(`Failed to start game server: ${error.message}`);
  gameRunning = false;
  if (!shuttingDown) process.exit(1);
});

gameServer.on("exit", (code, signal) => {
  gameRunning = false;
  if (signal) {
    console.log(`Game server stopped by ${signal}.`);
  } else {
    console.log(`Game server exited with code ${code}.`);
  }
  if (!shuttingDown) process.exit(code ?? 1);
});

let shuttingDown = false;

function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  console.log(`Received ${signal}; shutting down.`);
  httpServer.close();
  discordClient?.destroy();
  if (gameServer.exitCode === null) gameServer.kill("SIGTERM");

  setTimeout(() => process.exit(0), 5_000).unref();
}

process.on("SIGINT", () => shutdown("SIGINT"));
process.on("SIGTERM", () => shutdown("SIGTERM"));
