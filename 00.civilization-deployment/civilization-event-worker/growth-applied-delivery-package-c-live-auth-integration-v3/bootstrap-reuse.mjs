// Isolated fixture read only. Never creates or promotes an appointment administrator.
import assert from 'node:assert/strict';
import {randomUUID,createHash} from 'node:crypto';
const sha=x=>createHash('sha256').update(x).digest('hex');
const uuid=x=>typeof x==='string'&&/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const only=r=>{assert.equal(r.rows.length,1,'existing bootstrap identity must be unique');return r.rows[0]};
export async function readBootstrap(pc,cc){
 const b=only(await pc.query("SELECT a.event_id::text AS bootstrap,a.subject_binding_id::text AS binding_id,a.subject_civilization_id AS civilization_id,a.subject_persona_user_id::text AS persona_user_id,a.actor_civilization_session_id::text AS cs,a.actor_persona_session_id::text AS ps FROM persona_admin.appointment_event a WHERE a.event_kind='bootstrap' AND a.role_code='appointment_admin' AND (a.actor_binding_id,a.actor_civilization_id,a.actor_persona_user_id)=(a.subject_binding_id,a.subject_civilization_id,a.subject_persona_user_id) AND NOT EXISTS(SELECT 1 FROM persona_admin.appointment_event r WHERE r.revokes_event_id=a.event_id)"));
 assert([b.bootstrap,b.binding_id,b.persona_user_id,b.cs,b.ps].every(uuid)&&/^fixture-[a-f0-9-]{36}$/.test(b.civilization_id));
 const {ref}=only(await cc.query("SELECT h.code_hash AS ref FROM civilization_auth.persona_identity_binding b JOIN civilization_auth.account a ON a.account_id=b.account_id AND a.civilization_id=b.civilization_id JOIN civilization_auth.session s ON s.session_id=b.source_session_id AND s.account_id=b.account_id JOIN civilization_auth.os_handoff h ON h.source_session_id=s.session_id WHERE b.binding_id=$1 AND b.civilization_id=$2 AND b.persona_user_id=$3 AND s.session_id=$4 AND b.persona_session_id=$5 AND a.account_status='active' AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp() AND h.audience_os_code='persona' AND h.consumed_at IS NOT NULL AND NOT EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation r WHERE r.binding_id=b.binding_id)",[b.binding_id,b.civilization_id,b.persona_user_id,b.cs,b.ps]));assert(hex(ref));
 const persona=only(await pc.query("SELECT (s.user_id=$1 AND s.id=$2 AND s.aal='aal2' AND s.not_after>clock_timestamp() AND u.is_anonymous=false) AS valid FROM auth.sessions s JOIN auth.users u ON u.id=s.user_id WHERE s.user_id=$1 AND s.id=$2",[b.persona_user_id,b.ps]));assert.equal(persona.valid,true);
 const target={binding_id:b.binding_id,civilization_id:b.civilization_id,persona_user_id:b.persona_user_id};const identity={actor_binding_id:b.binding_id,actor_civilization_id:b.civilization_id,actor_persona_user_id:b.persona_user_id,actor_civilization_session_id:b.cs,actor_persona_session_id:b.ps};
 return {bootstrap:b.bootstrap,target,identity,management:{ref,cs:b.cs,ps:b.ps,sub:b.persona_user_id}};
}
// A negative regression, never an alternate route. Even with bootstrap GUC on, existing history must deny.
export async function reproduceSecondBootstrap(pc,{target,identity}){
 const boot={event_id:randomUUID(),event_kind:'bootstrap',role_code:'appointment_admin',subject_binding_id:target.binding_id,subject_civilization_id:target.civilization_id,subject_persona_user_id:target.persona_user_id,...identity,authorizing_event_id:null,revokes_event_id:null,approval_ref:randomUUID(),approval_sha256:sha(randomUUID()),evidence_sha256:sha(randomUUID())};
 await pc.query('BEGIN');try{await pc.query('SET LOCAL ROLE persona_admin_storage_owner_v1');await pc.query("SET LOCAL persona_admin.bootstrap_approved='yes'");await assert.rejects(pc.query('SELECT persona_admin.record_appointment_event_v1($1::jsonb)::text AS id',[JSON.stringify(boot)]),e=>e.code==='42501'&&e.message==='D2_BOOTSTRAP_DENIED')}finally{assert.equal((await pc.query('ROLLBACK')).command,'ROLLBACK')}
}
