BEGIN;

DO $gate$
BEGIN
  IF current_user <> 'civilization_auth_owner'
     OR current_setting(
       'civilization.auth_handoff_approved',true
     ) IS DISTINCT FROM 'yes'
  THEN
    RAISE EXCEPTION 'AUTH_HANDOFF_APPROVAL_REQUIRED';
  END IF;
END
$gate$;

CREATE TABLE civilization_auth.os_handoff (
  code_hash text COLLATE "C" PRIMARY KEY
    CHECK (code_hash ~ '^[0-9a-f]{64}$'),

  source_session_id uuid NOT NULL
    REFERENCES civilization_auth.session(session_id),

  audience_os_code text NOT NULL
    CHECK (audience_os_code IN ('persona','aiworker')),

  state_hash text COLLATE "C" NOT NULL
    CHECK (state_hash ~ '^[0-9a-f]{64}$'),

  verifier_hash text COLLATE "C" NOT NULL
    CHECK (verifier_hash ~ '^[0-9a-f]{64}$'),

  issued_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL,
  consumed_at timestamptz,

  CHECK (expires_at > issued_at),

  CHECK (
    expires_at <= issued_at + interval '120 seconds'
  ),

  CHECK (
    consumed_at IS NULL OR (
      consumed_at >= issued_at
      AND consumed_at < expires_at
    )
  )
);

CREATE INDEX os_handoff_pending_idx
ON civilization_auth.os_handoff(
  source_session_id,expires_at
)
WHERE consumed_at IS NULL;

CREATE INDEX os_handoff_expiry_idx
ON civilization_auth.os_handoff(expires_at);

ALTER TABLE civilization_auth.os_handoff
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE civilization_auth.os_handoff
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON civilization_auth.os_handoff
FROM PUBLIC,civilization_auth_runtime;

CREATE POLICY os_handoff_owner_read
ON civilization_auth.os_handoff
FOR SELECT TO civilization_auth_owner
USING (true);

CREATE POLICY os_handoff_owner_insert
ON civilization_auth.os_handoff
FOR INSERT TO civilization_auth_owner
WITH CHECK (consumed_at IS NULL);

CREATE POLICY os_handoff_owner_consume
ON civilization_auth.os_handoff
FOR UPDATE TO civilization_auth_owner
USING (consumed_at IS NULL)
WITH CHECK (consumed_at IS NOT NULL);

CREATE FUNCTION civilization_auth.guard_os_handoff_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,pg_temp
AS $body$
BEGIN
  IF OLD.consumed_at IS NOT NULL
     OR NEW.consumed_at IS NULL
     OR (
       to_jsonb(NEW)-'consumed_at'
     ) IS DISTINCT FROM (
       to_jsonb(OLD)-'consumed_at'
     )
  THEN
    RAISE EXCEPTION 'AUTH_HANDOFF_MUTATION_DENIED'
      USING ERRCODE='42501';
  END IF;

  RETURN NEW;
END
$body$;

REVOKE ALL ON FUNCTION
civilization_auth.guard_os_handoff_update()
FROM PUBLIC,civilization_auth_runtime;

CREATE TRIGGER os_handoff_consume_guard
BEFORE UPDATE ON civilization_auth.os_handoff
FOR EACH ROW EXECUTE FUNCTION
civilization_auth.guard_os_handoff_update();

CREATE FUNCTION civilization_auth.issue_os_handoff(
  p_token_hash text,
  p_audience text,
  p_code_hash text,
  p_state_hash text,
  p_verifier_hash text
)
RETURNS timestamptz
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $body$
DECLARE
  v_account uuid;
  v_session uuid;
  v_session_expires timestamptz;
  v_now timestamptz;
  v_expires timestamptz;
