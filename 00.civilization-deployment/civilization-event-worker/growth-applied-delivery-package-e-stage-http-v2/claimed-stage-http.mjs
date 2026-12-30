// Private composition. No listener. All ports supplied by a trusted deployment.
import {createHash} from 'node:crypto';
import {isDeepStrictEqual} from 'node:util';
import {actor,packet,createStageHttpBoundary} from './stage-http.mjs';
const need=x=>{if(!x)throw Error('R37E_HTTP_CLAIM_DENIED')};
const identity=a=>Object.fromEntries(Object.entries(a).filter(([k])=>k!=='expires_at'));
const fingerprint=a=>createHash('sha256').update('r37e-http-actor-v1\0').update(JSON.stringify(Object.entries(identity(a)).sort(([a],[b])=>a<b?-1:a>b?1:0))).digest('hex');
export function createClaimedStageHttpBoundary({origin,deployment,authenticate,loadPrepared,claim,execute,clock=()=>Math.floor(Date.now()/1000)}={}){
 need([authenticate,loadPrepared,claim,execute,clock].every(f=>typeof f==='function'));
 // Request scope: never keep request/credentials across HTTP calls.
 return async req=>createStageHttpBoundary({origin,deployment,clock,authenticate,peek:loadPrepared,execute,
  async take(previous,id,digest){
   const fresh=async()=>{const a=actor(await authenticate(req),clock());need(isDeepStrictEqual(identity(a),identity(previous)));const p=packet(await loadPrepared(a,id),a,id,deployment,clock());need(p.preview.preview_sha256===digest);return {a,p};};
   const {a,p}=await fresh();const ok=await claim({operation_id:id,deployment,preview_sha256:digest,actor_sha256:fingerprint(a),expires_at:Math.min(p.preview.expires_at,a.expires_at)});need(typeof ok==='boolean');if(!ok)return null;
   // A committed claim is spent forever. Any later denial/timeout is HOLD, never a retry.
   const post=await fresh();need(isDeepStrictEqual(identity(post.a),identity(a)));return Object.freeze({request:post.p.request,prior_operation_id:post.p.prior});
  }})(req);
}
