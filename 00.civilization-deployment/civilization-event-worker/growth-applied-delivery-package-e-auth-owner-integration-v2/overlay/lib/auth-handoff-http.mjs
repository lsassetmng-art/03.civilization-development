import {timingSafeEqual} from 'node:crypto';
import {sessionRevision} from './auth-session-revision.mjs';

const COOKIE='__Host-civilization_auth_session_v1';
const PREFIX='/api/civilization/auth/';
const MAX_BODY=8192;

const callbacks=Object.freeze({
  persona:'/api/persona/auth/callback',
  aiworker:'/api/civilization/auth/callback'
});

function response(status,error,extra={}){
  return Response.json({
    ok:status===200,
    ...(error?{error}:{}),
    ...extra
  },{
    status,
    headers:{
      'Cache-Control':'private, no-store, max-age=0',
      'Referrer-Policy':'no-referrer',
      'X-Content-Type-Options':'nosniff',
      'Content-Security-Policy':
        "default-src 'none'; frame-ancestors 'none'"
    }
  });
}

function key(value){
  if(
    typeof value!=='string' ||
    !/^[A-Za-z0-9_-]{43}$/.test(value)
  ) throw new Error('HANDOFF_KEY_INVALID');

  const decoded=Buffer.from(value,'base64url');

  if(
    decoded.length!==32 ||
    decoded.toString('base64url')!==value
  ) throw new Error('HANDOFF_KEY_INVALID');

  return decoded;
}

function origin(value){
  const url=new URL(value);

  if(
    url.protocol!=='https:' ||
    url.username || url.password ||
    url.pathname!=='/' ||
    url.search || url.hash
  ) throw new Error('HANDOFF_ORIGIN_INVALID');

  return url.origin;
}

function config(env){
  const persona=key(
    env.CIVILIZATION_AUTH_PERSONA_EXCHANGE_KEY
  );

  const aiworker=key(
    env.CIVILIZATION_AUTH_AIWORKER_EXCHANGE_KEY
  );

  const ingress=key(
    env.CIVILIZATION_AUTH_INGRESS_KEY
  );

  const hmac=key(
    env.CIVILIZATION_AUTH_HMAC_KEY
  );

  const keys=[persona,aiworker,ingress,hmac];

  for(let i=0;i<keys.length;i++){
    for(let j=i+1;j<keys.length;j++){
      if(timingSafeEqual(keys[i],keys[j])){
        throw new Error('HANDOFF_KEY_SEPARATION_REQUIRED');
      }
    }
  }

  return {
    keys:{persona,aiworker},
    origins:{
      persona:origin(
        env.CIVILIZATION_PORTAL_PUBLIC_BASE_URL
      ),
      aiworker:origin(
        env.AIWORKEROS_PUBLIC_BASE_URL
      )
    }
  };
}

function authorized(request,expected){
  try{
    const raw=request.headers.get('authorization');

    if(!raw?.startsWith('Bearer ')) return false;

    return timingSafeEqual(
      key(raw.slice(7)),expected
    );
  }catch{
    return false;
  }
}

function cookie(request){
  const values=[];

  for(const item of (
    request.headers.get('cookie')||''
  ).split(';')){
    const index=item.indexOf('=');

    if(index<0) continue;

    if(item.slice(0,index).trim()===COOKIE){
      values.push(item.slice(index+1).trim());
    }
  }

  if(values.length!==1) return null;

  try{
    key(values[0]);
    return values[0];
  }catch{
    return null;
  }
}

function one(params,name){
  const values=params.getAll(name);

  return values.length===1?values[0]:null;
}

async function readBody(request,expectedKeys='code,code_verifier,state'){
  const type=request.headers.get('content-type')||'';

  if(
    type.split(';')[0].trim().toLowerCase()
      !=='application/json'
  ) throw new Error('INVALID_CONTENT_TYPE');

  const length=request.headers.get('content-length');

  if(
    length!==null &&
    (!/^[0-9]+$/.test(length) ||
      Number(length)>MAX_BODY)
  ) throw new Error('BODY_LIMIT');

  if(!request.body) throw new Error('BODY_REQUIRED');

  const reader=request.body.getReader();
  const chunks=[];
  let size=0;

  try{
    while(true){
      const {done,value}=await reader.read();

      if(done) break;

      size+=value.byteLength;

      if(size>MAX_BODY){
        void reader.cancel().catch(()=>{});
        throw new Error('BODY_LIMIT');
      }

      chunks.push(Buffer.from(value));
    }
  }finally{
    reader.releaseLock();
  }

  const value=JSON.parse(
    new TextDecoder('utf-8',{fatal:true})
      .decode(Buffer.concat(chunks))
  );

  if(
    !value ||
    typeof value!=='object' ||
    Array.isArray(value) ||
    Object.keys(value).sort().join(',')
      !==expectedKeys
  ) throw new Error('INVALID_BODY');

  return value;
}

