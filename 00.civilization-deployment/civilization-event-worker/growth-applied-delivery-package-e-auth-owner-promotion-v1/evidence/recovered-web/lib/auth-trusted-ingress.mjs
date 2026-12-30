import {
  createHmac,
  timingSafeEqual
} from 'node:crypto';

export const AUTH_INGRESS_HEADER=
  'x-civilization-auth-ingress-v1';

const MAX_AGE_SECONDS=30;
const MAX_FUTURE_SECONDS=5;

const AUTH_ROUTE_METHODS=Object.freeze({
  '/api/civilization/auth/login':'POST',
  '/api/civilization/auth/signup':'POST',
  '/api/civilization/auth/registration-documents':'GET',
  '/api/civilization/auth/session-identity':'GET',
  '/api/civilization/auth/logout':'POST',
  '/api/civilization/auth/continue':'GET'
});

function loadKey(value){
  if(
    typeof value!=='string' ||
    !/^[A-Za-z0-9_-]{43}$/.test(value)
  ){
    throw new Error('AUTH_INGRESS_KEY_INVALID');
  }

  const key=Buffer.from(value,'base64url');

  if(
    key.length!==32 ||
    key.toString('base64url')!==value
  ){
    throw new Error('AUTH_INGRESS_KEY_INVALID');
  }

  return key;
}

function denied(){
  throw new Error('AUTH_INGRESS_PROOF_REJECTED');
}

export function createTrustedSourceResolver(
  keyText
){
  const key=loadKey(keyText);

  return function resolve(request){
    const url=new URL(request.url);

    const target=url.pathname+url.search;

    if(
      AUTH_ROUTE_METHODS[url.pathname]!==request.method ||
      (url.pathname!=='/api/civilization/auth/continue' && target!==url.pathname) ||
      target.length>4096
    ){
      denied();
    }

    const header=request.headers.get(
      AUTH_INGRESS_HEADER
    );

    if(!header) denied();

    const match=header.match(
      /^v1\.([0-9]{1,12})\.([0-9a-f]{64})\.([0-9a-f]{64})$/
    );

    if(!match) denied();

    const issuedAt=Number(match[1]);
    const source=match[2];
    const signature=match[3];

    const now=Math.floor(Date.now()/1000);

    if(
      !Number.isSafeInteger(issuedAt) ||
      String(issuedAt)!==match[1] ||
      issuedAt<now-MAX_AGE_SECONDS ||
      issuedAt>now+MAX_FUTURE_SECONDS
    ){
      denied();
    }

    const expected=createHmac('sha256',key)
      .update('civilization-ingress-proof-v1')
      .update('\0')
      .update(JSON.stringify([
        'v1',request.method,target,
        issuedAt,source
      ]))
      .digest();

    const actual=Buffer.from(signature,'hex');

    if(!timingSafeEqual(expected,actual)){
      denied();
    }

    // This is a source-rate-limit identity,
    // not a user identity or authentication session.
    return 'gateway:v1:'+source;
  };
}
