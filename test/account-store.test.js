import test from "node:test";
import assert from "node:assert/strict";
import os from "node:os";
import path from "node:path";
import { AccountStore } from "../src/account-store.js";

test("persistently reserves Discord and username mappings", async () => {
  const store = new AccountStore(
    path.join(os.tmpdir(), `bully-account-store-${process.pid}-${Date.now()}.json`)
  );
  await store.init();

  assert.equal((await store.reserve("discord-123", "Bulldog")).ok, true);
  assert.equal((await store.findByDiscordId("discord-123"))?.username, "Bulldog");
  assert.equal(await store.findByUsername("bulldog"), "discord-123");

  assert.equal(
    (await store.reserve("discord-456", "BULLDOG")).reason,
    "This game username is already registered."
  );
});
