-- R22 R102 canonical authentication physical foundation.
-- SOURCE ONLY. Production execution requires separate DB GO.
-- Prerequisite: dedicated, reviewed NOLOGIN owner.
-- Runtime access is intentionally not granted.

BEGIN;

DO $$
BEGIN
  IF current_setting(
    'civilization.auth_schema_approved',true
  ) IS DISTINCT FROM 'yes' THEN
    RAISE EXCEPTION 'AUTH_SCHEMA_APPROVAL_REQUIRED';
  END IF;

  IF current_user <> 'civilization_auth_owner'
     OR EXISTS (
       SELECT 1 FROM pg_catalog.pg_roles
       WHERE rolname=current_user
         AND (
           rolcanlogin OR rolsuper OR rolbypassrls
           OR rolcreaterole OR rolcreatedb
         )
     )
  THEN
    RAISE EXCEPTION 'AUTH_SCHEMA_OWNER_REJECTED';
  END IF;
END
$$;

CREATE SCHEMA civilization_auth
  AUTHORIZATION civilization_auth_owner;

REVOKE ALL ON SCHEMA civilization_auth FROM PUBLIC;

CREATE TABLE civilization_auth.account (
  account_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  civilization_id text COLLATE "C" NOT NULL UNIQUE,
  display_name text,
  account_status text NOT NULL DEFAULT 'active'
    CHECK (account_status IN ('active','disabled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  disabled_at timestamptz,
  UNIQUE (account_id,civilization_id),
  CHECK (length(btrim(civilization_id))>0),
  CHECK (
    (account_status='active' AND disabled_at IS NULL)
    OR
    (account_status='disabled' AND disabled_at IS NOT NULL)
  ),
  CHECK (disabled_at IS NULL OR disabled_at>=created_at)
);

CREATE TABLE civilization_auth.login_identifier (
  login_identifier text COLLATE "C" PRIMARY KEY,
  account_id uuid NOT NULL UNIQUE
    REFERENCES civilization_auth.account(account_id),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(login_identifier) BETWEEN 1 AND 128),
  CHECK (login_identifier=btrim(login_identifier)),
  CHECK (login_identifier !~ '^[[:space:]]*$')
);

CREATE TABLE civilization_auth.password_credential (
  identity_credential_id uuid PRIMARY KEY
    DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL
    REFERENCES civilization_auth.account(account_id),
  credential_version integer NOT NULL
    CHECK (credential_version>0),
  credential_status text NOT NULL
    CHECK (
      credential_status IN (
        'active','suspended','revoked','expired','archived'
      )
    ),
  password_hash text NOT NULL,
  effective_from timestamptz NOT NULL DEFAULT now(),
  effective_until timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (account_id,credential_version),
  CHECK (
    password_hash ~
    '^scrypt[$]v1[$]32768[$]8[$]3[$][A-Za-z0-9_-]{22}[$][A-Za-z0-9_-]{43}$'
  ),
  CHECK (
    effective_until IS NULL
    OR effective_until>effective_from
  )
);

CREATE UNIQUE INDEX password_credential_one_active
ON civilization_auth.password_credential(account_id)
WHERE credential_status='active';

CREATE TABLE civilization_auth.oauth_binding (
  binding_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_code text NOT NULL
    CHECK (provider_code IN ('google','yahoo')),
  provider_subject_hash text COLLATE "C" NOT NULL
    CHECK (provider_subject_hash ~ '^[0-9a-f]{64}$'),
  account_id uuid NOT NULL
    REFERENCES civilization_auth.account(account_id),
  binding_status text NOT NULL DEFAULT 'active'
    CHECK (binding_status IN ('active','revoked')),
  created_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz,
  UNIQUE (provider_code,provider_subject_hash),
  CHECK (
    (binding_status='active' AND revoked_at IS NULL)
    OR
    (binding_status='revoked' AND revoked_at IS NOT NULL)
  )
);

CREATE TABLE civilization_auth.identity_issuance_record (
  identity_issuance_record_id uuid PRIMARY KEY
    DEFAULT gen_random_uuid(),
  identity_scope text NOT NULL,
  issuance_ref text NOT NULL,
  issuance_status text NOT NULL CHECK (
    issuance_status IN (
      'pending','approved','issued',
      'revoked','expired','cancelled'
    )
  ),
  account_id uuid,
  issued_identity_code text COLLATE "C",
  requester_scope text NOT NULL,
  governing_basis text NOT NULL,
  source_state_version bigint NOT NULL
    CHECK (source_state_version>0),
  correlation_id uuid NOT NULL,
  issued_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (identity_scope,issuance_ref),
  FOREIGN KEY (account_id,issued_identity_code)
    REFERENCES civilization_auth.account(
      account_id,civilization_id
    ) MATCH FULL,
  CHECK (
    issuance_status<>'issued'
    OR (
      account_id IS NOT NULL
      AND issued_identity_code IS NOT NULL
      AND issued_at IS NOT NULL
    )
  )
);

CREATE TABLE civilization_auth.legal_document_version (
  document_code text COLLATE "C" NOT NULL,
  document_version text COLLATE "C" NOT NULL,
  content_sha256 text NOT NULL
    CHECK (content_sha256 ~ '^[0-9a-f]{64}$'),
  published_at timestamptz NOT NULL,
  PRIMARY KEY (document_code,document_version),
  CHECK (length(btrim(document_code))>0),
  CHECK (length(btrim(document_version))>0)
);

CREATE TABLE civilization_auth.legal_acknowledgment (
  account_id uuid NOT NULL
    REFERENCES civilization_auth.account(account_id),
  document_code text COLLATE "C" NOT NULL,
  document_version text COLLATE "C" NOT NULL,
  acknowledged_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (
    account_id,document_code,document_version
  ),
  FOREIGN KEY (document_code,document_version)
    REFERENCES civilization_auth.legal_document_version(
      document_code,document_version
    )
);

CREATE TABLE civilization_auth.session (
  session_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL
    REFERENCES civilization_auth.account(account_id),
  token_hash text COLLATE "C" NOT NULL UNIQUE
    CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  login_method text NOT NULL
    CHECK (
      login_method IN ('civilization','google','yahoo')
    ),
  issued_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  CHECK (expires_at>issued_at),
  CHECK (revoked_at IS NULL OR revoked_at>=issued_at)
);

CREATE INDEX session_account_idx
ON civilization_auth.session(account_id);

CREATE INDEX session_expiry_idx
ON civilization_auth.session(expires_at)
WHERE revoked_at IS NULL;

CREATE TABLE civilization_auth.auth_audit_event (
  event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid
    REFERENCES civilization_auth.account(account_id),
  session_id uuid
    REFERENCES civilization_auth.session(session_id),
  event_type text NOT NULL CHECK (
    event_type IN (
      'account_registered',
      'account_disabled',
      'credential_changed',
      'provider_bound',
      'provider_revoked',
      'login_succeeded',
      'login_denied',
      'session_issued',
      'session_revoked'
    )
  ),
  correlation_id uuid NOT NULL,
  occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX auth_audit_account_time_idx
ON civilization_auth.auth_audit_event(
  account_id,occurred_at DESC
);

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'account',
    'login_identifier',
    'password_credential',
    'oauth_binding',
    'identity_issuance_record',
    'legal_document_version',
    'legal_acknowledgment',
    'session',
    'auth_audit_event'
  ]
  LOOP
    EXECUTE format(
      'ALTER TABLE civilization_auth.%I ENABLE ROW LEVEL SECURITY',t
    );
    EXECUTE format(
      'ALTER TABLE civilization_auth.%I FORCE ROW LEVEL SECURITY',t
    );
  END LOOP;
END
$$;

REVOKE ALL ON ALL TABLES
IN SCHEMA civilization_auth FROM PUBLIC;

-- Reject unexpected inherited default ACL grants.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_namespace n
      ON n.oid=c.relnamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(c.relacl,acldefault('r',c.relowner))
    ) a
    WHERE n.nspname='civilization_auth'
      AND c.relkind IN ('r','p')
      AND a.grantee<>c.relowner
  ) THEN
    RAISE EXCEPTION 'UNEXPECTED_AUTH_TABLE_GRANT';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_namespace n
    CROSS JOIN LATERAL aclexplode(
      COALESCE(n.nspacl,acldefault('n',n.nspowner))
    ) a
    WHERE n.nspname='civilization_auth'
      AND a.grantee<>n.nspowner
  ) THEN
    RAISE EXCEPTION 'UNEXPECTED_AUTH_SCHEMA_GRANT';
  END IF;
END
$$;

COMMIT;
