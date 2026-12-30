-- R22 R104: persistent authentication abuse protection.
-- Production execution requires separate DB GO.
-- Requires R102 and R103 in order.

BEGIN;

DO $$
BEGIN
  IF current_setting(
    'civilization.auth_security_approved',true
  ) IS DISTINCT FROM 'yes'
  THEN
    RAISE EXCEPTION 'AUTH_SECURITY_APPROVAL_REQUIRED';
  END IF;

  IF current_user<>'civilization_auth_owner'
     OR NOT EXISTS (
       SELECT 1 FROM pg_roles
       WHERE rolname=current_user
         AND NOT rolcanlogin
         AND NOT rolsuper
         AND NOT rolbypassrls
         AND NOT rolcreaterole
         AND NOT rolcreatedb
         AND NOT rolreplication
     )
  THEN
    RAISE EXCEPTION 'AUTH_SECURITY_OWNER_REJECTED';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_roles
    WHERE rolname='civilization_auth_runtime'
      AND NOT rolcanlogin
      AND NOT rolsuper
      AND NOT rolbypassrls
      AND NOT rolcreaterole
      AND NOT rolcreatedb
      AND NOT rolreplication
  ) THEN
    RAISE EXCEPTION 'AUTH_RUNTIME_ROLE_REJECTED';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_auth_members m
    JOIN pg_roles r ON r.oid=m.member
    WHERE r.rolname='civilization_auth_runtime'
  ) THEN
    RAISE EXCEPTION 'AUTH_RUNTIME_INHERITANCE_REJECTED';
  END IF;
END
$$;

CREATE TABLE civilization_auth.auth_attempt_bucket (
  operation text NOT NULL
    CHECK (operation IN ('login','signup')),
  scope text NOT NULL
    CHECK (scope IN ('global','source','identifier')),
  subject_hash text COLLATE "C" NOT NULL
    CHECK (subject_hash ~ '^[0-9a-f]{64}$'),
  bucket_start bigint NOT NULL,
  bucket_end bigint NOT NULL,
  attempts integer NOT NULL
    CHECK (attempts BETWEEN 1 AND 300),
  PRIMARY KEY (
    operation,scope,subject_hash,bucket_start
  ),
  CHECK (bucket_end>bucket_start),
  CHECK (bucket_end-bucket_start<=600)
);

CREATE INDEX auth_attempt_bucket_expiry
ON civilization_auth.auth_attempt_bucket(
  operation,bucket_end
);

ALTER TABLE civilization_auth.auth_attempt_bucket
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE civilization_auth.auth_attempt_bucket
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON civilization_auth.auth_attempt_bucket
FROM PUBLIC,civilization_auth_runtime;

CREATE POLICY owner_bucket_access
ON civilization_auth.auth_attempt_bucket
FOR ALL TO civilization_auth_owner
USING (true)
WITH CHECK (true);

