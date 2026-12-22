-- Owner-only storage readback, not a service authorization endpoint. No grants or LOGIN.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
DO $gate$
DECLARE r record; own oid:=to_regrole('persona_r37c_key_storage_owner_v1');
BEGIN
 IF current_user<>'postgres' OR current_setting('personaos.r37c_registry_evidence_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int/10000<>17 OR current_setting('transaction_isolation')<>'read committed' OR own IS NULL THEN RAISE EXCEPTION 'R37C_EVIDENCE_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE oid=own AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=own OR roleid=own) THEN RAISE EXCEPTION 'R37C_EVIDENCE_OWNER_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='persona_r37c_keys' AND nspowner=own) THEN RAISE EXCEPTION 'R37C_EVIDENCE_SCHEMA_DRIFT'; END IF;
 FOR r IN SELECT * FROM (VALUES
 ('persona_r37c_keys.store_verified_enrollment(bytea,bytea,bytea,bytea,text)','0542a1535d43d76a7e1f72dbade264a1'),
 ('persona_r37c_keys.store_verified_revocation(bytea,bytea)','9fea78b7e0549bec2bcca2c30cbf60b5'),
 ('persona_r37c_keys.decode_body(bytea,text,integer)','f1d8244fb577083920025ef9044df0d1'),
 ('persona_r37c_keys.require_authority(jsonb,bigint)','19cdafef5223e1cd28fa40c714a1cc6b'),
 ('persona_r37c_keys.require_epoch(jsonb,integer)','7a07c0da485b196790a0f658cd4adda4')) AS t(sig,body_md5)
 LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure(r.sig) AND proowner=own AND NOT prosecdef AND md5(prosrc)=r.body_md5) THEN RAISE EXCEPTION 'R37C_EVIDENCE_SOURCE_DRIFT'; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('personaos.r37c_registry_fingerprint_v1(text,text,text)') AND proowner='postgres'::regrole AND NOT prosecdef AND md5(prosrc)='19e9e5e12515e05d21db44b3329924f1') THEN RAISE EXCEPTION 'R37C_EVIDENCE_FINGERPRINT_DRIFT'; END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='persona_r37c_keys' AND c.relkind='r' AND c.relname IN ('authorization_consumption','key_binding','binding_revocation') AND c.relowner=own AND c.relrowsecurity AND c.relforcerowsecurity)<>3 THEN RAISE EXCEPTION 'R37C_EVIDENCE_TABLE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM pg_namespace n CROSS JOIN LATERAL aclexplode(coalesce(n.nspacl,acldefault('n',n.nspowner))) a WHERE n.nspname='persona_r37c_keys' AND a.grantee<>own) OR EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE n.nspname='persona_r37c_keys' AND (a.grantee<>own OR p.prosecdef)) OR EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE n.nspname='persona_r37c_keys' AND c.relkind='r' AND a.grantee<>own) THEN RAISE EXCEPTION 'R37C_EVIDENCE_ACL_DRIFT'; END IF;
