import {
  createHmac,
  randomBytes,
  randomUUID
} from 'node:crypto';

import {
  validateNewPassword,
  hashPassword,
  verifyPassword,
  createSessionToken,
  hashSessionToken
} from './auth-credential-crypto.mjs';

function validText(value,max){
  return typeof value==='string' &&
    value.length>0 &&
    [...value].length<=max &&
    !value.includes('\u0000') &&
    Buffer.from(value,'utf8').toString('utf8')===value;
}

function validIdentifier(value){
  return validText(value,128) &&
    !/^\s*$/.test(value) &&
    !/^ | $/.test(value);
}

function validLoginPassword(value){
  return validText(value,1024) &&
    Buffer.byteLength(value,'utf8')<=1024;
}

function validSource(value){
  return validText(value,512) &&
    !/^\s*$/.test(value);
}

function parseLegalVersions(value){
  if(
    !value ||
    typeof value!=='object' ||
    Array.isArray(value) ||
    ![Object.prototype,null].includes(
      Object.getPrototypeOf(value)
    )
  ) return null;

  const entries=Object.entries(value);

  if(entries.length<2||entries.length>64){
    return null;
  }

  const versions=Object.create(null);

  for(const [code,version] of entries){
    if(
      !/^[a-z][a-z0-9_-]{0,63}$/.test(code) ||
      !validText(version,128)
    ) return null;

    versions[code]=version;
  }

  if(
    !Object.hasOwn(versions,'terms') ||
    !Object.hasOwn(versions,'privacy')
  ) return null;

  return versions;
}

function requireOne(rows){
  if(rows.length!==1){
    throw new Error('AUTH_DB_CONTRACT_VIOLATION');
  }

  return rows[0];
}

function optionalOne(rows){
  if(rows.length>1){
    throw new Error('AUTH_DB_CONTRACT_VIOLATION');
  }

  return rows[0]||null;
}

const legalRejections=new Set([
  'AUTH_LEGAL_ACK_INVALID',
  'AUTH_LEGAL_ACK_REQUIRED',
  'AUTH_LEGAL_VERSION_REJECTED',
  'AUTH_REQUIRED_NOTICE_MISSING'
]);

// Requires an autocommit PostgreSQL Pool.
// Do not provide an open transaction client.
export function createAuthRepository(pool){
  if(!pool||typeof pool.query!=='function'){
    throw new Error('AUTH_DB_POOL_REQUIRED');
  }

  async function query(sql,values=[]){
    let result;

    try{
      result=await pool.query(sql,values);
    }catch(error){
      const safe=new Error('AUTH_DB_UNAVAILABLE');

      safe.sqlState=
        typeof error?.code==='string' &&
        /^[A-Z0-9]{5}$/.test(error.code)
        ?error.code:null;

      safe.sessionReplaced=
        safe.sqlState==='P0001' &&
        error.message==='AUTH_SESSION_REPLACED';

      safe.policyRejection=
        safe.sqlState==='P0001' &&
        legalRejections.has(error.message);

      throw safe;
    }

    if(!Array.isArray(result?.rows)){
      throw new Error('AUTH_DB_CONTRACT_VIOLATION');
    }

    return result.rows;
  }

  return Object.freeze({
    async reserve(operation,sourceHash,identifierHash){
      const row=requireOne(await query(
        'SELECT civilization_auth.reserve_auth_attempt($1,$2,$3) AS allowed',
        [operation,sourceHash,identifierHash]
      ));

      if(typeof row.allowed!=='boolean'){
        throw new Error('AUTH_DB_CONTRACT_VIOLATION');
      }

      return row.allowed;
    },

    async documents(){
      return query(
        'SELECT * FROM civilization_auth.read_current_registration_documents()'
      );
    },

    async register(input){
      return requireOne(await query(
        'SELECT civilization_auth.register_password_account($1,$2,$3,$4,$5::jsonb,$6,$7,$8::bigint,$9::uuid) AS account_id',
        [
          input.civilizationId,
          input.loginIdentifier,
          input.displayName,
          input.passwordHash,
          JSON.stringify(input.legalVersions),
          input.issuanceRef,
          input.governingBasis,
          input.sourceStateVersion,
          input.correlationId
        ]
      ));
    },

    async credential(identifier){
      return optionalOne(await query(
        'SELECT * FROM civilization_auth.read_password_credential($1)',
        [identifier]
      ));
    },

    async issue(account,credential,tokenHash,ttl,correlation,previousTokenHash=null){
      return requireOne(await query(
        'SELECT civilization_auth.rotate_password_session($1::uuid,$2::uuid,$3,$4::integer,$5::uuid,$6) AS session_id',
        [account,credential,tokenHash,ttl,correlation,previousTokenHash]
      ));
    },

    async resolve(tokenHash){
      return optionalOne(await query(
        'SELECT * FROM civilization_auth.resolve_session($1)',
        [tokenHash]
      ));
    },

    async revoke(tokenHash,correlation){
      const row=requireOne(await query(
        'SELECT civilization_auth.revoke_session($1,$2::uuid) AS revoked',
        [tokenHash,correlation]
      ));

      if(typeof row.revoked!=='boolean'){
        throw new Error('AUTH_DB_CONTRACT_VIOLATION');
      }

      return row.revoked;
    },

    async denied(correlation){
      await query(
        'SELECT civilization_auth.record_password_login_denied($1::uuid)',
        [correlation]
      );
    }
  });
}

