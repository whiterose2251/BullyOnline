import { execFileSync } from "node:child_process";
import { pathToFileURL } from "node:url";

const defaultRepository = "whiterose2251/BullyOnline";
const defaultBranch = "main";

export async function checkForUpdates({
  currentSha,
  repository = defaultRepository,
  branch = defaultBranch,
  fetchImpl = fetch
}) {
  if (!/^[\w.-]+\/[\w.-]+$/.test(repository)) {
    throw new Error("BULLY_ONLINE_REPOSITORY must be in owner/repository format.");
  }
  if (!/^[\w./-]+$/.test(branch)) {
    throw new Error("BULLY_ONLINE_BRANCH contains invalid characters.");
  }
  if (!/^[0-9a-f]{40}$/i.test(currentSha)) {
    throw new Error("Could not determine the current 40-character Git revision.");
  }

  const endpoint = new URL(
    `https://api.github.com/repos/${repository}/compare/${currentSha}...${encodeURIComponent(branch)}`
  );
  const response = await fetchImpl(endpoint, {
    headers: {
      Accept: "application/vnd.github+json",
      "User-Agent": "BullyOnline-update-check"
    },
    signal: AbortSignal.timeout(10_000)
  });
  if (!response.ok) {
    throw new Error(`GitHub update check failed with HTTP ${response.status}.`);
  }

  const comparison = await response.json();
  return {
    status: comparison.status,
    currentSha,
    latestSha: comparison.head_commit?.sha ?? comparison.merge_base_commit?.sha,
    aheadBy: comparison.ahead_by,
    behindBy: comparison.behind_by,
    commits: comparison.commits ?? []
  };
}

async function main() {
  const repository = process.env.BULLY_ONLINE_REPOSITORY ?? defaultRepository;
  const branch = process.env.BULLY_ONLINE_BRANCH ?? defaultBranch;
  const currentSha =
    process.env.BULLY_ONLINE_REVISION ??
    execFileSync("git", ["rev-parse", "HEAD"], { encoding: "utf8" }).trim();
  const result = await checkForUpdates({ currentSha, repository, branch });

  if (result.status === "ahead") {
    console.log(`Update available: ${result.aheadBy} commit(s) behind ${repository}/${branch}.`);
    console.log(`Latest revision: ${result.latestSha}`);
    console.log("Update your checkout, then rebuild/restart: git pull && docker compose up --build -d");
  } else if (result.status === "identical") {
    console.log(`Up to date at ${result.latestSha ?? currentSha}.`);
  } else if (result.status === "behind") {
    console.log("This checkout is ahead of the selected upstream branch; no update is available.");
  } else {
    console.log("This checkout and the selected upstream branch have diverged; review before updating.");
    console.log(`Latest upstream revision: ${result.latestSha ?? "unknown"}`);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(`Update check failed: ${error.message}`);
    process.exitCode = 1;
  });
}
