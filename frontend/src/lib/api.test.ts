import { describe, expect, it } from "vitest";

import { buildQuery } from "./api";

describe("buildQuery", () => {
  it("skips empty values and encodes the rest", () => {
    expect(buildQuery({ page: 1, search: "", country: undefined, q: "a b" })).toBe(
      "?page=1&q=a+b",
    );
  });

  it("returns an empty string when there is nothing to send", () => {
    expect(buildQuery({})).toBe("");
  });
});
