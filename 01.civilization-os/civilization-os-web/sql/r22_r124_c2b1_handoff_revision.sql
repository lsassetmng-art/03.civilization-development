BEGIN;

DO $gate$
BEGIN
  IF current_user <> 'civilization_auth_owner'
     OR current_setting(
       'civilization.auth_handoff_revision_approved',true
     ) IS DISTINCT FROM 'yes'
  THEN
    RAISE EXCEPTION 'AUTH_HANDOFF_REVISION_APPROVAL_REQUIRED';
  END IF;
END
$gate$;

CREATE FUNCTION civilization_auth.resolve_os_handoff_session_v2(
  p_audience text,
  p_code_hash text
)
RETURNS TABLE(
  civilization_id text,
  session_expires_at timestamptz,
  source_session_id uuid
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $body$
  SELECT a.civilization_id,s.expires_at,s.session_id
  FROM civilization_auth.os_handoff h
  JOIN civilization_auth.session s
    ON s.session_id=h.source_session_id
  JOIN civilization_auth.account a
    ON a.account_id=s.account_id
  WHERE p_audience IN ('persona','aiworker')
    AND p_code_hash ~ '^[0-9a-f]{64}$'
    AND h.code_hash=p_code_hash
    AND h.audience_os_code=p_audience
    AND h.consumed_at IS NOT NULL
    AND s.revoked_at IS NULL
    AND s.expires_at>statement_timestamp()
    AND a.account_status='active';
$body$;

REVOKE ALL ON FUNCTION
civilization_auth.resolve_os_handoff_session_v2(text,text)
FROM PUBLIC;

GRANT EXECUTE ON FUNCTION
civilization_auth.resolve_os_handoff_session_v2(text,text)
TO civilization_auth_runtime;

REVOKE EXECUTE ON FUNCTION
civilization_auth.resolve_os_handoff_session(text,text)
FROM PUBLIC,civilization_auth_runtime;

COMMIT;
