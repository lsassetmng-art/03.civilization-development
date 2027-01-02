-- R22 R103 controlled authentication database operations.
-- Requires R102 and separately approved owner/runtime roles.
-- Do not execute on production without explicit DB GO.

BEGIN;

DO $$
BEGIN
  IF current_setting(
    'civilization.auth_runtime_approved',true
  ) IS DISTINCT FROM 'yes'
  THEN
    RAISE EXCEPTION 'AUTH_RUNTIME_APPROVAL_REQUIRED';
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
    )
  THEN
    RAISE EXCEPTION 'AUTH_OWNER_REJECTED';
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

-- Legal publication remains under separate administrative control.
ALTER TABLE civilization_auth.legal_document_version
  ADD COLUMN registration_required boolean
  NOT NULL DEFAULT false;

ALTER TABLE civilization_auth.legal_document_version
  ADD CONSTRAINT legal_publication_time_unique
  UNIQUE (document_code,published_at);

-- Prevent audit/session identity mismatches.
ALTER TABLE civilization_auth.session
  ADD CONSTRAINT session_account_pair
  UNIQUE (session_id,account_id);

ALTER TABLE civilization_auth.auth_audit_event
  ADD CONSTRAINT audit_session_account_fk
  FOREIGN KEY (session_id,account_id)
  REFERENCES civilization_auth.session(
    session_id,account_id
  );

ALTER TABLE civilization_auth.auth_audit_event
  ADD CONSTRAINT audit_session_requires_account
  CHECK (session_id IS NULL OR account_id IS NOT NULL);

-- Only the controlled function owner receives table policies.
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'account','login_identifier',
    'password_credential','oauth_binding',
    'identity_issuance_record',
    'legal_document_version','legal_acknowledgment',
    'session','auth_audit_event'
  ]
  LOOP
    EXECUTE format(
      'CREATE POLICY owner_read ON civilization_auth.%I
       FOR SELECT TO civilization_auth_owner USING (true)',
      t
    );
  END LOOP;

  FOREACH t IN ARRAY ARRAY[
    'account','login_identifier',
    'password_credential',
    'identity_issuance_record',
    'legal_acknowledgment',
    'session','auth_audit_event'
  ]
  LOOP
    EXECUTE format(
      'CREATE POLICY owner_insert ON civilization_auth.%I
       FOR INSERT TO civilization_auth_owner
       WITH CHECK (true)',t
    );
  END LOOP;
END
$$;

CREATE POLICY owner_disable
ON civilization_auth.account
FOR UPDATE TO civilization_auth_owner
USING (account_status='active')
WITH CHECK (account_status='disabled');

CREATE POLICY owner_revoke
ON civilization_auth.session
FOR UPDATE TO civilization_auth_owner
USING (revoked_at IS NULL)
WITH CHECK (revoked_at IS NOT NULL);

CREATE FUNCTION civilization_auth.reject_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog
AS $$
BEGIN
  RAISE EXCEPTION 'AUTH_IMMUTABLE_RECORD'
    USING ERRCODE='42501';
END
$$;

CREATE FUNCTION civilization_auth.guard_account_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog
AS $$
BEGIN
  IF NEW.account_id IS DISTINCT FROM OLD.account_id
     OR NEW.civilization_id IS DISTINCT FROM OLD.civilization_id
     OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.display_name IS DISTINCT FROM OLD.display_name
     OR OLD.account_status<>'active'
     OR NEW.account_status<>'disabled'
     OR NEW.disabled_at IS NULL
  THEN
    RAISE EXCEPTION 'AUTH_ACCOUNT_UPDATE_REJECTED'
      USING ERRCODE='42501';
  END IF;

  RETURN NEW;
END
$$;

CREATE FUNCTION civilization_auth.guard_session_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog
AS $$
BEGIN
  IF NEW.session_id IS DISTINCT FROM OLD.session_id
     OR NEW.account_id IS DISTINCT FROM OLD.account_id
     OR NEW.token_hash IS DISTINCT FROM OLD.token_hash
     OR NEW.login_method IS DISTINCT FROM OLD.login_method
     OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
     OR NEW.expires_at IS DISTINCT FROM OLD.expires_at
     OR OLD.revoked_at IS NOT NULL
     OR NEW.revoked_at IS NULL
  THEN
    RAISE EXCEPTION 'AUTH_SESSION_UPDATE_REJECTED'
      USING ERRCODE='42501';
  END IF;

  RETURN NEW;
