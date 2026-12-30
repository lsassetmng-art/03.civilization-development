import { dispatchAuth } from "../../../../../lib/auth-route-runtime.mjs";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function GET(request: Request) {
  return dispatchAuth("documents", request);
}
