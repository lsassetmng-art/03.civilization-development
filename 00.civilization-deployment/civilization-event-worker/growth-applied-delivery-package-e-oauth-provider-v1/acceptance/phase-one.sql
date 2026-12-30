\set ON_ERROR_STOP on
SET ROLE civilization_auth_owner;
-- Test-only accounts, not production migration data.
INSERT INTO civilization_auth.account(account_id,civilization_id) VALUES ('10000000-0000-4000-8000-000000000001','oauth:google:legacy-id-kept'),('10000000-0000-4000-8000-000000000002','existing-second-id');
INSERT INTO civilization_auth.password_credential(identity_credential_id,account_id,credential_version,credential_status,password_hash) VALUES ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',1,'active','scrypt$v1$32768$8$3$'||repeat('A',22)||'$'||repeat('B',43));
SELECT civilization_auth.issue_password_session('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001',repeat('1',64),3600,gen_random_uuid());
-- Existing binding without reviewed mapping approval must not issue a session.
INSERT INTO civilization_auth.oauth_binding(provider_code,provider_subject_hash,account_id) VALUES('google',repeat('a',64),'10000000-0000-4000-8000-000000000001');
RESET ROLE;
SET ROLE civilization_auth_oauth_issuer_v1;
DO $t$ BEGIN
 BEGIN PERFORM civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('2',64),clock_timestamp(),repeat('3',64),3600,gen_random_uuid(),NULL); RAISE EXCEPTION 'unexpected issuance'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'OAUTH_SESSION_DENIED' THEN RAISE; END IF; END;
END $t$;
RESET ROLE;
SET ROLE civilization_auth_owner;
SELECT civilization_auth.approve_oauth_binding_v1('10000000-0000-4000-8000-000000000001','oauth:google:legacy-id-kept','google',repeat('a',64),repeat('b',64),gen_random_uuid());
SELECT civilization_auth.approve_oauth_binding_v1('10000000-0000-4000-8000-000000000001','oauth:google:legacy-id-kept','yahoo',repeat('a',64),repeat('c',64),gen_random_uuid());
DO $t$ BEGIN
 BEGIN PERFORM civilization_auth.approve_oauth_binding_v1('10000000-0000-4000-8000-000000000002','existing-second-id','google',repeat('a',64),repeat('d',64),gen_random_uuid()); RAISE EXCEPTION 'unexpected rebind'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'OAUTH_MAPPING_DENIED' THEN RAISE; END IF; END;
 BEGIN PERFORM civilization_auth.approve_oauth_binding_v1('10000000-0000-4000-8000-000000000001','wrong-id','google',repeat('e',64),repeat('d',64),gen_random_uuid()); RAISE EXCEPTION 'unexpected mismatch'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'OAUTH_MAPPING_DENIED' THEN RAISE; END IF; END;
END $t$;
\echo APPROVED_MAPPING_AND_ID_PRESERVATION=PASS
RESET ROLE;
SET ROLE civilization_auth_oauth_issuer_v1;
SELECT civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('2',64),clock_timestamp(),repeat('3',64),3600,gen_random_uuid(),NULL);
SELECT civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('4',64),clock_timestamp(),repeat('5',64),3600,gen_random_uuid(),repeat('3',64));
SELECT civilization_auth.rotate_oauth_session_v1('yahoo',repeat('a',64),repeat('6',64),clock_timestamp(),repeat('7',64),3600,gen_random_uuid(),NULL);
DO $t$ BEGIN
 BEGIN PERFORM civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('2',64),clock_timestamp(),repeat('8',64),3600,gen_random_uuid(),NULL); RAISE EXCEPTION 'unexpected replay'; EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN PERFORM civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('9',64),clock_timestamp()-interval '121 seconds',repeat('8',64),3600,gen_random_uuid(),NULL); RAISE EXCEPTION 'unexpected stale proof'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'OAUTH_SESSION_DENIED' THEN RAISE; END IF; END;
 BEGIN PERFORM civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('9',64),clock_timestamp(),repeat('8',64),3600,gen_random_uuid(),repeat('3',64)); RAISE EXCEPTION 'unexpected replaced rotation'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'OAUTH_SESSION_REPLACED' THEN RAISE; END IF; END;
 BEGIN PERFORM civilization_auth.approve_oauth_binding_v1('10000000-0000-4000-8000-000000000001','oauth:google:legacy-id-kept','google',repeat('e',64),repeat('d',64),gen_random_uuid()); RAISE EXCEPTION 'issuer has mapping permission'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM 1 FROM civilization_auth.session; RAISE EXCEPTION 'issuer has table permission'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $t$;
RESET ROLE;
SET ROLE civilization_auth_runtime;
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM civilization_auth.resolve_session(repeat('3',64))) OR NOT EXISTS(SELECT 1 FROM civilization_auth.resolve_session(repeat('5',64)) WHERE civilization_id='oauth:google:legacy-id-kept') OR EXISTS(SELECT 1 FROM civilization_auth.resolve_session(repeat('8',64))) THEN RAISE EXCEPTION 'rotation or rollback failure'; END IF;
 BEGIN PERFORM civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('9',64),clock_timestamp(),repeat('8',64),3600,gen_random_uuid(),NULL); RAISE EXCEPTION 'runtime has issuer permission'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF civilization_auth.issue_os_handoff(repeat('5',64),'persona',repeat('d',64),repeat('e',64),repeat('f',64)) IS NULL OR civilization_auth.issue_os_handoff(repeat('5',64),'aiworker',repeat('c',64),repeat('e',64),repeat('f',64)) IS NULL THEN RAISE EXCEPTION 'handoff issue failure'; END IF;
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.consume_os_handoff('persona',repeat('d',64),repeat('e',64),repeat('f',64)) WHERE civilization_id='oauth:google:legacy-id-kept') THEN RAISE EXCEPTION 'handoff consume failure'; END IF;
END $t$;
RESET ROLE;
SET ROLE civilization_auth_owner;
DO $t$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.lock_persona_binding_subject_v1(repeat('d',64)) WHERE cid='oauth:google:legacy-id-kept') THEN RAISE EXCEPTION 'persona lock failure'; END IF;
 IF (SELECT count(*) FROM civilization_auth.oauth_login_proof_v1)<>3 OR (SELECT count(*) FROM civilization_auth.session WHERE oauth_binding_id IS NOT NULL)<>3 THEN RAISE EXCEPTION 'proof rollback failure'; END IF;
 BEGIN UPDATE civilization_auth.oauth_binding SET binding_status='revoked',revoked_at=clock_timestamp() WHERE provider_code='google'; RAISE EXCEPTION 'revocation without evidence'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'OAUTH_REVOCATION_EVIDENCE_REQUIRED' THEN RAISE; END IF; END;
END $t$;
\echo ISSUANCE_ROTATION_REPLAY_ACL=PASS
\echo EXISTING_HANDOFF_AND_PERSONA_LOCK=PASS
RESET ROLE;
