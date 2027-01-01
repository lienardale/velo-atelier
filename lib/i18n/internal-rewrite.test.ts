import { NextResponse } from "next/server";
import { describe, expect, it } from "vitest";

import { keepRewriteInternal } from "@/lib/i18n/internal-rewrite";

const PUBLIC = "https://velo.example.test";
const LISTENS_ON = "https://0.0.0.0:3000";

describe("keepRewriteInternal", () => {
  it("puts a rewrite back on the origin Next gave the request, path and query kept", () => {
    // What next-intl answers to /en/shop once Auth.js has put AUTH_URL's origin
    // on the request.
    const response = NextResponse.rewrite(`${PUBLIC}/en/acheter?item=a%20b&x=1`);
    keepRewriteInternal(response, LISTENS_ON);
    expect(response.headers.get("x-middleware-rewrite")).toBe(
      `${LISTENS_ON}/en/acheter?item=a%20b&x=1`,
    );
  });

  it("changes nothing when the two origins are the same, as on Vercel", () => {
    const response = NextResponse.rewrite(`${PUBLIC}/en/acheter?item=1`);
    const before = [...response.headers];
    keepRewriteInternal(response, PUBLIC);
    expect([...response.headers]).toEqual(before);
  });

  it("leaves a redirect on the public address", () => {
    const response = NextResponse.redirect(`${PUBLIC}/fr`);
    keepRewriteInternal(response, LISTENS_ON);
    expect(response.headers.get("location")).toBe(`${PUBLIC}/fr`);
    expect(response.headers.has("x-middleware-rewrite")).toBe(false);
  });
});