-- Caller supplies server-derived HMAC digests only.
-- Never accept source identity or digests from browser JSON.
-- Admission must be committed before password derivation.
CREATE FUNCTION civilization_auth.reserve_auth_attempt(
  p_operation text,
  p_source_hash text,
  p_identifier_hash text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
DECLARE
  v_epoch bigint;
  v_start bigint;
  v_count integer;
  v_rule record;
BEGIN
  IF p_operation IS NULL
     OR p_operation NOT IN ('login','signup')
     OR p_source_hash IS NULL
     OR p_source_hash !~ '^[0-9a-f]{64}$'
     OR p_identifier_hash IS NULL
     OR p_identifier_hash !~ '^[0-9a-f]{64}$'
  THEN
    RAISE EXCEPTION 'AUTH_ATTEMPT_INPUT_INVALID';
  END IF;

  v_epoch:=floor(
    extract(epoch FROM statement_timestamp())
  )::bigint;

  -- Deterministic lock order: global, source, identifier.
  FOR v_rule IN
    SELECT *
    FROM (
      VALUES
      (
        1,'global'::text,repeat('0',64),60,
        CASE WHEN p_operation='login'
             THEN 300 ELSE 60 END
      ),
      (
        2,'source'::text,p_source_hash,
        CASE WHEN p_operation='login'
             THEN 60 ELSE 600 END,
        CASE WHEN p_operation='login'
             THEN 60 ELSE 5 END
      ),
      (
        3,'identifier'::text,p_identifier_hash,
        CASE WHEN p_operation='login'
             THEN 300 ELSE 600 END,
        CASE WHEN p_operation='login'
             THEN 10 ELSE 3 END
      )
    ) AS x(priority,scope,subject_hash,seconds,quota)
    ORDER BY priority
  LOOP
    v_start:=
      (v_epoch/v_rule.seconds)*v_rule.seconds;

    v_count:=NULL;

    INSERT INTO civilization_auth.auth_attempt_bucket AS b(
      operation,scope,subject_hash,
      bucket_start,bucket_end,attempts
    ) VALUES (
      p_operation,v_rule.scope,v_rule.subject_hash,
      v_start,v_start+v_rule.seconds,1
    )
    ON CONFLICT (
      operation,scope,subject_hash,bucket_start
    )
    DO UPDATE
      SET attempts=b.attempts+1
      WHERE b.attempts<v_rule.quota
    RETURNING attempts INTO v_count;

    IF v_count IS NULL THEN
      RETURN false;
    END IF;

    IF v_rule.priority=1 AND v_count=1 THEN
      DELETE FROM civilization_auth.auth_attempt_bucket
      WHERE operation=p_operation
        AND bucket_end<=v_epoch-600;
    END IF;
  END LOOP;

  RETURN true;
END
$$;

CREATE FUNCTION civilization_auth.read_current_registration_documents()
RETURNS TABLE(
  document_code text,
  document_version text,
  content_sha256 text,
  published_at timestamptz
)
LANGUAGE sql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
  SELECT d.document_code,d.document_version,
         d.content_sha256,d.published_at
  FROM (
    SELECT DISTINCT ON (v.document_code)
      v.document_code,v.document_version,
      v.content_sha256,v.published_at,
      v.registration_required
    FROM civilization_auth.legal_document_version v
    WHERE v.published_at<=statement_timestamp()
    ORDER BY v.document_code,v.published_at DESC
  ) d
  WHERE d.registration_required
     OR d.document_code IN ('terms','privacy')
  ORDER BY d.document_code;
$$;

-- Deliberately excludes account lookup and raw identifiers.
CREATE FUNCTION civilization_auth.record_password_login_denied(
  p_correlation_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
BEGIN
  IF p_correlation_id IS NULL THEN
    RAISE EXCEPTION 'AUTH_CORRELATION_REQUIRED';
  END IF;

  INSERT INTO civilization_auth.auth_audit_event(
    event_type,correlation_id
  ) VALUES (
    'login_denied',p_correlation_id
  );
END
$$;

REVOKE ALL ON FUNCTION
civilization_auth.reserve_auth_attempt(text,text,text)
FROM PUBLIC;

REVOKE ALL ON FUNCTION
civilization_auth.read_current_registration_documents()
FROM PUBLIC;

REVOKE ALL ON FUNCTION
civilization_auth.record_password_login_denied(uuid)
FROM PUBLIC;

GRANT EXECUTE ON FUNCTION
civilization_auth.reserve_auth_attempt(text,text,text)
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.read_current_registration_documents()
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.record_password_login_denied(uuid)
TO civilization_auth_runtime;

DO $$
BEGIN
  IF has_table_privilege(
    'civilization_auth_runtime',
    'civilization_auth.auth_attempt_bucket',
    'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
  ) THEN
    RAISE EXCEPTION 'AUTH_BUCKET_DIRECT_ACCESS';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid=c.relnamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(c.relacl,acldefault('r',c.relowner))
    ) a
    WHERE n.nspname='civilization_auth'
      AND c.relname='auth_attempt_bucket'
      AND a.grantee<>c.relowner
  ) THEN
    RAISE EXCEPTION 'AUTH_BUCKET_UNEXPECTED_ACL';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl,acldefault('f',p.proowner))
    ) a
    WHERE n.nspname='civilization_auth'
      AND p.proname IN (
        'reserve_auth_attempt',
        'read_current_registration_documents',
        'record_password_login_denied'
      )
      AND a.grantee<>p.proowner
      AND (
        a.grantee<>(
          SELECT oid FROM pg_roles
          WHERE rolname='civilization_auth_runtime'
        )
        OR a.is_grantable
      )
  ) THEN
    RAISE EXCEPTION 'AUTH_SECURITY_UNEXPECTED_ACL';
  END IF;
END
$$;

COMMIT;
