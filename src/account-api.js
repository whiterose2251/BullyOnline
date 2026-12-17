import https from "node:https";
import { readFileSync } from "node:fs";
import tls from "node:tls";
import { URLSearchParams } from "node:url";

export class AccountApiError extends Error {
  constructor(status, message) {
    super(message);
    this.name = "AccountApiError";
    this.status = status;
  }
}

export function validateRegistration({ username, password, confirm }) {
  if (
    typeof username !== "string" ||
    typeof password !== "string" ||
    typeof confirm !== "string"
  ) {
    return "Username, password, and confirmation are required.";
  }
  if (!/^[A-Za-z0-9_-]{3,24}$/.test(username)) {
    return "Username must be 3-24 characters using letters, numbers, underscores, or hyphens.";
  }
  if (password.length < 8 || password.length > 128) {
    return "Password must be 8-128 characters.";
  }
  if (password !== confirm) {
    return "Passwords do not match.";
  }
  return null;
}

export function submitSignup({
  baseUrl = "https://127.0.0.1:17018",
  username,
  password,
  confirm,
  remoteIp = "127.0.0.1",
  tlsServerName = process.env.ACCOUNT_API_TLS_SERVERNAME,
  caFile = process.env.ACCOUNT_API_CA_FILE,
  timeoutMs = 10_000
}) {
  const validationError = validateRegistration({ username, password, confirm });
  if (validationError) {
    return Promise.reject(new AccountApiError(400, validationError));
  }

  const body = new URLSearchParams({ username, password, confirm }).toString();
  const url = new URL("/signup", baseUrl);
  if (url.protocol !== "https:") {
    return Promise.reject(new AccountApiError(400, "The account API must use HTTPS."));
  }

  const ca = caFile ? readFileSync(caFile) : undefined;

  return new Promise((resolve, reject) => {
    const request = https.request(
      {
        protocol: url.protocol,
        hostname: url.hostname,
        port: url.port,
        path: url.pathname,
        method: "POST",
        timeout: timeoutMs,
        rejectUnauthorized: true,
        servername: tlsServerName || undefined,
        ca,
        checkServerIdentity: tlsServerName
          ? (_hostname, certificate) => tls.checkServerIdentity(tlsServerName, certificate)
          : undefined,
        headers: {
          "Content-Type": "application/x-www-form-urlencoded",
          "Content-Length": Buffer.byteLength(body),
          "X-Real-IP": remoteIp,
          "Connection": "close"
        }
      },
      (response) => {
        let responseBody = "";
        response.setEncoding("utf8");
        response.on("data", (chunk) => {
          responseBody += chunk;
        });
        response.on("end", () => {
          const status = response.statusCode ?? 500;
          const message =
            responseBody.trim() || (status === 200 ? "Account created." : "Account registration failed.");
          if (status >= 200 && status < 300) {
            resolve({ status, message });
          } else {
            reject(new AccountApiError(status, message));
          }
        });
      }
    );

    request.on("timeout", () => request.destroy(new Error("Account API timed out.")));
    request.on("error", reject);
    request.end(body);
  });
}
