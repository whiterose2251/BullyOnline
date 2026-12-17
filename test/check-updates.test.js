import test from "node:test";
import assert from "node:assert/strict";
import { checkForUpdates } from "../src/check-updates.js";

const currentSha = "a".repeat(40);

test("reports the GitHub comparison status and revision counts", async () => {
  const result = await checkForUpdates({
    currentSha,
    fetchImpl: async (url, options) => {
      assert.match(url.href, new RegExp(`${currentSha}\\.\\.\\.main$`));
      assert.equal(options.headers.Accept, "application/vnd.github+json");
      return new Response(
        JSON.stringify({
          status: "ahead",
          ahead_by: 2,
          behind_by: 0,
          head_commit: { sha: "b".repeat(40) },
          commits: []
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }
  });

  assert.equal(result.status, "ahead");
  assert.equal(result.aheadBy, 2);
  assert.equal(result.latestSha, "b".repeat(40));
});

test("rejects malformed repository names before making a request", async () => {
  await assert.rejects(
    checkForUpdates({
      currentSha,
      repository: "not/a/valid/repository",
      fetchImpl: () => assert.fail("fetch must not be called")
    }),
    /owner\/repository/
  );
});

test("reports GitHub API failures explicitly", async () => {
  await assert.rejects(
    checkForUpdates({
      currentSha,
      fetchImpl: async () => new Response("", { status: 503 })
    }),
    /HTTP 503/
  );
});