END $gate$;
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
CREATE FUNCTION persona_r37c_keys.read_storage_evidence_v1(p_kind text,p_authorization uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE a persona_r37c_keys.authorization_consumption%ROWTYPE; e persona_r37c_keys.authorization_consumption%ROWTYPE; b persona_r37c_keys.key_binding%ROWTYPE; k personaos.signing_key_registry%ROWTYPE; v persona_r37c_keys.binding_revocation%ROWTYPE; r personaos.revocation_list%ROWTYPE; j jsonb; ej jsonb; pj jsonb; fp text; ed text; res jsonb; i integer; is_revoke boolean;
BEGIN
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR p_kind IS NULL OR p_kind NOT IN ('enroll','revoke') OR p_authorization IS NULL THEN RAISE EXCEPTION 'R37C_EVIDENCE_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 SELECT * INTO STRICT a FROM persona_r37c_keys.authorization_consumption WHERE authorization_id=p_authorization;
 is_revoke:=p_kind='revoke';
 IF a.operation IS DISTINCT FROM (CASE WHEN is_revoke THEN 'REVOKE' ELSE 'ENROLL' END) THEN RAISE EXCEPTION 'R37C_EVIDENCE_KIND'; END IF;
 SELECT * INTO STRICT b FROM persona_r37c_keys.key_binding WHERE key_binding_id=a.key_binding_id;
 SELECT * INTO STRICT k FROM personaos.signing_key_registry WHERE signing_key_id=b.signing_key_id FOR UPDATE;
 SELECT * INTO STRICT e FROM persona_r37c_keys.authorization_consumption WHERE authorization_id=b.enrollment_id AND operation='ENROLL' AND key_binding_id=b.key_binding_id;
 fp:=personaos.r37c_registry_fingerprint_v1(k.alg,k.public_key_base64,k.root_signed_pubkey);
 IF fp IS NULL OR fp IS DISTINCT FROM b.spki_sha256 OR octet_length(decode(k.public_key_base64,'base64'))<>44 THEN RAISE EXCEPTION 'R37C_EVIDENCE_KEY'; END IF;
 ej:=persona_r37c_keys.decode_body(e.signed_bytes,'persona-r37c-key-enrollment-v1',18);
 pj:=persona_r37c_keys.decode_body(e.proof_bytes,'persona-r37c-key-possession-v1',12);
 ed:=encode(sha256(convert_to('persona-r37c-key-enrollment-evidence-v1','UTF8')||decode('00','hex')||sha256(e.signed_bytes||e.signature)||sha256(e.proof_bytes||e.proof_signature)),'hex');
 IF ed IS DISTINCT FROM b.enrollment_evidence_sha256 OR e.signed_sha256 IS DISTINCT FROM encode(sha256(e.signed_bytes||e.signature),'hex') OR e.proof_sha256 IS DISTINCT FROM encode(sha256(e.proof_bytes||e.proof_signature),'hex') OR pj->>11 IS DISTINCT FROM e.signed_sha256 OR pj->>10 IS DISTINCT FROM e.authorization_id::text OR ej->>12 IS DISTINCT FROM e.authorization_id::text OR ej->>13 IS DISTINCT FROM e.management_operation_id::text OR ej->>14 IS DISTINCT FROM e.root_version::text OR ej->>15 IS DISTINCT FROM e.root_fingerprint OR ej->>10 IS DISTINCT FROM b.valid_from_epoch::text OR ej->>11 IS DISTINCT FROM b.valid_until_epoch::text THEN RAISE EXCEPTION 'R37C_EVIDENCE_ENROLLMENT_LINK'; END IF;
 IF ej->>1 IS DISTINCT FROM b.deployment OR ej->>2 IS DISTINCT FROM b.key_binding_id::text OR ej->>3 IS DISTINCT FROM b.signing_key_id OR ej->>4 IS DISTINCT FROM b.spki_sha256 OR ej->>5 IS DISTINCT FROM b.purpose OR ej->>6 IS DISTINCT FROM b.role_code OR ej->>7 IS DISTINCT FROM b.binding_id::text OR ej->>8 IS DISTINCT FROM b.civilization_id OR ej->>9 IS DISTINCT FROM b.persona_user_id::text THEN RAISE EXCEPTION 'R37C_EVIDENCE_SUBJECT'; END IF;
 FOR i IN 1..9 LOOP IF ej->i IS DISTINCT FROM pj->i THEN RAISE EXCEPTION 'R37C_EVIDENCE_PROOF'; END IF; END LOOP;
 IF is_revoke THEN
  j:=persona_r37c_keys.decode_body(a.signed_bytes,'persona-r37c-key-revocation-v1',18);
  FOR i IN 1..9 LOOP IF j->i IS DISTINCT FROM ej->i THEN RAISE EXCEPTION 'R37C_EVIDENCE_REVOCATION_SUBJECT'; END IF; END LOOP;
  IF j->>10 IS DISTINCT FROM ed OR j->>11 IS DISTINCT FROM a.authorization_id::text OR j->>12 IS DISTINCT FROM a.management_operation_id::text OR j->>14 IS DISTINCT FROM a.root_version::text OR j->>15 IS DISTINCT FROM a.root_fingerprint OR a.proof_sha256 IS NOT NULL OR a.signed_sha256 IS DISTINCT FROM encode(sha256(a.signed_bytes||a.signature),'hex') THEN RAISE EXCEPTION 'R37C_EVIDENCE_REVOCATION_LINK'; END IF;
  SELECT * INTO STRICT v FROM persona_r37c_keys.binding_revocation WHERE key_binding_id=b.key_binding_id AND revocation_id=a.authorization_id;
  SELECT * INTO STRICT r FROM personaos.revocation_list WHERE signing_key_id=b.signing_key_id;
  IF r.revocation_id IS DISTINCT FROM v.registry_revocation_id OR r.kind IS DISTINCT FROM 'SIGNING_KEY' OR r.pack_id IS NOT NULL OR r.reason IS DISTINCT FROM 'R37C_V4_KEY_REVOKED' OR r.revoked_at IS DISTINCT FROM v.revoked_at OR k.revoked_at IS DISTINCT FROM v.revoked_at OR k.revoked_reason IS DISTINCT FROM 'R37C_V4_KEY_REVOKED' OR NOT k.is_revoked OR k.is_active OR k.is_enabled THEN RAISE EXCEPTION 'R37C_EVIDENCE_REVOKED_STATE'; END IF;
 ELSE
  IF a.authorization_id IS DISTINCT FROM e.authorization_id OR NOT k.is_enabled OR NOT k.is_active OR k.is_revoked OR k.revoked_at IS NOT NULL OR k.revoked_reason IS NOT NULL OR EXISTS(SELECT 1 FROM persona_r37c_keys.binding_revocation WHERE key_binding_id=b.key_binding_id) OR EXISTS(SELECT 1 FROM personaos.revocation_list WHERE signing_key_id=b.signing_key_id) THEN RAISE EXCEPTION 'R37C_EVIDENCE_ACTIVE_STATE'; END IF;
 END IF;
 res:=jsonb_build_object('kind',p_kind,'key_binding_id',b.key_binding_id,'signing_key_id',b.signing_key_id,'authorization_id',a.authorization_id,'management_operation_id',a.management_operation_id,'root_version',a.root_version,'root_fingerprint',a.root_fingerprint,'signed_sha256',a.signed_sha256,'proof_sha256',a.proof_sha256,'enrollment_evidence_sha256',ed,'spki_sha256',fp,'purpose',b.purpose,'role_code',b.role_code,'binding_id',b.binding_id,'civilization_id',b.civilization_id,'persona_user_id',b.persona_user_id,'registry_enabled',k.is_enabled,'registry_active',k.is_active,'registry_revoked',k.is_revoked,'binding_revoked',EXISTS(SELECT 1 FROM persona_r37c_keys.binding_revocation WHERE key_binding_id=b.key_binding_id),'registry_revocation_exists',EXISTS(SELECT 1 FROM personaos.revocation_list WHERE signing_key_id=b.signing_key_id));
 IF NOT is_revoke THEN res:=res||jsonb_build_object('valid_from_epoch',b.valid_from_epoch,'valid_until_epoch',b.valid_until_epoch); END IF;
 RETURN res;
END $f$;
CREATE FUNCTION persona_r37c_keys.require_storage_fresh_v1(p_kind text,p_authorization uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE res jsonb; a persona_r37c_keys.authorization_consumption%ROWTYPE; j jsonb; n bigint;
BEGIN
 res:=persona_r37c_keys.read_storage_evidence_v1(p_kind,p_authorization);
 SELECT * INTO STRICT a FROM persona_r37c_keys.authorization_consumption WHERE authorization_id=p_authorization;
 j:=persona_r37c_keys.decode_body(a.signed_bytes,CASE WHEN p_kind='enroll' THEN 'persona-r37c-key-enrollment-v1' ELSE 'persona-r37c-key-revocation-v1' END,18);
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 PERFORM persona_r37c_keys.require_authority(j,n);
 IF p_kind='enroll' AND (persona_r37c_keys.require_epoch(j,10)>n OR persona_r37c_keys.require_epoch(j,11)<=n) THEN RAISE EXCEPTION 'R37C_EVIDENCE_VALIDITY'; END IF;
 RETURN res;
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_keys.read_storage_evidence_v1(text,uuid),persona_r37c_keys.require_storage_fresh_v1(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
DO $acl$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN ('persona_r37c_keys.read_storage_evidence_v1(text,uuid)'::regprocedure,'persona_r37c_keys.require_storage_fresh_v1(text,uuid)'::regprocedure) AND a.grantee<>current_user::regrole) THEN RAISE EXCEPTION 'R37C_EVIDENCE_NEW_ACL_DRIFT'; END IF;
END $acl$;
COMMIT;
