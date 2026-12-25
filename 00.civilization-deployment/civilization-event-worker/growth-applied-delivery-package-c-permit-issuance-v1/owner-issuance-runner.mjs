// Permanent isolated integration adapters. Never use fixture owner memberships in production.
// All connection factories and authority binders are supplied at trusted process construction.
import {bindIssuanceOwnerTransaction} from './permit-issuance.mjs';
import {bindReservationOwnerTransaction} from '../growth-applied-delivery-package-c-global-reservation-v1/reservation.mjs';
import {bindFenceOwnerTransaction} from '../growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
const need=x=>{if(!x)throw Error('R37C_C_ISSUER_TX_DENIED')};
const roles=Object.freeze({persona:'persona_r37c_delivery_owner_v1',civilization:'civilization_r37c_delivery_owner_v1'});
const outcome=(status,value=null)=>Object.freeze({status,value});
// Connectors return NEW connected pg Clients for the disposable fixture DBs.
// The authority binder is a trusted dependency, never a per-request SQL callback.
function makeRunner(mode,{scope,connectPersona,connectCivilization,bindAuthority}={}){
 need(scope==='ISOLATED_OWNER_FIXTURE'&&[connectPersona,connectCivilization,bindAuthority].every(x=>typeof x==='function'));
 return async function run(destination,work){need(Object.hasOwn(roles,destination)&&typeof work==='function');const target=mode==='issue'?'persona':destination;const dbs={},active={};let commitSent=false,confirmed=false,knownRollback=false,value=null,cleanup=true;
 const q=async(db,sql,args=[])=>db.query(sql,args);
 const begin=async(db,role)=>{need((await q(db,'BEGIN ISOLATION LEVEL READ COMMITTED')).command==='BEGIN');await q(db,'SET LOCAL ROLE '+role);await q(db,'SET LOCAL search_path=pg_catalog');await q(db,"SET LOCAL lock_timeout='5s'");await q(db,"SET LOCAL statement_timeout='20s'");};
 try{
  const p=dbs.persona=await connectPersona();need(p&&typeof p.query==='function'&&typeof p.end==='function');active.persona=true;await begin(p,roles.persona);
  // Acquire canonical Persona locks before any peer DB lock. No new lock namespace is introduced.
  await q(p,'SELECT persona_r37c_delivery.fence_lock_v1()');
  const c=await connectCivilization();need(c&&c!==p&&typeof c.query==='function'&&typeof c.end==='function');dbs.civilization=c;active.civilization=true;await begin(c,roles.civilization);
  const ledger=await bindIssuanceOwnerTransaction(p),reservation=await bindReservationOwnerTransaction(p),dest=await bindFenceOwnerTransaction(dbs[destination],destination);
  const authority=await bindAuthority(Object.freeze({persona:p,civilization:c}));need(authority&&typeof authority==='object');
  value=await work(Object.freeze({ledger,reservation,destination:dest,authority}));
  // The other DB's transaction and authority locks remain held through the target COMMIT.
  commitSent=true;const r=await q(dbs[target],'COMMIT');active[target]=false;
  confirmed=r.command==='COMMIT';knownRollback=r.command==='ROLLBACK';need(confirmed||knownRollback);
 }catch{}finally{
  // When COMMIT was sent, never resend COMMIT or pretend its missing response means rollback.
  for(const side of ['civilization','persona'])if(active[side]&&!(commitSent&&side===target))try{need((await q(dbs[side],'ROLLBACK')).command==='ROLLBACK')}catch{cleanup=false}
  for(const side of ['civilization','persona'])if(dbs[side])try{await dbs[side].end()}catch{cleanup=false}
 }
 if(confirmed&&(cleanup||mode==='write'))return outcome('COMMITTED',value);
 if(knownRollback&&cleanup)return outcome('ROLLED_BACK');
 if(commitSent||!cleanup)return outcome('UNKNOWN');return outcome('ROLLED_BACK');
 };
}
// Issuance denies permit release when any cleanup is unconfirmed.
export const createIsolatedOwnerIssuanceRunner=cfg=>makeRunner('issue',cfg);
// Confirmed write COMMIT is not reclassified because peer cleanup failed.
export const createIsolatedOwnerDestinationRunner=cfg=>makeRunner('write',cfg);