export function createHandoffHttpHandlers({
  getService,getSession,verifyIngress,env=process.env
}){
  if(
    typeof getService!=='function' || typeof getSession!=='function' ||
    typeof verifyIngress!=='function'
  ) throw new Error('HANDOFF_DEPENDENCY_INVALID');

  return async function dispatch(operation,request){
    if(env.CIVILIZATION_AUTH_HANDOFF_ENABLED!=='yes'){
      return response(503,'handoff_unavailable');
    }

    let settings;

    try{
      settings=config(env);
    }catch{
      return response(503,'handoff_unavailable');
    }

    const url=new URL(request.url);

    if(operation==='continue'){
      if(
        request.method!=='GET' ||
        url.pathname!==PREFIX+'continue' ||
        (request.headers.has('sec-fetch-site') && !['same-origin','none'].includes(request.headers.get('sec-fetch-site')))
      ) return response(400,'invalid_request');

      try{
        verifyIngress(request);
      }catch{
        return response(403,'ingress_rejected');
      }

      const params=url.searchParams;

      const revision=one(params,'session_revision');
      if([...params.keys()].length!==5 || !/^[0-9a-f]{64}$/.test(revision||'')) return response(400,'invalid_request');
      const audience=one(params,'requested_os_code');
      const state=one(params,'handoff_state');
      const challenge=one(params,'code_challenge');

      const method=one(
        params,'code_challenge_method'
      );

      if(
        !Object.hasOwn(callbacks,audience) ||
        !/^[A-Za-z0-9_-]{43,128}$/.test(state||'') ||
        !/^[A-Za-z0-9_-]{43}$/.test(challenge||'') ||
        method!=='S256'
      ) return response(400,'invalid_request');

      const token=cookie(request);

      if(!token) return response(401,'invalid_session');

      try{
        // The cookie captured by this request must identify the exact reviewed session.
        const identity=await getSession(token);
        if(!identity || sessionRevision(identity)!==revision) return response(409,'session_replaced');
        const service=await getService();

        const issued=await service.issue({
          sessionToken:token,
          audience,state,
          codeChallenge:challenge,
          codeChallengeMethod:method
        });

        if(issued.status==='invalid_request'){
          return response(400,'invalid_request');
        }

        if(issued.status!=='ok'){
          return response(401,'invalid_session');
        }

        const callback=new URL(
          callbacks[audience],
          settings.origins[audience]
        );

        callback.searchParams.set('code',issued.code);
        callback.searchParams.set('state',state);

        return new Response(null,{
          status:303,
          headers:{
            Location:callback.toString(),
            'Cache-Control':'private, no-store',
            'Referrer-Policy':'no-referrer'
          }
        });

      }catch{
        return response(503,'handoff_unavailable');
      }
    }

    const inspection=
      operation==='persona-session' ||
      operation==='aiworker-session';

    const audience=inspection
      ?operation.slice(0,-8)
      :operation;

    if(!Object.hasOwn(callbacks,audience)){
      return response(404,'not_found');
    }

    const endpoint=inspection
      ?'handoff/'+audience+'-session'
      :audience==='persona'
        ?'handoff/persona-exchange'
        :'handoff/exchange';

    if(
      request.method!=='POST' ||
      url.pathname!==PREFIX+endpoint ||
      url.search
    ) return response(400,'invalid_request');

    if(!authorized(request,settings.keys[audience])){
      return response(403,'exchange_client_rejected');
    }

    let body;

    try{
      body=await readBody(
        request,
        inspection?'handoff_ref':'code,code_verifier,state'
      );
    }catch{
      return response(400,'invalid_request');
    }

    try{
      const service=await getService();

      if(inspection){
        const result=await service.resolve({
          audience,
          codeHash:body.handoff_ref
        });

        if(result.status==='invalid_request'){
          return response(400,'invalid_request');
        }

        if(result.status!=='ok'){
          return response(401,'invalid_session');
        }

        return response(200,null,{
          server_session_actor_key:
            result.serverSessionActorKey,
          session_expires_at:
            result.sessionExpiresAt,
          source_session_revision:
            result.sourceSessionRevision
        });
      }

      const result=await service.exchange({
        audience,
        code:body.code,
        state:body.state,
        codeVerifier:body.code_verifier
      });

      if(result.status==='invalid_request'){
        return response(400,'invalid_request');
      }

      if(result.status!=='ok'){
        return response(401,'invalid_handoff');
      }

      return response(200,null,{
        server_session_actor_key:
          result.serverSessionActorKey,
        session_expires_at:
          result.sessionExpiresAt
      });

    }catch{
      return response(503,'handoff_unavailable');
    }
  };
}
