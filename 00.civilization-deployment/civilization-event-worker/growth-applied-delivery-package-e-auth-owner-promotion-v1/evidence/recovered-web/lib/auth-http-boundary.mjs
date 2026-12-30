import {sessionRevision} from './auth-session-revision.mjs';

import {
  hashSessionToken
} from './auth-credential-crypto.mjs';

export const AUTH_SESSION_COOKIE=
  '__Host-civilization_auth_session_v1';

export const AUTH_MAX_BODY_BYTES=32768;

const SESSION_REVISION_HEADER=
  'x-civilization-session-revision-v1';

class RequestRejected extends Error{
  constructor(status,code){
    super(code);
    this.status=status;
    this.code=code;
  }
}

function reject(status,code){
  throw new RequestRejected(status,code);
}

function response(status,data,extra={}){
  return new Response(JSON.stringify(data),{
    status,
    headers:{
      'Content-Type':'application/json; charset=utf-8',
      'Cache-Control':'private, no-store, max-age=0',
      'Pragma':'no-cache',
      'X-Content-Type-Options':'nosniff',
      'Referrer-Policy':'no-referrer',
      'Content-Security-Policy':
        "default-src 'none'; frame-ancestors 'none'",
      ...extra
    }
  });
}

function error(status,code,extra={}){
  return response(status,{
    ok:false,
    errorCode:code
  },extra);
}

function canonicalOrigin(value){
  let url;

  try{
    url=new URL(value);
  }catch{
    throw new Error('AUTH_PUBLIC_ORIGIN_INVALID');
  }

  if(
    url.protocol!=='https:' ||
    url.origin!==value ||
    url.username ||
    url.password
  ){
    throw new Error('AUTH_PUBLIC_ORIGIN_INVALID');
  }

  return url.origin;
}

function checkRequest(request,method,origin){
  if(request.method!==method){
    reject(405,'AUTH_METHOD_NOT_ALLOWED');
  }

  const supplied=request.headers.get('origin');
  const site=request.headers.get('sec-fetch-site');

  if(
    site!==null &&
    !['same-origin','none'].includes(site)
  ){
    reject(403,'AUTH_ORIGIN_REJECTED');
  }

  if(
    (method==='POST' && supplied!==origin) ||
    (supplied!==null && supplied!==origin)
  ){
    reject(403,'AUTH_ORIGIN_REJECTED');
  }
}

async function readJson(request,fields){
  const type=request.headers.get('content-type')||'';

  if(
    !/^application\/json(?:\s*;\s*charset\s*=\s*"?utf-8"?)?$/i
      .test(type.trim())
  ){
    reject(415,'AUTH_CONTENT_TYPE_REJECTED');
  }

  const encoding=
    request.headers.get('content-encoding');

  if(
    encoding &&
    encoding.toLowerCase()!=='identity'
  ){
    reject(415,'AUTH_CONTENT_ENCODING_REJECTED');
  }

  const length=
    request.headers.get('content-length');

  if(length!==null){
    if(!/^[0-9]+$/.test(length)){
      reject(400,'AUTH_BODY_INVALID');
    }

    if(Number(length)>AUTH_MAX_BODY_BYTES){
      reject(413,'AUTH_BODY_TOO_LARGE');
    }
  }

  if(!request.body){
    reject(400,'AUTH_BODY_INVALID');
  }

  const reader=request.body.getReader();
  const chunks=[];
  let size=0;

  try{
    for(;;){
      const {done,value}=await reader.read();

      if(done) break;

      size+=value.byteLength;

      if(size>AUTH_MAX_BODY_BYTES){
        void reader.cancel().catch(()=>{});
        reject(413,'AUTH_BODY_TOO_LARGE');
      }

      chunks.push(Buffer.from(value));
    }
  }finally{
    reader.releaseLock();
  }

  if(
    length!==null &&
    size!==Number(length)
  ){
    reject(400,'AUTH_BODY_INVALID');
  }

  let data;

  try{
    data=JSON.parse(
      new TextDecoder('utf-8',{fatal:true})
        .decode(Buffer.concat(chunks))
    );
  }catch{
    reject(400,'AUTH_BODY_INVALID');
  }

  if(
    !data ||
    typeof data!=='object' ||
    Array.isArray(data) ||
    Object.keys(data).length!==fields.length ||
    !fields.every(key=>Object.hasOwn(data,key))
  ){
    reject(400,'AUTH_BODY_INVALID');
  }

  return data;
}

function validToken(value){
  try{
    hashSessionToken(value);
    return true;
  }catch{
    return false;
  }
}

function readCookie(request){
  const header=request.headers.get('cookie')||'';
  const values=[];

  for(const part of header.split(';')){
    const index=part.indexOf('=');

    if(index<0) continue;

    const key=part.slice(0,index).trim();

    if(key===AUTH_SESSION_COOKIE){
      values.push(part.slice(index+1).trim());
    }
  }

  if(values.length===0) return null;

  if(
    values.length!==1 ||
    !validToken(values[0])
  ){
    reject(400,'AUTH_SESSION_COOKIE_INVALID');
  }

  return values[0];
}

function sessionCookie(token,maxAge){
  return AUTH_SESSION_COOKIE+'='+token+
    '; Path=/; Max-Age='+maxAge+
    '; Secure; HttpOnly; SameSite=Lax';
}

