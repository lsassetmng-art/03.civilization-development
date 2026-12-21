-- Synthetic baseline ONLY in a freshly initialized disposable PG17 cluster.
-- No production data; reconstruct the two observed relations and function bodies.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $gate$
BEGIN
 IF current_database()<>'r37c_registry_fixture' OR current_user<>'postgres' OR current_setting('server_version_num')::int/10000<>17 OR current_setting('personaos.r37c_registry_fixture_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) OR to_regnamespace('personaos') IS NOT NULL OR to_regnamespace('persona_r37c_keys') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role','persona_r37c_key_storage_owner_v1')) THEN RAISE EXCEPTION 'R37C_DISPOSABLE_FIXTURE_REQUIRED'; END IF;
END $gate$;
CREATE ROLE anon NOLOGIN NOINHERIT;
CREATE ROLE authenticated NOLOGIN NOINHERIT;
CREATE ROLE service_role NOLOGIN NOINHERIT BYPASSRLS;
CREATE ROLE persona_r37c_key_storage_owner_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEROLE NOCREATEDB NOREPLICATION;
CREATE SCHEMA personaos;
CREATE TABLE personaos.signing_key_registry(signing_key_id text PRIMARY KEY,root_signed_pubkey text,is_enabled boolean NOT NULL DEFAULT true,created_at timestamptz NOT NULL DEFAULT now(),alg text DEFAULT 'ed25519',public_key_base64 text,is_active boolean NOT NULL DEFAULT false,is_revoked boolean NOT NULL DEFAULT false,revoked_reason text,revoked_at timestamptz);
CREATE TABLE personaos.revocation_list(revocation_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),kind text NOT NULL CHECK(kind IN ('PACK','SIGNING_KEY')),pack_id uuid,signing_key_id text,reason text NOT NULL DEFAULT '',revoked_at timestamptz NOT NULL DEFAULT now());
ALTER TABLE personaos.signing_key_registry ENABLE ROW LEVEL SECURITY;
ALTER TABLE personaos.signing_key_registry FORCE ROW LEVEL SECURITY;
ALTER TABLE personaos.revocation_list ENABLE ROW LEVEL SECURITY;
ALTER TABLE personaos.revocation_list FORCE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA personaos TO service_role,anon,authenticated;
GRANT ALL ON personaos.signing_key_registry,personaos.revocation_list TO postgres,service_role;
GRANT SELECT ON personaos.revocation_list TO anon,authenticated;
CREATE POLICY revocation_list_public_read ON personaos.revocation_list FOR SELECT TO anon,authenticated USING(true);
CREATE TABLE personaos.security_policy(id integer PRIMARY KEY, require_verified_manifest boolean NOT NULL);
CREATE TABLE personaos.pack_manifests(pack_id text,pack_type text,pack_revision integer,verification_status text,signing_key_id text);
INSERT INTO personaos.security_policy VALUES(1,true);
CREATE FUNCTION personaos.register_signing_key(p_signing_key_id text,p_alg text,p_public_key_base64 text,p_set_active boolean DEFAULT false) RETURNS void LANGUAGE plpgsql AS $function$
BEGIN

  INSERT INTO personaos.signing_key_registry(
    signing_key_id,
    alg,
    public_key_base64,
    is_active,
    is_revoked
  )
  VALUES (
    p_signing_key_id,
    COALESCE(p_alg,'ed25519'),
    p_public_key_base64,
    COALESCE(p_set_active,false),
    false
  )
  ON CONFLICT (signing_key_id) DO UPDATE
  SET alg = EXCLUDED.alg,
      public_key_base64 = EXCLUDED.public_key_base64;

  IF p_set_active THEN
    UPDATE personaos.signing_key_registry
    SET is_active = false
    WHERE signing_key_id <> p_signing_key_id;

    UPDATE personaos.signing_key_registry
    SET is_active = true
    WHERE signing_key_id = p_signing_key_id;
  END IF;

END;
$function$;
CREATE FUNCTION personaos.require_manifest_usable(p_pack_id text,p_pack_type text,p_pack_revision integer) RETURNS void LANGUAGE plpgsql AS $function$
DECLARE
  v_status text;
  v_require_verified boolean;
  v_key_revoked boolean;
BEGIN

  SELECT require_verified_manifest
  INTO v_require_verified
  FROM personaos.security_policy
  WHERE id = 1;

  SELECT pm.verification_status, sk.is_revoked
  INTO v_status, v_key_revoked
  FROM personaos.pack_manifests pm
  LEFT JOIN personaos.signing_key_registry sk
    ON pm.signing_key_id = sk.signing_key_id
  WHERE pm.pack_id = p_pack_id
    AND pm.pack_type = p_pack_type
    AND pm.pack_revision = p_pack_revision;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Manifest not found';
  END IF;

  IF v_key_revoked THEN
    RAISE EXCEPTION 'Signing key revoked';
  END IF;

  IF v_require_verified AND v_status <> 'VERIFIED' THEN
    RAISE EXCEPTION 'Manifest not verified';
  END IF;

END;
$function$;
GRANT EXECUTE ON FUNCTION personaos.register_signing_key(text,text,text,boolean),personaos.require_manifest_usable(text,text,integer) TO postgres,service_role;
COMMIT;
