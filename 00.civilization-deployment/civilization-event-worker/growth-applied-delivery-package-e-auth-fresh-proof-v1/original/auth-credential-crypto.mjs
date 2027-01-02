import {
  randomBytes,
  createHash,
  scrypt,
  timingSafeEqual
} from 'node:crypto';
import { promisify } from 'node:util';

const derive=promisify(scrypt);

const OPTIONS=Object.freeze({
  N:32768,r:8,p:3,
  maxmem:64*1024*1024
});

const FORMAT='scrypt$v1$32768$8$3';
const KEY_BYTES=32;
const SALT_BYTES=16;
const MAX_PASSWORD_BYTES=1024;
const MIN_PASSWORD_LENGTH=15;
const MAX_CONCURRENT_DERIVATIONS=2;

let activeDerivations=0;

function validPassword(value){
  return typeof value==='string' &&
    value.length>0 &&
    Buffer.byteLength(value,'utf8')<=MAX_PASSWORD_BYTES &&
    Buffer.from(value,'utf8').toString('utf8')===value;
}

function decodeCanonical(value,bytes){
  if(
    typeof value!=='string' ||
    value.length!==Math.ceil(bytes*8/6) ||
    !/^[A-Za-z0-9_-]+$/.test(value)
  ) return null;

  const buffer=Buffer.from(value,'base64url');

  return buffer.length===bytes &&
    buffer.toString('base64url')===value
      ?buffer:null;
}

async function deriveKey(password,salt){
  if(activeDerivations>=MAX_CONCURRENT_DERIVATIONS){
    throw new Error('AUTH_CRYPTO_CAPACITY_EXCEEDED');
  }

  activeDerivations++;

  try{
    return await derive(password,salt,KEY_BYTES,OPTIONS);
  }finally{
    activeDerivations--;
  }
}

export function validateNewPassword(password){
  return validPassword(password) &&
    [...password].length>=MIN_PASSWORD_LENGTH;
}

export async function hashPassword(password){
  if(!validateNewPassword(password)){
    throw new Error('AUTH_PASSWORD_POLICY_REJECTED');
  }

  const salt=randomBytes(SALT_BYTES);
  const key=await deriveKey(password,salt);

  try{
    return [
      FORMAT,
      salt.toString('base64url'),
      key.toString('base64url')
    ].join('$');
  }finally{
    key.fill(0);
  }
}

export async function verifyPassword(password,encoded){
  if(
    !validPassword(password) ||
    typeof encoded!=='string' ||
    encoded.length>256
  ) return false;

  const parts=encoded.split('$');

  if(
    parts.length!==7 ||
    parts.slice(0,5).join('$')!==FORMAT
  ) return false;

  const salt=decodeCanonical(parts[5],SALT_BYTES);
  const expected=decodeCanonical(parts[6],KEY_BYTES);

  if(!salt||!expected) return false;

  const actual=await deriveKey(password,salt);

  try{
    return timingSafeEqual(actual,expected);
  }finally{
    actual.fill(0);
    expected.fill(0);
  }
}

export function hashSessionToken(token){
  if(!decodeCanonical(token,32)){
    throw new Error('AUTH_SESSION_TOKEN_INVALID');
  }

  return createHash('sha256')
    .update(token,'ascii').digest('hex');
}

export function createSessionToken(){
  const token=randomBytes(32).toString('base64url');

  return Object.freeze({
    token,
    tokenHash:hashSessionToken(token)
  });
}
