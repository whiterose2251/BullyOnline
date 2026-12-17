import test from "node:test";
import assert from "node:assert/strict";
import { validateRegistration } from "../src/account-api.js";

test("accepts a valid registration", () => {
  assert.equal(
    validateRegistration({
      username: "Bulldog_1",
      password: "correct-horse",
      confirm: "correct-horse"
    }),
    null
  );
});

test("rejects invalid usernames", () => {
  assert.match(
    validateRegistration({
      username: "bad username",
      password: "correct-horse",
      confirm: "correct-horse"
    }),
    /Username/
  );
});

test("rejects mismatched passwords", () => {
  assert.match(
    validateRegistration({
      username: "Bulldog",
      password: "correct-horse",
      confirm: "different-password"
    }),
    /match/
  );
});

test("rejects short passwords", () => {
  assert.match(
    validateRegistration({
      username: "Bulldog",
      password: "123",
      confirm: "123"
    }),
    /Password/
  );
});
