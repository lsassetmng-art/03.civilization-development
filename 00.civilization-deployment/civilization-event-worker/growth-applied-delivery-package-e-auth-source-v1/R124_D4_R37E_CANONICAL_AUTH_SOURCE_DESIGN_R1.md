# R124 D4 R37E — Canonical authentication source preservation and wiring gates R1

Date: 2026-12-30 JST. Status: source recovery verified, no deployment or SQL execution approved. Base: c8a9db1c7406850a9d4d33b66c16f49aeef50d3b. Main reference: 092b746c3b6ac989f8115acac13bd396dc101ec3.

## Evidence and ownership

The nine SQL originals in evidence/auth-originals.sha256 are byte-identical to the pinned files in R37E_AUTH_ORIGINAL_RECOVERY_R1.sh (pins originated in the previous R37D R29 specification). Recovery report is retained. These are existing sources, not new migrations. Preserve their exact original repository paths. No application or database changes are implied by Git storage. No duplicate schema, session system, or compatibility shim may be created.

- r22_r102: civilization_auth.account and session etc. Session identity and token hash are DB-owned.
- r22_r103: issue_password_session, resolve_session, revoke_session. resolve_session requires an unrevoked, unexpired DB session and active account. r22_r124_session_rotation supersedes direct runtime issuance with rotate_password_session, not a new session source.
- r22_r104: auth attempt limits and related security/audit controls remain unchanged.
- r22_r115: issue_os_handoff and consume_os_handoff, with state and verifier controls. r22_r119 resolver is superseded for runtime access by r22_r124_c2b1_handoff_revision: resolve_os_handoff_session_v2 returns civilization_id, expiry and source_session_id for consumed handoff, active account and unrevoked/unexpired source session.
- identity-binding.sql: lock_persona_binding_subject_v1, resolve_persona_binding_v1, verified binding registration/revocation. persona-bridge.sql: private_verify_persona_session_v1; existing DB authentication proof verification, not a browser token minting mechanism.

## Integration decision and boundaries

The inspected CivilizationOS Web main login, OAuth callback and HMAC server-session cookie are not sufficient proof of a live canonical DB session or appointment. Do not manufacture session IDs from HMAC claims, browser storage, actor IDs or prepared operations. Do not wire an authorization role from a query parameter. The existing D live-authority runtime verifies Persona token, aal2, matching Persona session, Civilization handoff reference, binding, active appointment and signed operation, independently of E; retain all checks. The E actor contract needs both session IDs, binding ID, role, appointment ID, operation key digest and an expiry. Identity/appointment must be from independently authenticated server sources; expiry cannot exceed verified upstream validity. Recovery authorizer and executor must be distinct and independently verified. Existing destination permit signing is not the user operation signer.

The actual credential custody/issuer, prepared-operation supplier and deployed login/logout path are not yet established by source evidence. No public route will be mounted; no operation credentials are to be persisted in the claim table or printed. The attached inventory is bounded, path/hash/identifier-only; it searches tracked/ordinary untracked JS/TS sources in the existing web and event-worker trees, not databases, secrets, browser storage or live hosts. A match is a candidate, not a production verification. No raw credential-bearing source in the report. A missing candidate is not proof of absence elsewhere. The remote branch is for original preservation, not release. No source files are overwritten.

## Next implementation gate

1. Confirm actual session issuance/rotation/revocation and consumed Persona handoff callers, including deployment linkage, and the server-side custody of live Persona MFA proof. Verify actual appointment lookup and independently bound actor fields.
2. Confirm actual enrolled user-operation signing/approval/observation supplier. Never reuse fixture signer or D permit key for user operation; no browser submission of credentials or raw private key. Preserve normal/recovery contracts and expiration constraints.
3. Compose authenticated E and prepared packet ports; preflight and recheck via existing D. Test revoked/expired session, wrong binding, role, key and signed bytes, replaced session and lost acknowledgment. Preserve PG17 claim semantics and E/D IPC.
4. Mount the dedicated workspace only with formal private runtime service identities and endpoints; isolated AWS browser UI test required for success, denial, duplicate, ambiguous result, and no-release. Production schema changes, service deployment and release require separately established gates.

No real session wiring or AWS UI claim is made by this document. Existing PG17 proof and IPC test evidence remain valid only for their recorded isolated scopes. No central design numbering assigned; central registry not modified.