BEGIN
  IF p_audience IS NULL
     OR p_audience NOT IN ('persona','aiworker')
     OR coalesce(p_token_hash,'') !~ '^[0-9a-f]{64}$'
     OR coalesce(p_code_hash,'') !~ '^[0-9a-f]{64}$'
     OR coalesce(p_state_hash,'') !~ '^[0-9a-f]{64}$'
     OR coalesce(p_verifier_hash,'') !~ '^[0-9a-f]{64}$'
  THEN
    RETURN NULL;
  END IF;

  SELECT s.account_id,s.session_id
    INTO v_account,v_session
  FROM civilization_auth.session s
  WHERE s.token_hash=p_token_hash;

  IF NOT FOUND THEN RETURN NULL; END IF;

  PERFORM a.account_id
  FROM civilization_auth.account a
  WHERE a.account_id=v_account
    AND a.account_status='active'
  FOR SHARE;

  IF NOT FOUND THEN RETURN NULL; END IF;

  SELECT s.expires_at INTO v_session_expires
  FROM civilization_auth.session s
  WHERE s.session_id=v_session
    AND s.account_id=v_account
    AND s.token_hash=p_token_hash
    AND s.revoked_at IS NULL
    AND s.expires_at>clock_timestamp()
  FOR UPDATE;

  IF NOT FOUND THEN RETURN NULL; END IF;

  v_now:=clock_timestamp();

  v_expires:=least(
    v_session_expires,
    v_now+interval '120 seconds'
  );

  IF v_expires<=v_now THEN
    RETURN NULL;
  END IF;

  IF (
    SELECT count(*)
    FROM civilization_auth.os_handoff h
    WHERE h.source_session_id=v_session
      AND h.consumed_at IS NULL
      AND h.expires_at>v_now
  )>=8 THEN
    RETURN NULL;
  END IF;

  INSERT INTO civilization_auth.os_handoff(
    code_hash,source_session_id,
    audience_os_code,state_hash,verifier_hash,
    issued_at,expires_at
  )
  VALUES(
    p_code_hash,v_session,
    p_audience,p_state_hash,p_verifier_hash,
    v_now,v_expires
  );

  RETURN v_expires;
END
$body$;

CREATE FUNCTION civilization_auth.consume_os_handoff(
  p_audience text,
  p_code_hash text,
  p_state_hash text,
  p_verifier_hash text
)
RETURNS TABLE(
  civilization_id text,
  session_expires_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $body$
DECLARE
  v_account uuid;
  v_session uuid;
  v_identity text;
  v_session_expires timestamptz;
  v_now timestamptz;
BEGIN
  IF p_audience IS NULL
     OR p_audience NOT IN ('persona','aiworker')
     OR coalesce(p_code_hash,'') !~ '^[0-9a-f]{64}$'
     OR coalesce(p_state_hash,'') !~ '^[0-9a-f]{64}$'
     OR coalesce(p_verifier_hash,'') !~ '^[0-9a-f]{64}$'
  THEN
    RETURN;
  END IF;

  SELECT s.account_id,s.session_id
    INTO v_account,v_session
  FROM civilization_auth.os_handoff h
  JOIN civilization_auth.session s
    ON s.session_id=h.source_session_id
  WHERE h.code_hash=p_code_hash
    AND h.audience_os_code=p_audience
    AND h.state_hash=p_state_hash
    AND h.verifier_hash=p_verifier_hash
    AND h.consumed_at IS NULL
    AND h.expires_at>clock_timestamp();

  IF NOT FOUND THEN RETURN; END IF;

  SELECT a.civilization_id INTO v_identity
  FROM civilization_auth.account a
  WHERE a.account_id=v_account
    AND a.account_status='active'
  FOR SHARE;

  IF NOT FOUND THEN RETURN; END IF;

  SELECT s.expires_at INTO v_session_expires
  FROM civilization_auth.session s
  WHERE s.session_id=v_session
    AND s.account_id=v_account
    AND s.revoked_at IS NULL
    AND s.expires_at>clock_timestamp()
  FOR UPDATE;

  IF NOT FOUND THEN RETURN; END IF;

  v_now:=clock_timestamp();

  IF v_session_expires<=v_now THEN
    RETURN;
  END IF;

  UPDATE civilization_auth.os_handoff h
  SET consumed_at=v_now
  WHERE h.code_hash=p_code_hash
    AND h.source_session_id=v_session
    AND h.audience_os_code=p_audience
    AND h.state_hash=p_state_hash
    AND h.verifier_hash=p_verifier_hash
    AND h.consumed_at IS NULL
    AND h.expires_at>v_now;

  IF NOT FOUND THEN RETURN; END IF;

  RETURN QUERY SELECT
    v_identity,v_session_expires;
END
$body$;

REVOKE ALL ON FUNCTION
civilization_auth.issue_os_handoff(
  text,text,text,text,text
)
FROM PUBLIC;

REVOKE ALL ON FUNCTION
civilization_auth.consume_os_handoff(
  text,text,text,text
)
FROM PUBLIC;

GRANT EXECUTE ON FUNCTION
civilization_auth.issue_os_handoff(
  text,text,text,text,text
)
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.consume_os_handoff(
  text,text,text,text
)
TO civilization_auth_runtime;

COMMIT;
