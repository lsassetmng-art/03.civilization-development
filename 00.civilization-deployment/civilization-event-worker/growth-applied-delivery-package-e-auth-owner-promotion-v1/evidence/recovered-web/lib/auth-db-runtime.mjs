import {createOsHandoffService} from './auth-os-handoff.mjs';
import fs from 'node:fs';
import { X509Certificate } from 'node:crypto';
import { isIP } from 'node:net';
import pg from 'pg';

import {
  createAuthRepository,
  createPasswordAuthService
} from './auth-password-service.mjs';

import {
  issueCivilizationIdentity
} from './civilization-identity-issuer.mjs';

const {Pool}=pg;

function required(env,name){
  const value=env[name];

  if(typeof value!=='string'||!value.length){
    throw new Error('AUTH_CONFIG_REQUIRED:'+name);
  }

  return value;
}

function decode(value){
  let text;

  try{
    text=decodeURIComponent(value);
  }catch{
    throw new Error('AUTH_DATABASE_URL_INVALID');
  }

  if(!text||text.includes('\u0000')){
    throw new Error('AUTH_DATABASE_URL_INVALID');
  }

  return text;
}

function readCA(file){
  if(!file.startsWith('/')){
    throw new Error('AUTH_CA_ABSOLUTE_PATH_REQUIRED');
  }

  let raw;

  try{
    const stat=fs.statSync(file);

    if(
      !stat.isFile() ||
      stat.size<1 ||
      stat.size>1024*1024
    ){
      throw new Error();
    }

    raw=fs.readFileSync(file,'utf8');
  }catch{
    throw new Error('AUTH_CA_FILE_INVALID');
  }

  const certificates=raw.match(
    /-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/g
  )||[];

  if(
    !certificates.length ||
    raw.replace(
      /-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/g,
      ''
    ).trim()
  ){
    throw new Error('AUTH_CA_FORMAT_INVALID');
  }

  try{
    for(const pem of certificates){
      const cert=new X509Certificate(pem);

      if(
        !cert.ca ||
        Date.now()<Date.parse(cert.validFrom) ||
        Date.now()>=Date.parse(cert.validTo)
      ){
        throw new Error();
      }
    }
  }catch{
    throw new Error('AUTH_CA_CERTIFICATE_INVALID');
  }

  return certificates.join('\n')+'\n';
}

function readHmacKey(env){
  const text=required(
    env,'CIVILIZATION_AUTH_HMAC_KEY'
  );

  if(!/^[A-Za-z0-9_-]{43}$/.test(text)){
    throw new Error('AUTH_HMAC_KEY_INVALID');
  }

  const key=Buffer.from(text,'base64url');

  if(
    key.length!==32 ||
    key.toString('base64url')!==text
  ){
    throw new Error('AUTH_HMAC_KEY_INVALID');
  }

  return key;
}

export function readAuthRuntimeConfig(
  env=process.env
){
  let url;

  try{
    url=new URL(required(
      env,'CIVILIZATION_AUTH_DATABASE_URL'
    ));
  }catch{
    throw new Error('AUTH_DATABASE_URL_REQUIRED_OR_INVALID');
  }

  // Reject query options that could override TLS or routing.
  if(
    !['postgres:','postgresql:'].includes(url.protocol) ||
    url.search ||
    url.hash ||
    !url.hostname ||
    isIP(url.hostname) ||
    !/^[A-Za-z0-9.-]+$/.test(url.hostname) ||
    !url.username ||
    !url.password ||
    url.pathname.length<2
  ){
    throw new Error('AUTH_DATABASE_URL_INVALID');
  }

  const port=url.port?Number(url.port):5432;

  if(
    !Number.isInteger(port) ||
    port<1 ||
    port>65535
  ){
    throw new Error('AUTH_DATABASE_PORT_INVALID');
  }

  const user=decode(url.username);
  const database=decode(url.pathname.slice(1));

  if(
    !/^[a-z_][a-z0-9_]{0,62}$/.test(user) ||
    user==='civilization_auth_owner' ||
    user==='civilization_auth_runtime'
  ){
    throw new Error('AUTH_DATABASE_LOGIN_ROLE_INVALID');
  }

  const ca=readCA(required(
    env,'CIVILIZATION_AUTH_DB_CA_FILE'
  ));

  const hmacKey=readHmacKey(env);

  return {
    hmacKey,
    poolOptions:{
      host:url.hostname,
      port,
      database,
      user,
      password:decode(url.password),

      ssl:{
        ca,
        rejectUnauthorized:true
      },

      application_name:'civilization-auth',
      client_encoding:'UTF8',
      options:'-c statement_timeout=10000 -c lock_timeout=3000',
      statement_timeout:10000,
      lock_timeout:3000,
      idle_in_transaction_session_timeout:10000,
      connectionTimeoutMillis:5000,
      idleTimeoutMillis:30000,
      max:4
    }
  };
}

