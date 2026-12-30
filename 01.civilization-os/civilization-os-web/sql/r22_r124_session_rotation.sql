-- R124: atomic replacement of the exact presented session.
-- Production execution requires separate DB GO.

BEGIN;

DO $gate$
BEGIN
  IF current_user <> 'civilization_auth_owner'
     OR current_setting(
       'civilization.auth_session_rotation_approved',true
     ) IS DISTINCT FROM 'yes'
  THEN
    RAISE EXCEPTION 'AUTH_SESSION_ROTATION_APPROVAL_REQUIRED';
  END IF;
END
$gate$;

CREATE FUNCTION civilization_auth.rotate_password_session(
  p_account_id uuid,
  p_credential_id uuid,
  p_token_hash text,
  p_ttl_seconds integer,
  p_correlation_id uuid,
  p_previous_token_hash text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $body$
DECLARE
  v_session_id uuid;
BEGIN
  IF coalesce(p_token_hash,'') !~ '^[0-9a-f]{64}$'
     OR (
       p_previous_token_hash IS NOT NULL
       AND (
         p_previous_token_hash !~ '^[0-9a-f]{64}$'
         OR p_previous_token_hash=p_token_hash
       )
     )
  THEN
    RAISE EXCEPTION 'AUTH_SESSION_ROTATION_INPUT_INVALID';
  END IF;

  -- Existing issuance validates the account, credential and TTL.
  -- Its changes remain in this same database transaction.
  v_session_id:=civilization_auth.issue_password_session(
    p_account_id,
    p_credential_id,
    p_token_hash,
    p_ttl_seconds,
    p_correlation_id
  );

  IF p_previous_token_hash IS NOT NULL THEN
    IF NOT civilization_auth.revoke_session(
      p_previous_token_hash,p_correlation_id
    ) THEN
      -- A competing rotation or logout already consumed
      -- this still-unexpired session. Roll back issuance.
      IF EXISTS (
        SELECT 1
        FROM civilization_auth.session s
        WHERE s.token_hash=p_previous_token_hash
          AND s.expires_at>clock_timestamp()
          AND s.revoked_at IS NOT NULL
      ) THEN
        RAISE EXCEPTION 'AUTH_SESSION_REPLACED';
      END IF;
    END IF;
  END IF;

  RETURN v_session_id;
END
$body$;

REVOKE ALL ON FUNCTION
civilization_auth.rotate_password_session(
  uuid,uuid,text,integer,uuid,text
)
FROM PUBLIC;

REVOKE EXECUTE ON FUNCTION
civilization_auth.issue_password_session(
  uuid,uuid,text,integer,uuid
)
FROM PUBLIC,civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.rotate_password_session(
  uuid,uuid,text,integer,uuid,text
)
TO civilization_auth_runtime;

COMMIT;
