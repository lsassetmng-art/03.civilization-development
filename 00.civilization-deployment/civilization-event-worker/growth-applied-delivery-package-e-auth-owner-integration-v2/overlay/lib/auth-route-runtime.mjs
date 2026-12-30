import {createHandoffHttpHandlers} from './auth-handoff-http.mjs';
import {
  createAuthRuntime
} from './auth-db-runtime.mjs';

import {
  createLegalContentReader
} from './auth-legal-content.mjs';

import {
  createAuthHttpHandlers
} from './auth-http-boundary.mjs';

import {
  createTrustedSourceResolver
} from './auth-trusted-ingress.mjs';

const operations=Object.freeze({
  login:['POST','login'],
  signup:['POST','signup'],
  documents:['GET','registration-documents'],
  session:['GET','session-identity'],
  logout:['POST','logout']
});

function failure(status,errorCode){
  return new Response(JSON.stringify({
    ok:false,errorCode
  }),{
    status,
    headers:{
      'Content-Type':'application/json; charset=utf-8',
      'Cache-Control':'private, no-store, max-age=0',
      'Pragma':'no-cache',
      'X-Content-Type-Options':'nosniff',
      'Referrer-Policy':'no-referrer',
      'Content-Security-Policy':
        "default-src 'none'; frame-ancestors 'none'"
    }
  });
}

function createDispatcher(env){
  const origin=env.CIVILIZATION_AUTH_PUBLIC_ORIGIN;
  const parsed=new URL(origin);

  if(
    parsed.protocol!=='https:' ||
    parsed.origin!==origin ||
    parsed.username ||
    parsed.password
  ){
    throw new Error('AUTH_PUBLIC_ORIGIN_INVALID');
  }

  const verify=createTrustedSourceResolver(
    env.CIVILIZATION_AUTH_INGRESS_KEY
  );

  let pending;

  async function getHandlers(){
    if(!pending){
      pending=(async()=>{
        const runtime=await createAuthRuntime(env);

        try{
          const readLegalContent=
            createLegalContentReader(env);

          const canonicalService=runtime.service;

          const service=Object.freeze({
            ...canonicalService,

            async documents(){
              return readLegalContent(
                await canonicalService.documents()
              );
            },

            async register(input,source){
              const documents=await readLegalContent(
                await canonicalService.documents()
              );

              const versions=input?.legalVersions;

              if(
                !versions ||
                typeof versions!=='object' ||
                Array.isArray(versions) ||
                Object.keys(versions).length!==documents.length ||
                documents.some(doc=>
                  !Object.hasOwn(versions,doc.code) ||
                  versions[doc.code]!==doc.version
                )
              ){
                return {status:'legal_version_changed'};
              }

              return canonicalService.register(
                input,source
              );
            }
          });

          const handlers=createAuthHttpHandlers({
            service,
            publicOrigin:origin,
            getTrustedSource:verify
          });

          return {runtime,handlers};
        }catch(e){
          await runtime.close().catch(()=>{});
          throw e;
        }
      })().catch(error=>{
        pending=undefined;
        throw error;
      });
    }

    return pending;
  }

  const handoff=createHandoffHttpHandlers({
    env,
    verifyIngress:verify,
    async getSession(token){
      const value=await getHandlers();
      return value.runtime.service.resolve(token);
    },
    async getService(){
      const value=await getHandlers();
      return value.runtime.handoff;
    }
  });

  return {
    dispatchHandoff:handoff,

    async dispatch(operation,request){
      const expected=operations[operation];

      if(!expected){
        return failure(404,'AUTH_ROUTE_NOT_FOUND');
      }

      const url=new URL(request.url);

      if(
        request.method!==expected[0] ||
        url.pathname!==
          '/api/civilization/auth/'+expected[1] ||
        url.search
      ){
        return failure(400,'AUTH_ROUTE_INVALID');
      }

      try{
        verify(request);
      }catch{
        return failure(403,'AUTH_INGRESS_REJECTED');
      }

      try{
        const {handlers}=await getHandlers();

        return await handlers[operation](request);
      }catch{
        return failure(503,'AUTH_SERVICE_UNAVAILABLE');
      }
    },

    async close(){
      const current=pending;
      pending=undefined;

      if(current){
        const value=await current.catch(()=>null);
        if(value) await value.runtime.close();
      }
    }
  };
}

let dispatcher;

export async function dispatchAuth(operation,request){
  try{
    dispatcher??=createDispatcher(process.env);

    return await dispatcher.dispatch(
      operation,request
    );
  }catch{
    return failure(503,'AUTH_SERVICE_UNAVAILABLE');
  }
}

export async function closeAuthRouteRuntime(){
  const current=dispatcher;
  dispatcher=undefined;

  if(current) await current.close();
}


export async function dispatchHandoff(operation,request){
  try{
    dispatcher??=createDispatcher(process.env);

    return await dispatcher.dispatchHandoff(
      operation,request
    );

  }catch{
    return failure(503,'AUTH_SERVICE_UNAVAILABLE');
  }
}