function clearCookie(){
  return sessionCookie('',0);
}

export function createAuthHttpHandlers({
  service,
  publicOrigin,
  getTrustedSource
}){
  const origin=canonicalOrigin(publicOrigin);

  if(
    !service ||
    ![
      'documents','register','login','resolve','logout'
    ].every(name=>typeof service[name]==='function') ||
    typeof getTrustedSource!=='function'
  ){
    throw new Error('AUTH_HTTP_CONFIGURATION_INVALID');
  }

  async function trustedSource(request){
    const source=await getTrustedSource(request);

    if(
      typeof source!=='string' ||
      !source.trim() ||
      [...source].length>512
    ){
      throw new Error('AUTH_TRUSTED_SOURCE_REQUIRED');
    }

    return source;
  }

  function handle(method,operation){
    return async request=>{
      try{
        checkRequest(request,method,origin);
        return await operation(request);
      }catch(e){
        if(e instanceof RequestRejected){
          return error(
            e.status,e.code,
            e.status===405?{Allow:method}:{}
          );
        }

        // Never serialize driver errors, credentials,
        // environment variables or request bodies.
        return error(503,'AUTH_SERVICE_UNAVAILABLE');
      }
    };
  }

  return Object.freeze({
    documents:handle('GET',async()=>{
      return response(200,{
        ok:true,
        documents:await service.documents()
      });
    }),

    signup:handle('POST',async request=>{
      const body=await readJson(request,[
        'loginIdentifier','displayName',
        'password','passwordConfirmation',
        'legalVersions'
      ]);

      const value=await service.register(
        body,await trustedSource(request)
      );

      switch(value.status){
        case 'registered':
          return response(201,{ok:true});
        case 'invalid':
          return error(400,'AUTH_REGISTRATION_INVALID');
        case 'limited':
          return error(429,'AUTH_ATTEMPT_LIMITED');
        case 'legal_version_changed':
          return error(409,'AUTH_LEGAL_VERSION_CHANGED');
        case 'rejected':
          return error(409,'AUTH_REGISTRATION_REJECTED');
        default:
          throw new Error('AUTH_SERVICE_CONTRACT_INVALID');
      }
    }),

    login:handle('POST',async request=>{
      const body=await readJson(request,[
        'loginIdentifier','password'
      ]);

      const previousToken=readCookie(request);
      const source=await trustedSource(request);
      const expected=request.headers.get(SESSION_REVISION_HEADER);

      if(expected===null){
        return error(428,'AUTH_SESSION_REVISION_REQUIRED');
      }
      if(expected!=='anonymous'&&!/^[0-9a-f]{64}$/.test(expected)){
        return error(400,'AUTH_SESSION_REVISION_INVALID');
      }
      const current=previousToken?await service.resolve(previousToken):null;
      if((current?sessionRevision(current):'anonymous')!==expected){
        return error(409,'AUTH_SESSION_REPLACED');
      }
      const value=await service.login(body,source,previousToken);

      switch(value.status){
        case 'authenticated':
          if(
            !validToken(value.token) ||
            !Number.isInteger(value.ttlSeconds) ||
            value.ttlSeconds<60 ||
            value.ttlSeconds>86400
          ){
            throw new Error('AUTH_SESSION_CONTRACT_INVALID');
          }

          return response(200,{ok:true},{
            'Set-Cookie':sessionCookie(
              value.token,value.ttlSeconds
            )
          });

        case 'invalid':
          return error(400,'AUTH_LOGIN_INVALID');
        case 'denied':
          return error(401,'AUTH_LOGIN_DENIED');
        case 'session_replaced':
          return error(409,'AUTH_SESSION_REPLACED');
        case 'limited':
          return error(429,'AUTH_ATTEMPT_LIMITED');
        default:
          throw new Error('AUTH_SERVICE_CONTRACT_INVALID');
      }
    }),

    session:handle('GET',async request=>{
      const token=readCookie(request);

      if(!token){
        return error(401,'AUTH_SESSION_REQUIRED');
      }

      const identity=await service.resolve(token);

      if(!identity){
        return error(401,'AUTH_SESSION_REQUIRED');
      }

      return response(200,{
        ok:true,
        identity:{
          civilizationId:identity.civilizationId,
          displayName:identity.displayName,
          loginMethod:identity.loginMethod,
          expiresAt:identity.expiresAt
        }
      },{
        [SESSION_REVISION_HEADER]:
          sessionRevision(identity)
      });
    }),

    logout:handle('POST',async request=>{
      const token=readCookie(request);

      const expected=request.headers.get(
        SESSION_REVISION_HEADER
      );

      if(expected===null){
        return error(428,'AUTH_SESSION_REVISION_REQUIRED');
      }
      if(!/^[0-9a-f]{64}$/.test(expected)){
        return error(400,'AUTH_SESSION_REVISION_INVALID');
      }
      const identity=token?await service.resolve(token):null;
      if(!identity||sessionRevision(identity)!==expected){
        return error(409,'AUTH_SESSION_REPLACED');
      }
      if(!await service.logout(token)){
        return error(409,'AUTH_SESSION_REPLACED');
      }

      return response(200,{ok:true},{
        'Set-Cookie':clearCookie()
      });
    })
  });
}
