import { dispatchAuth } from "../../../../../lib/auth-route-runtime.mjs";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function POST(request: Request) {
  return dispatchAuth("signup", request);
}
