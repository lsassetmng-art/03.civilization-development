import {sessionRevision} from './auth-session-revision.mjs';

import {
  createHash,randomBytes
} from 'node:crypto';

import {
  hashSessionToken
} from './auth-credential-crypto.mjs';

const audiences=new Set([
  'persona','aiworker'
]);

const opaque=/^[A-Za-z0-9_-]+$/;
const verifierPattern=/^[A-Za-z0-9._~-]+$/;

function validOpaque(value,min,max){
  return typeof value==='string' &&
    value.length>=min &&
    value.length<=max &&
    opaque.test(value);
}

function canonical32(value){
  return validOpaque(value,43,43) &&
    Buffer.from(value,'base64url').length===32 &&
    Buffer.from(value,'base64url')
      .toString('base64url')===value;
}

function digest(value){
  return createHash('sha256')
    .update(value,'utf8').digest('hex');
}

function expiry(value){
  const date=new Date(value);

  if(
    value===null ||
    value===undefined ||
    !Number.isFinite(date.getTime())
  ){
    throw new Error('AUTH_HANDOFF_CONTRACT_INVALID');
  }

  return date.toISOString();
}

export function createOsHandoffService(pool){
  if(!pool||typeof pool.query!=='function'){
    throw new Error('AUTH_HANDOFF_CONFIGURATION_INVALID');
  }

  async function query(sql,params){
    try{
      const value=await pool.query(sql,params);

      if(!Array.isArray(value.rows)){
        throw new Error();
      }

      return value.rows;
    }catch{
      throw new Error('AUTH_HANDOFF_UNAVAILABLE');
    }
  }

  return Object.freeze({
    async issue({
      sessionToken,
      audience,
      state,
      codeChallenge,
      codeChallengeMethod
    }={}){
      if(
        !audiences.has(audience) ||
        !validOpaque(state,43,128) ||
        !canonical32(codeChallenge) ||
        codeChallengeMethod!=='S256'
      ){
        return {status:'invalid_request'};
      }

      let tokenHash;

      try{
        tokenHash=hashSessionToken(sessionToken);
      }catch{
        return {status:'invalid'};
      }

      const code=randomBytes(32)
        .toString('base64url');

      const rows=await query(
        'SELECT civilization_auth.issue_os_handoff($1,$2,$3,$4,$5) AS expires_at',
        [
          tokenHash,audience,digest(code),
          digest(state),
          Buffer.from(
            codeChallenge,'base64url'
          ).toString('hex')
        ]
      );

      if(rows.length!==1){
        throw new Error('AUTH_HANDOFF_CONTRACT_INVALID');
      }

      if(rows[0].expires_at===null){
        return {status:'invalid'};
      }

      return Object.freeze({
        status:'ok',
        code,
        expiresAt:expiry(rows[0].expires_at)
      });
    },


    async resolve({audience,codeHash}={}){
      if(
        !audiences.has(audience) ||
        typeof codeHash!=='string' ||
        !/^[0-9a-f]{64}$/.test(codeHash)
      ){
        return {status:'invalid_request'};
      }

      const rows=await query(
        'SELECT * FROM civilization_auth.resolve_os_handoff_session_v2($1,$2)',
        [audience,codeHash]
      );

      if(rows.length===0){
        return {status:'invalid'};
      }

      if(
        rows.length!==1 ||
        typeof rows[0].civilization_id!=='string' ||
        !rows[0].civilization_id ||
        rows[0].civilization_id.length>256
      ){
        throw new Error('AUTH_HANDOFF_CONTRACT_INVALID');
      }

      return Object.freeze({
        status:'ok',
        serverSessionActorKey:rows[0].civilization_id,
        sourceSessionRevision:sessionRevision({
          sessionId:rows[0].source_session_id
        }),
        sessionExpiresAt:expiry(
          rows[0].session_expires_at
        )
      });
    },

    async exchange({
      audience,
      code,
      state,
      codeVerifier
    }={}){
      if(
        !audiences.has(audience) ||
        !canonical32(code) ||
        !validOpaque(state,43,128) ||
        typeof codeVerifier!=='string' ||
        codeVerifier.length<43 ||
        codeVerifier.length>128 ||
        !verifierPattern.test(codeVerifier)
      ){
        return {status:'invalid_request'};
      }

      const rows=await query(
        'SELECT * FROM civilization_auth.consume_os_handoff($1,$2,$3,$4)',
        [
          audience,digest(code),
          digest(state),digest(codeVerifier)
        ]
      );

      if(rows.length===0){
        return {status:'invalid'};
      }

      if(
        rows.length!==1 ||
        typeof rows[0].civilization_id!=='string' ||
        !rows[0].civilization_id ||
        rows[0].civilization_id.length>256
      ){
        throw new Error('AUTH_HANDOFF_CONTRACT_INVALID');
      }

      return Object.freeze({
        status:'ok',
        serverSessionActorKey:rows[0].civilization_id,
        sessionExpiresAt:expiry(
          rows[0].session_expires_at
        )
      });
    }
  });
}