export async function createPasswordAuthService({
  repository,
  hmacKey,
  issueIdentity,
  ttlSeconds=3600
}){
  const operations=[
    'reserve','documents','register',
    'credential','issue','resolve','revoke','denied'
  ];

  if(
    !repository ||
    !operations.every(
      name=>typeof repository[name]==='function'
    ) ||
    !Buffer.isBuffer(hmacKey) ||
    hmacKey.length!==32 ||
    typeof issueIdentity!=='function' ||
    !Number.isInteger(ttlSeconds) ||
    ttlSeconds<60 ||
    ttlSeconds>86400
  ){
    throw new Error('AUTH_SERVICE_CONFIGURATION_INVALID');
  }

  const key=Buffer.from(hmacKey);

  // Unknown users perform the same scrypt verification.
  const dummyHash=await hashPassword(
    randomBytes(32).toString('base64url')
  );

  function digest(scope,value){
    return createHmac('sha256',key)
      .update('civilization-auth-v1\0')
      .update(scope)
      .update('\0')
      .update(value,'utf8')
      .digest('hex');
  }

  async function admit(operation,source,identifier){
    if(!validSource(source)){
      throw new Error('AUTH_TRUSTED_SOURCE_REQUIRED');
    }

    // This autocommit query must complete before scrypt.
    return repository.reserve(
      operation,
      digest('source',source),
      digest('identifier',identifier)
    );
  }

  async function documents(){
    const rows=await repository.documents();
    const seen=new Set();

    const mapped=rows.map(row=>{
      if(
        typeof row.document_code!=='string' ||
        !validText(row.document_version,128) ||
        !/^[0-9a-f]{64}$/.test(row.content_sha256) ||
        seen.has(row.document_code)
      ){
        throw new Error('AUTH_LEGAL_CONTRACT_INVALID');
      }

      seen.add(row.document_code);

      return Object.freeze({
        code:row.document_code,
        version:row.document_version,
        contentSha256:row.content_sha256
      });
    });

    if(!seen.has('terms')||!seen.has('privacy')){
      throw new Error('AUTH_LEGAL_DOCUMENTS_UNAVAILABLE');
    }

    return Object.freeze(mapped);
  }

  async function register(input,trustedSource){
    if(
      !input ||
      !validIdentifier(input.loginIdentifier) ||
      !validText(input.displayName,128) ||
      /^\s*$/.test(input.displayName) ||
      !validateNewPassword(input.password) ||
      input.password!==input.passwordConfirmation
    ){
      return {status:'invalid'};
    }

    const versions=parseLegalVersions(
      input.legalVersions
    );

    if(!versions) return {status:'invalid'};

    const identifier=input.loginIdentifier;
    const displayName=input.displayName;
    const password=input.password;
    const correlationId=randomUUID();

    if(!await admit('signup',trustedSource,identifier)){
      return {status:'limited'};
    }

    const current=await documents();

    if(
      Object.keys(versions).length!==current.length ||
      current.some(
        doc=>versions[doc.code]!==doc.version
      )
    ){
      return {status:'legal_version_changed'};
    }

    const passwordHash=await hashPassword(password);

    // Server authority supplies an issuance candidate.
    // The callback must not persist independent identity records.
    const identity=await issueIdentity({correlationId});

    if(
      !identity ||
      !validText(identity.civilizationId,256) ||
      identity.civilizationId.startsWith('oauth:') ||
      !validText(identity.issuanceRef,256) ||
      !validText(identity.governingBasis,512) ||
      !Number.isSafeInteger(identity.sourceStateVersion) ||
      identity.sourceStateVersion<1
    ){
      throw new Error('AUTH_IDENTITY_ISSUANCE_INVALID');
    }

    try{
      const row=await repository.register({
        civilizationId:identity.civilizationId,
        issuanceRef:identity.issuanceRef,
        governingBasis:identity.governingBasis,
        sourceStateVersion:identity.sourceStateVersion,
        loginIdentifier:identifier,
        displayName,
        passwordHash,
        legalVersions:versions,
        correlationId
      });

      if(!row.account_id){
        throw new Error('AUTH_DB_CONTRACT_VIOLATION');
      }
    }catch(error){
      if(error.policyRejection){
        return {status:'legal_version_changed'};
      }

      if(error.sqlState==='23505'){
        return {status:'rejected'};
      }

      throw error;
    }

    return {status:'registered'};
  }

  async function login(input,trustedSource,previousToken=null){
    if(
      !input ||
      !validIdentifier(input.loginIdentifier) ||
      !validLoginPassword(input.password)
    ){
      return {status:'invalid'};
    }

    const identifier=input.loginIdentifier;
    const password=input.password;
    const correlationId=randomUUID();

    if(!await admit('login',trustedSource,identifier)){
      return {status:'limited'};
    }

    const credential=await repository.credential(
      identifier
    );

    const verified=await verifyPassword(
      password,
      credential?.password_hash||dummyHash
    );

    if(!credential||!verified){
      await repository.denied(correlationId);

      return {status:'denied'};
    }

    const {token,tokenHash}=createSessionToken();

    let session;

    try{
      session=await repository.issue(
        credential.account_id,
        credential.identity_credential_id,
        tokenHash,
        ttlSeconds,
        correlationId,
        tokenDigest(previousToken)
      );
    }catch(error){
      if(error.sessionReplaced){
        return {status:'session_replaced'};
      }

      throw error;
    }

    if(!session.session_id){
      throw new Error('AUTH_DB_CONTRACT_VIOLATION');
    }

    // Server-only result. HTTP layer must use secure cookies.
    return Object.freeze({
      status:'authenticated',
      token,
      sessionId:session.session_id,
      ttlSeconds
    });
  }

  function tokenDigest(token){
    try{
      return hashSessionToken(token);
    }catch{
      return null;
    }
  }

  async function resolve(token){
    const tokenHash=tokenDigest(token);

    if(!tokenHash) return null;

    const row=await repository.resolve(tokenHash);

    if(!row) return null;

    const expiry=new Date(row.expires_at);

    if(
      !Number.isFinite(expiry.getTime()) ||
      !row.session_id ||
      !row.account_id ||
      !row.civilization_id
    ){
      throw new Error('AUTH_DB_CONTRACT_VIOLATION');
    }

    return Object.freeze({
      sessionId:row.session_id,
      accountId:row.account_id,
      civilizationId:row.civilization_id,
      displayName:row.display_name,
      loginMethod:row.login_method,
      expiresAt:expiry.toISOString()
    });
  }

  async function logout(token){
    const tokenHash=tokenDigest(token);

    if(!tokenHash) return false;

    return repository.revoke(
      tokenHash,randomUUID()
    );
  }

  return Object.freeze({
    documents,register,login,resolve,logout
  });
}
