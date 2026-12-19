// R37B fixed private PG ports. Client is the trusted, locked node-postgres Client from the composition root.
// No JWT trust decision here. The service must supply its separately verified Auth claims.
const roles=Object.freeze({'persona-review':'r37b_sealed_review_writer_v1','persona-approval':'r37b_sealed_approval_writer_v1','civilization-review':'r37b_civ_sealed_review_v1','civilization-approval':'r37b_civ_sealed_approval_v1'});
const fail=()=>new Error('R37B_PRIVATE_DB_DENIED');
const need=x=>{if(!x)throw fail()};
const text=(x,n)=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=n;
const hex=(x,n)=>{need(typeof x==='string'&&x.length>0&&x.length<=n*2&&x.length%2===0&&/^[0-9a-f]+$/.test(x));return Buffer.from(x,'hex')};
const digest=x=>{need(typeof x==='string'&&/^[0-9a-f]{64}$/.test(x));return x};
const uuid=x=>{need(typeof x==='string'&&/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000');return x};
const json=(x,n)=>{need(text(x,n));const v=JSON.parse(x);need(v!==null&&typeof v==='object'&&!Array.isArray(v));return x};
const schema='persona_applied_delivery_admin.';
const fixed=(fn,casts)=>`SELECT ${schema}${fn}(${casts.map((c,i)=>`$${i+1}::${c}`).join(',')}) AS value`;
const body=r=>hex(r.canonical_bytes_hex,16384),sig=r=>{const b=hex(r.signature_hex,64);need(b.length===64);return b};
const reviewBytes=r=>[body(r),sig(r),hex(r.source_envelope_hex,393216),hex(r.receiver_envelope_hex,393216),hex(r.seal_validation_hex,4194304)];
const approvalBytes=r=>[body(r),sig(r)];
const reviewTypes=['bytea','bytea','bytea','bytea','bytea'],approvalTypes=['bytea','bytea'];
export function createSealedPgPort(kind,cfg,Client){
 need(Object.hasOwn(roles,kind)&&typeof Client==='function'&&cfg&&typeof cfg.host==='string'&&/^[A-Za-z0-9.-]+$/.test(cfg.host)&&Number.isInteger(cfg.port)&&cfg.port>=1&&cfg.port<=65535&&typeof cfg.database==='string'&&/^[A-Za-z0-9_-]+$/.test(cfg.database)&&typeof cfg.user==='string'&&/^[a-z_][a-z0-9_]*$/.test(cfg.user)&&text(cfg.password,16384)&&(Buffer.isBuffer(cfg.ca)||typeof cfg.ca==='string')&&cfg.ca.length>0);
 const role=roles[kind],persona=kind.startsWith('persona-'),approval=kind.endsWith('-approval'),op=approval?'approval':'review';
 const config={host:cfg.host,port:cfg.port,database:cfg.database,user:cfg.user,password:cfg.password,ssl:{ca:Buffer.from(cfg.ca),rejectUnauthorized:true},connectionTimeoutMillis:5000,query_timeout:8000,statement_timeout:5000,idle_in_transaction_session_timeout:15000,application_name:'r37b_sealed_authority_'+kind};
 return Object.freeze({async begin(){
  need(process.env.NODE_TLS_REJECT_UNAUTHORIZED!=='0'&&!Object.keys(process.env).some(k=>/^PG/i.test(k)));
  const c=new Client({...config,ssl:{...config.ssl,ca:Buffer.from(config.ssl.ca)}});let ended=false,bad=false,active=false;
  c.on('error',()=>{bad=true});
  async function q(sql,args=[]){need(!ended&&!bad);const r=await c.query(sql,args);need(!bad);return r}
  async function one(sql,args=[]){const r=await q(sql,args);need(r.rows.length===1&&Object.hasOwn(r.rows[0],'value'));return r.rows[0].value}
  const close=async()=>{if(!ended){ended=true;await c.end()}};
  const rollback=async()=>{if(active){const r=await q('ROLLBACK');active=false;need(r.command==='ROLLBACK')}};
  try{
   await c.connect();
   need(await one('SELECT (current_database()=$1 AND session_user=$2 AND EXISTS(SELECT 1 FROM pg_stat_ssl WHERE pid=pg_backend_pid() AND ssl)) AS value',[config.database,config.user])===true);
   need(await one("SELECT (NOT r.rolsuper AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT r.rolbypassrls AND NOT r.rolinherit AND r.rolcanlogin AND (SELECT count(*) FROM pg_auth_members m WHERE m.member=r.oid)=1 AND EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles e ON e.oid=m.roleid WHERE m.member=r.oid AND e.rolname=$1 AND NOT m.admin_option AND NOT m.inherit_option AND m.set_option AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid))) AS value FROM pg_roles r WHERE r.rolname=session_user",[role])===true);
   await q('BEGIN ISOLATION LEVEL READ COMMITTED');active=true;
   await q('SET LOCAL ROLE '+role);await q('SET LOCAL search_path=pg_catalog');await q("SET LOCAL lock_timeout='2s'");
   need(await one('SELECT (current_user=$1 AND current_setting(\'transaction_isolation\')=\'read committed\') AS value',[role])===true);
   const call=(sql,args)=>{need(active);return one(sql,args)};
   const tx={rollback,close};
   if(persona){
    tx.commit=async()=>{need(active);const r=await q('COMMIT');active=false;need(r.command==='COMMIT')};
    tx.check=(r,proof)=>call(fixed(`private_check_sealed_${op}_v1`,['bytea','jsonb']),[body(r),json(proof,4096)]);
    tx.record=(r,proof)=>call(fixed(`private_record_sealed_${op}_v1`,[...(approval?approvalTypes:reviewTypes),'jsonb']),[...(approval?approvalBytes(r):reviewBytes(r)),json(proof,4096)]);
    tx.recheck=(r,proof)=>call(fixed(`private_recheck_sealed_${op}_v1`,[...(approval?approvalTypes:reviewTypes),'text','jsonb']),[...(approval?approvalBytes(r):reviewBytes(r)),digest(approval?r.signed_sha256:r.review_receipt_sha256),json(proof,4096)]);
    if(approval)tx.loadReview=id=>call(fixed('private_load_sealed_review_v1',['uuid']),[uuid(id)]);
   }else{
    tx.subject=(ref,b)=>call(`SELECT civilization_auth.private_sealed_${op}_subject_v1($1::text,$2::jsonb) AS value`,[digest(ref),json(b,16384)]);
    if(approval)tx.reviewerSubject=b=>call('SELECT civilization_auth.private_sealed_reviewer_subject_v1($1::jsonb) AS value',[json(b,16384)]);
   }
   return Object.freeze(tx);
  }catch{try{await close()}catch{}throw fail()}
 }});
}