END
$$;

CREATE TRIGGER account_update_guard
BEFORE UPDATE ON civilization_auth.account
FOR EACH ROW
EXECUTE FUNCTION civilization_auth.guard_account_update();

CREATE TRIGGER session_update_guard
BEFORE UPDATE ON civilization_auth.session
FOR EACH ROW
EXECUTE FUNCTION civilization_auth.guard_session_update();

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'account','session','auth_audit_event',
    'legal_document_version',
    'legal_acknowledgment',
    'identity_issuance_record'
  ]
  LOOP
    EXECUTE format(
      'CREATE TRIGGER protected_delete
       BEFORE DELETE ON civilization_auth.%I
       FOR EACH ROW EXECUTE FUNCTION
       civilization_auth.reject_mutation()',t
    );

    EXECUTE format(
      'CREATE TRIGGER protected_truncate
       BEFORE TRUNCATE ON civilization_auth.%I
       FOR EACH STATEMENT EXECUTE FUNCTION
       civilization_auth.reject_mutation()',t
    );
  END LOOP;

  FOREACH t IN ARRAY ARRAY[
    'auth_audit_event',
    'legal_document_version',
    'legal_acknowledgment'
  ]
  LOOP
    EXECUTE format(
      'CREATE TRIGGER protected_update
       BEFORE UPDATE ON civilization_auth.%I
       FOR EACH ROW EXECUTE FUNCTION
       civilization_auth.reject_mutation()',t
    );
  END LOOP;
END
$$;

-- Only the trusted CivilizationOS service may invoke this function.
-- Identity issuance values and acknowledgments are server-validated.
CREATE FUNCTION civilization_auth.register_password_account(
  p_civilization_id text,
  p_login_identifier text,
  p_display_name text,
  p_password_hash text,
  p_legal_versions jsonb,
  p_issuance_ref text,
  p_governing_basis text,
  p_source_state_version bigint,
  p_correlation_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
DECLARE
  v_account_id uuid;
  v_now timestamptz;
BEGIN
  IF p_civilization_id IS NULL
     OR length(btrim(p_civilization_id))=0
     OR p_civilization_id LIKE 'oauth:%'
     OR p_login_identifier IS NULL
     OR p_password_hash IS NULL
     OR p_issuance_ref IS NULL
     OR length(btrim(p_issuance_ref))=0
     OR p_governing_basis IS NULL
     OR length(btrim(p_governing_basis))=0
     OR p_source_state_version IS NULL
     OR p_source_state_version<1
     OR p_correlation_id IS NULL
  THEN
    RAISE EXCEPTION 'AUTH_REGISTRATION_INPUT_INVALID';
  END IF;

  IF jsonb_typeof(p_legal_versions)
       IS DISTINCT FROM 'object'
     OR octet_length(p_legal_versions::text)>16384
  THEN
    RAISE EXCEPTION 'AUTH_LEGAL_ACK_INVALID';
  END IF;

  IF NOT (
    p_legal_versions ?& ARRAY['terms','privacy']
  ) THEN
    RAISE EXCEPTION 'AUTH_LEGAL_ACK_REQUIRED';
  END IF;

  -- Serialize legal publication against registration.
  LOCK TABLE civilization_auth.legal_document_version
    IN SHARE MODE;

  v_now:=clock_timestamp();

  IF EXISTS (
    SELECT 1 FROM jsonb_each(p_legal_versions) j
    WHERE jsonb_typeof(j.value)<>'string'
  ) THEN
    RAISE EXCEPTION 'AUTH_LEGAL_ACK_INVALID';
  END IF;

  IF EXISTS (
    SELECT 1 FROM jsonb_each_text(p_legal_versions) j
    WHERE NOT EXISTS (
      SELECT 1
      FROM civilization_auth.legal_document_version d
      WHERE d.document_code=j.key
        AND d.document_version=j.value
        AND d.published_at<=v_now
        AND NOT EXISTS (
          SELECT 1
          FROM civilization_auth.legal_document_version n
          WHERE n.document_code=d.document_code
            AND n.published_at>d.published_at
            AND n.published_at<=v_now
        )
    )
  ) THEN
    RAISE EXCEPTION 'AUTH_LEGAL_VERSION_REJECTED';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM civilization_auth.legal_document_version d
    WHERE d.registration_required
      AND d.published_at<=v_now
      AND NOT EXISTS (
        SELECT 1
        FROM civilization_auth.legal_document_version n
        WHERE n.document_code=d.document_code
          AND n.published_at>d.published_at
          AND n.published_at<=v_now
      )
      AND (p_legal_versions->>d.document_code)
          IS DISTINCT FROM d.document_version
  ) THEN
    RAISE EXCEPTION 'AUTH_REQUIRED_NOTICE_MISSING';
  END IF;

  INSERT INTO civilization_auth.account(
    civilization_id,display_name
  ) VALUES (
    p_civilization_id,p_display_name
  ) RETURNING account_id INTO v_account_id;

  INSERT INTO civilization_auth.login_identifier(
    account_id,login_identifier
  ) VALUES (v_account_id,p_login_identifier);

  INSERT INTO civilization_auth.password_credential(
    account_id,credential_version,
    credential_status,password_hash
  ) VALUES (
    v_account_id,1,'active',p_password_hash
  );

  INSERT INTO civilization_auth.identity_issuance_record(
    identity_scope,issuance_ref,issuance_status,
    account_id,issued_identity_code,
    requester_scope,governing_basis,
    source_state_version,correlation_id,issued_at
  ) VALUES (
    'civilization',p_issuance_ref,'issued',
    v_account_id,p_civilization_id,
    'self_registration',p_governing_basis,
    p_source_state_version,p_correlation_id,v_now
  );

  INSERT INTO civilization_auth.legal_acknowledgment(
    account_id,document_code,document_version
  )
  SELECT v_account_id,j.key,j.value
  FROM jsonb_each_text(p_legal_versions) j;

  INSERT INTO civilization_auth.auth_audit_event(
    account_id,event_type,correlation_id
  ) VALUES (
    v_account_id,'account_registered',p_correlation_id
  );

  RETURN v_account_id;
