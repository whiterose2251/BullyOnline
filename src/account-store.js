import { mkdir, readFile, rename, writeFile } from "node:fs/promises";
import path from "node:path";

export class AccountStore {
  constructor(filePath) {
    this.filePath = filePath;
  }

  async init() {
    await mkdir(path.dirname(this.filePath), { recursive: true });
    await this._read();
  }

  async _read() {
    try {
      const value = await readFile(this.filePath, "utf8");
      const parsed = JSON.parse(value);
      return parsed && typeof parsed === "object" ? parsed : {};
    } catch (error) {
      if (error.code === "ENOENT") return {};
      throw error;
    }
  }

  async _write(value) {
    const temporaryPath = `${this.filePath}.tmp`;
    await writeFile(temporaryPath, JSON.stringify(value, null, 2), "utf8");
    await rename(temporaryPath, this.filePath);
  }

  async findByDiscordId(discordId) {
    const store = await this._read();
    return store.discord?.[discordId] ?? null;
  }

  async findByUsername(username) {
    const store = await this._read();
    const normalized = username.toLowerCase();
    return store.usernames?.[normalized] ?? null;
  }

  async reserve(discordId, username) {
    const store = await this._read();
    store.discord ??= {};
    store.usernames ??= {};

    const normalized = username.toLowerCase();
    if (store.discord[discordId]) {
      return { ok: false, reason: "This Discord account is already registered." };
    }
    if (store.usernames[normalized]) {
      return { ok: false, reason: "This game username is already registered." };
    }

    store.discord[discordId] = {
      username,
      createdAt: new Date().toISOString()
    };
    store.usernames[normalized] = discordId;
    await this._write(store);
    return { ok: true };
  }
}
