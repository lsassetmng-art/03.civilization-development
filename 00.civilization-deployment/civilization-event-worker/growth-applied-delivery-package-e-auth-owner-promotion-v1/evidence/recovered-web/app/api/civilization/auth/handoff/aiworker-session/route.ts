import { dispatchHandoff } from "../../../../../../lib/auth-route-runtime.mjs";

export const runtime="nodejs";
export const dynamic="force-dynamic";

export async function POST(request:Request){
  return dispatchHandoff("aiworker-session",request);
}
