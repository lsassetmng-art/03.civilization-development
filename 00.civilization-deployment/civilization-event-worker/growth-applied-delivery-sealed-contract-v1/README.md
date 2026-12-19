# R124-D4 R37B/C — sealed applied-delivery byte contracts

Permanent, isolated cross-OS contract package. No entrypoint, server, signing service, SQL migration, privileges, network access, or DB calls are provided. It does not authorize any operation. The caller must be a separately verified private composition root; DB origin, live owner observation, independent R33 chain verification, current MFA/appointments and committed-row provenance are separate requirements.

- `applied-approval.mjs`, `applied-evidence.mjs`: byte-identical, hash-pinned R31/R32 dependencies from R36 (not replacements for installed originals).
- `sealed-observation.mjs`: new separate owner attestation version and verifier; R33 evidence is bound into both owners' signed chain. No caller-supplied digest-only authorization.
- `sealed-record.mjs`: sealed review and approval record bytes; reconstructs authoritative stored review bytes and existing R35 receipt formula; no direct DB write.
- `consumption-chain.mjs`: consumption candidate, postcommit evidence signature format and read-only recovery classification. All results are non-authorizing HOLD.
- `sealed-contract.test.mjs`: deterministic time-window / generated-key synthetic tests only. `node --test sealed-contract.test.mjs`.

Deployment requires the detailed design, R37A actual seal PASS, R35 version-gated migration, private per-role SQL and TLS owner/service adapters, live Auth/appointment rechecks, actual AWS PG17 and physical DB/commit fault tests, normal-day regression, and AWS UI end-to-end tests. Do not import this package into a running service before those gates. No source history or production state is altered by these modules.