const requiredTables=[
  'account',
  'login_identifier',
  'password_credential',
  'oauth_binding',
  'identity_issuance_record',
  'legal_document_version',
  'legal_acknowledgment',
  'session',
  'auth_audit_event',
  'auth_attempt_bucket',
  'os_handoff'
];

const requiredFunctions=[
  'register_password_account',
  'read_password_credential',
  'rotate_password_session',
  'resolve_session',
  'revoke_session',
  'reserve_auth_attempt',
  'read_current_registration_documents',
  'record_password_login_denied',
  'issue_os_handoff',
  'consume_os_handoff',
  'resolve_os_handoff_session_v2'
];

async function verifyRuntime(pool,config){
  const result=await pool.query(
    [
      'SELECT current_database() AS database_name,',
      'current_user AS login_role,',
      'session_user=current_user AS same_role,',
      'NOT(r.rolsuper OR r.rolbypassrls OR',
      'r.rolcreaterole OR r.rolcreatedb OR',
      'r.rolreplication) AND r.rolcanlogin AS safe_role,',
      "pg_has_role(current_user,'civilization_auth_runtime','USAGE') AS runtime_member,",
      "NOT pg_has_role(current_user,'civilization_auth_owner','MEMBER') AS not_owner,",
      "has_schema_privilege(current_user,'civilization_auth','USAGE') AS schema_usage,",
      "NOT has_schema_privilege(current_user,'civilization_auth','CREATE') AS no_schema_create",
      'FROM pg_catalog.pg_roles r',
      'WHERE r.rolname=current_user'
    ].join(' ')
  );

  const row=result.rows[0];

  if(
    result.rows.length!==1 ||
    row.database_name!==config.database ||
    row.login_role!==config.user ||
    !row.same_role ||
    !row.safe_role ||
    !row.runtime_member ||
    !row.not_owner ||
    !row.schema_usage ||
    !row.no_schema_create
  ){
    throw new Error('AUTH_RUNTIME_ROLE_CONTRACT_FAILED');
  }

  const tables=await pool.query(
    [
      'SELECT c.relname,',
      'c.relrowsecurity AND c.relforcerowsecurity AS protected,',
      "c.relowner::regrole::text='civilization_auth_owner' AS correct_owner,",
      "has_table_privilege(current_user,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') AS direct_access",
      'FROM pg_catalog.pg_class c',
      'JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace',
      "WHERE n.nspname='civilization_auth'",
      "AND c.relkind IN ('r','p')"
    ].join(' ')
  );

  const names=new Set(
    tables.rows.map(x=>x.relname)
  );

  if(
    !requiredTables.every(x=>names.has(x)) ||
    tables.rows.some(x=>
      !x.protected ||
      !x.correct_owner ||
      x.direct_access
    )
  ){
    throw new Error('AUTH_RUNTIME_TABLE_CONTRACT_FAILED');
  }

  const functions=await pool.query(
    [
      'SELECT p.proname,',
      'p.prosecdef AS security_definer,',
      "p.proowner::regrole::text='civilization_auth_owner' AS correct_owner",
      'FROM pg_catalog.pg_proc p',
      'JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace',
      "WHERE n.nspname='civilization_auth'",
      "AND has_function_privilege(current_user,p.oid,'EXECUTE')"
    ].join(' ')
  );

  const actual=functions.rows.map(x=>x.proname).sort();
  const expected=[...requiredFunctions].sort();

  if(
    JSON.stringify(actual)!==JSON.stringify(expected) ||
    functions.rows.some(x=>
      !x.security_definer||!x.correct_owner
    )
  ){
    throw new Error('AUTH_RUNTIME_FUNCTION_CONTRACT_FAILED');
  }
}

export async function createAuthRuntime(
  env=process.env
){
  const config=readAuthRuntimeConfig(env);

  const pool=new Pool(config.poolOptions);

  // Idle connection failures must not crash the process.
  // No raw driver error or connection string is exposed.
  pool.on('error',()=>{});

  try{
    await verifyRuntime(pool,config.poolOptions);

    const repository=createAuthRepository(pool);

    const service=await createPasswordAuthService({
      repository,
      hmacKey:config.hmacKey,
      issueIdentity:issueCivilizationIdentity,
      ttlSeconds:3600
    });

    return Object.freeze({
    handoff:createOsHandoffService(pool),
      service,
      close:()=>pool.end()
    });

  }catch{
    await pool.end().catch(()=>{});
    throw new Error('AUTH_RUNTIME_UNAVAILABLE');
  }finally{
    config.hmacKey.fill(0);
  }
}
