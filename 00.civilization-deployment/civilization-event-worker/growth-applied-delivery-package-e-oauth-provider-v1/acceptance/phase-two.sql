\set ON_ERROR_STOP on
SET ROLE civilization_auth_owner;
DO $t$ DECLARE b uuid; BEGIN
 SELECT binding_id INTO STRICT b FROM civilization_auth.oauth_binding WHERE provider_code='google' AND provider_subject_hash=repeat('a',64);
 IF NOT civilization_auth.revoke_oauth_binding_v1(b,'10000000-0000-4000-8000-000000000001',repeat('d',64),gen_random_uuid()) THEN RAISE EXCEPTION 'revocation missing'; END IF;
 IF civilization_auth.revoke_oauth_binding_v1(b,'10000000-0000-4000-8000-000000000001',repeat('e',64),gen_random_uuid()) THEN RAISE EXCEPTION 'duplicate revocation'; END IF;
 BEGIN PERFORM 1 FROM civilization_auth.lock_persona_binding_subject_v1(repeat('d',64)); RAISE EXCEPTION 'persona lock accepted revoked session'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'D1_SUBJECT_DENIED' THEN RAISE; END IF; END;
 IF EXISTS(SELECT 1 FROM civilization_auth.session WHERE oauth_binding_id=b AND revoked_at IS NULL) OR (SELECT count(*) FROM civilization_auth.oauth_binding_revocation_v1 WHERE binding_id=b)<>1 THEN RAISE EXCEPTION 'cascade failure'; END IF;
 BEGIN TRUNCATE civilization_auth.oauth_login_proof_v1; RAISE EXCEPTION 'immutable proof truncate'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'AUTH_IMMUTABLE_RECORD' THEN RAISE; END IF; END;
END $t$;
RESET ROLE;
SET ROLE civilization_auth_runtime;
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM civilization_auth.resolve_session(repeat('5',64))) OR EXISTS(SELECT 1 FROM civilization_auth.resolve_os_handoff_session_v2('persona',repeat('d',64))) OR EXISTS(SELECT 1 FROM civilization_auth.consume_os_handoff('aiworker',repeat('c',64),repeat('e',64),repeat('f',64))) OR civilization_auth.issue_os_handoff(repeat('5',64),'persona',repeat('0',64),repeat('e',64),repeat('f',64)) IS NOT NULL THEN RAISE EXCEPTION 'revoked session/handoff accepted'; END IF;
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.resolve_session(repeat('1',64))) OR NOT EXISTS(SELECT 1 FROM civilization_auth.resolve_session(repeat('7',64))) THEN RAISE EXCEPTION 'unrelated password/yahoo session revoked'; END IF;
END $t$;
RESET ROLE;
SET ROLE civilization_auth_oauth_issuer_v1;
DO $t$ BEGIN
 BEGIN PERFORM civilization_auth.rotate_oauth_session_v1('google',repeat('a',64),repeat('9',64),clock_timestamp(),repeat('8',64),3600,gen_random_uuid(),NULL); RAISE EXCEPTION 'revoked binding issued'; EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'OAUTH_SESSION_DENIED' THEN RAISE; END IF; END;
END $t$;
RESET ROLE;
\echo REVOCATION_CASCADE_AND_OS_DENIAL=PASS
SET ROLE civilization_auth_owner;
INSERT INTO civilization_auth.account(account_id,civilization_id) VALUES('10000000-0000-4000-8000-000000000003','disabled-fixture-id');
SELECT civilization_auth.approve_oauth_binding_v1('10000000-0000-4000-8000-000000000003','disabled-fixture-id','yahoo',repeat('f',64),repeat('9',64),gen_random_uuid());
RESET ROLE;
SET ROLE civilization_auth_oauth_issuer_v1;
SELECT civilization_auth.rotate_oauth_session_v1('yahoo',repeat('f',64),repeat('0',64),clock_timestamp(),repeat('e',64),3600,gen_random_uuid(),NULL);
RESET ROLE;
SET ROLE civilization_auth_owner;
DO $t$ DECLARE b uuid; BEGIN
 SELECT binding_id INTO STRICT b FROM civilization_auth.oauth_binding WHERE provider_code='yahoo' AND provider_subject_hash=repeat('f',64);
 IF NOT civilization_auth.disable_account('10000000-0000-4000-8000-000000000003',gen_random_uuid()) THEN RAISE EXCEPTION 'disable failed'; END IF;
 IF NOT civilization_auth.revoke_oauth_binding_v1(b,'10000000-0000-4000-8000-000000000003',repeat('0',64),gen_random_uuid()) THEN RAISE EXCEPTION 'disabled revocation failed'; END IF;
 IF EXISTS(SELECT 1 FROM civilization_auth.session WHERE oauth_binding_id=b AND revoked_at IS NULL) THEN RAISE EXCEPTION 'disabled session not revoked'; END IF;
END $t$;
RESET ROLE;
\echo DISABLED_ACCOUNT_REVOCATION=PASS