END
$$;

-- Server-only credential lookup. Never expose hashes to browsers.
CREATE FUNCTION civilization_auth.read_password_credential(
  p_login_identifier text
)
RETURNS TABLE(
  account_id uuid,
  identity_credential_id uuid,
  password_hash text
)
LANGUAGE sql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
  SELECT a.account_id,
         c.identity_credential_id,
         c.password_hash
  FROM civilization_auth.login_identifier i
  JOIN civilization_auth.account a
    ON a.account_id=i.account_id
  JOIN civilization_auth.password_credential c
    ON c.account_id=a.account_id
  WHERE i.login_identifier=p_login_identifier
    AND a.account_status='active'
    AND c.credential_status='active'
    AND c.effective_from<=clock_timestamp()
    AND (
      c.effective_until IS NULL
      OR c.effective_until>clock_timestamp()
    );
$$;

-- The service must verify the password before invoking issuance.
CREATE FUNCTION civilization_auth.issue_password_session(
  p_account_id uuid,
  p_credential_id uuid,
  p_token_hash text,
  p_ttl_seconds integer,
  p_correlation_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
DECLARE
  v_session_id uuid;
  v_now timestamptz;
BEGIN
  IF p_ttl_seconds IS NULL
     OR p_ttl_seconds NOT BETWEEN 60 AND 86400
     OR p_correlation_id IS NULL
  THEN
    RAISE EXCEPTION 'AUTH_SESSION_INPUT_INVALID';
  END IF;

  PERFORM 1
  FROM civilization_auth.account a
  WHERE a.account_id=p_account_id
    AND a.account_status='active'
  FOR NO KEY UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'AUTH_SESSION_DENIED';
  END IF;

  v_now:=clock_timestamp();

  IF NOT EXISTS (
    SELECT 1
    FROM civilization_auth.password_credential c
    WHERE c.account_id=p_account_id
      AND c.identity_credential_id=p_credential_id
      AND c.credential_status='active'
      AND c.effective_from<=v_now
      AND (
        c.effective_until IS NULL
        OR c.effective_until>v_now
      )
  ) THEN
    RAISE EXCEPTION 'AUTH_SESSION_DENIED';
  END IF;

  INSERT INTO civilization_auth.session(
    account_id,token_hash,login_method,
    issued_at,expires_at
  ) VALUES (
    p_account_id,p_token_hash,'civilization',
    v_now,v_now+p_ttl_seconds*interval '1 second'
  ) RETURNING session_id INTO v_session_id;

  INSERT INTO civilization_auth.auth_audit_event(
    account_id,session_id,event_type,correlation_id
  ) VALUES
    (
      p_account_id,v_session_id,
      'login_succeeded',p_correlation_id
    ),
    (
      p_account_id,v_session_id,
      'session_issued',p_correlation_id
    );

  RETURN v_session_id;
END
$$;

CREATE FUNCTION civilization_auth.resolve_session(
  p_token_hash text
)
RETURNS TABLE(
  session_id uuid,
  account_id uuid,
  civilization_id text,
  display_name text,
  login_method text,
  expires_at timestamptz
)
LANGUAGE sql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
  SELECT s.session_id,
         a.account_id,
         a.civilization_id,
         a.display_name,
         s.login_method,
         s.expires_at
  FROM civilization_auth.session s
  JOIN civilization_auth.account a
    ON a.account_id=s.account_id
  WHERE s.token_hash=p_token_hash
    AND s.revoked_at IS NULL
    AND s.expires_at>clock_timestamp()
    AND a.account_status='active';
$$;

CREATE FUNCTION civilization_auth.revoke_session(
  p_token_hash text,
  p_correlation_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
DECLARE
  v_session_id uuid;
  v_account_id uuid;
BEGIN
  IF p_correlation_id IS NULL THEN
    RAISE EXCEPTION 'AUTH_CORRELATION_REQUIRED';
  END IF;

  UPDATE civilization_auth.session s
  SET revoked_at=clock_timestamp()
  WHERE s.token_hash=p_token_hash
    AND s.revoked_at IS NULL
    AND s.expires_at>clock_timestamp()
  RETURNING s.session_id,s.account_id
    INTO v_session_id,v_account_id;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  INSERT INTO civilization_auth.auth_audit_event(
    account_id,session_id,event_type,correlation_id
  ) VALUES (
    v_account_id,v_session_id,
    'session_revoked',p_correlation_id
  );

  RETURN true;
END
$$;

-- Administrative function; no application runtime grant.
CREATE FUNCTION civilization_auth.disable_account(
  p_account_id uuid,
  p_correlation_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,pg_temp
AS $$
BEGIN
  IF p_correlation_id IS NULL THEN
    RAISE EXCEPTION 'AUTH_CORRELATION_REQUIRED';
  END IF;

  UPDATE civilization_auth.account a
  SET account_status='disabled',
      disabled_at=clock_timestamp()
  WHERE a.account_id=p_account_id
    AND a.account_status='active';

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  INSERT INTO civilization_auth.auth_audit_event(
    account_id,event_type,correlation_id
  ) VALUES (
    p_account_id,'account_disabled',p_correlation_id
  );

  RETURN true;
END
$$;

REVOKE ALL ON ALL FUNCTIONS
IN SCHEMA civilization_auth FROM PUBLIC;

REVOKE ALL ON ALL TABLES
IN SCHEMA civilization_auth
FROM civilization_auth_runtime;

GRANT USAGE ON SCHEMA civilization_auth
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.register_password_account(
  text,text,text,text,jsonb,text,text,bigint,uuid
)
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.read_password_credential(text)
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.issue_password_session(
  uuid,uuid,text,integer,uuid
)
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.resolve_session(text)
TO civilization_auth_runtime;

GRANT EXECUTE ON FUNCTION
civilization_auth.revoke_session(text,uuid)
TO civilization_auth_runtime;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='civilization_auth'
      AND c.relkind='r'
      AND (
        NOT c.relrowsecurity
        OR NOT c.relforcerowsecurity
        OR has_table_privilege(
          'civilization_auth_runtime',c.oid,
          'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
        )
      )
  ) THEN
    RAISE EXCEPTION 'AUTH_RUNTIME_TABLE_ACCESS_REJECTED';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl,acldefault('f',p.proowner))
    ) a
    WHERE n.nspname='civilization_auth'
      AND a.grantee<>p.proowner
      AND (
        a.grantee<>(
          SELECT oid FROM pg_roles
          WHERE rolname='civilization_auth_runtime'
        )
        OR a.is_grantable
        OR p.proname NOT IN (
          'register_password_account',
          'read_password_credential',
          'issue_password_session',
          'resolve_session',
          'revoke_session'
        )
      )
  ) THEN
    RAISE EXCEPTION 'AUTH_FUNCTION_ACL_REJECTED';
  END IF;
END
$$;

COMMIT;
