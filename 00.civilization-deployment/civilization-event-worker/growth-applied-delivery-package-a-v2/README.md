# R124 D4 R37C Package A R2

Private management issuer, protected admission/stop state, and Auth-aware key registration/revocation. Install the three migrations only after the exact R3 capability baseline in the isolated PG17 rehearsal. No production login, approval root, actual keys, IAM or UI deployment is authorized by this package.

- `persona-control.sql`: control owner / change writer / issuer separated; append-only pin revisions and independently submitted expected management intent; same lifecycle lock and deferred commit guards.
- `persona-auth.sql`: exact Persona session verifier on the same transaction; raw R3 write grants removed; fixed authorization-aware write functions.
- `civ-auth.sql`: read-only Civilization binding and session checks with canonical account/session locks and separate TLS observer.
- `runtime.mjs`, `enrollment-db.mjs`: fixed private TLS transport, exact existing Auth HTTPS verifier, verified proof scoped to one request, no automatic replay after ambiguous COMMIT.
- `fixture-signatures.mjs`, `a-fixture.mjs`, `run-a-fixture.sh`: synthetic signing and HTTPS authentication provider, real PG17 TLS and concurrency tests on AWS; no real users or root.
- `runtime.test.mjs`: unit and static boundary tests.
- `derive-a-runner.cjs`, `stage-manifest.json`, `run-registry-fixture.sh`, `source-pins.json`: reproducibility and exact source lineage.

The stop fence serializes with committed writes, not an instantaneous distributed kill switch. A transaction obtaining the lifecycle lock first can commit before a later stop. Restoring an older database can rewind the local generation history; independent external custody/high-water verification and production credential setup remain separate release gates. Fixture HTTPS is not the live Supabase Auth endpoint. Only Persona commits business evidence; Civ holds read locks, not distributed write atomicity. No runtime public route is created. See the canonical design record for verification scope and outstanding gates.

R2 freezes R1, fixes fixture handoff seed using canonical issue/consume and reproduces RLS rejection in a savepoint. Exact historical target lookup is selected only for revoke; enrollment remains active-only. AWS must verify R2.
