# R124_D4 R37E — Account fence PG17 rollback gate repair R2

Date: 2027-01-01 JST. Scope: test harness and failed-run evidence gate only. Existing approved five-workstream plan unchanged. No production deployment authorization.

## R1 observed failure
- SSM command `9bc2edfa-0783-4d5f-a688-0a232672aa61`, Failed, response 1, remote test line 158, wrapper line 764.
- Remote executed manifest `fa653c3c02a6c45c9fec10a0a14b963fccd96c678593a3dc15ab87290f9accdc`.
- Existing entry install PASS; no account install PASS. Isolated cluster stop, remote cleanup, private runtime unchanged, service restoration PASS. Before/after service PIDs identical.
- Source line 158 calls `has_function_privilege` for `civilization_auth.atomic_recover_v1(text,uuid)`. Actual installed function in the pinned atomic-owner SQL has signature `atomic_recover_v1(text,text,uuid)`. The two-argument reference is erroneous. R1 report does not include raw stderr; remote diagnostic classification is performed in R2 without printing raw stderr. The product DDL rehearsal itself is not proven to have passed beyond the observed line.

## Permanent correction
- Correct the rollback proof signature. Check both new tables absent, all four new functions absent, capture trigger absent, original recovery role retains execute. Query failure or false result both HOLD. Explicit rollback proof marker required for final PASS.
- Preserve R1 receipt and pending evidence without rewriting or deleting them. R2 uses a separate state directory. Before a new send, require the exact local R1 receipt/target/payload hash, terminal Failed response 1 for the pinned instance and command, original manifest, line and cleanup evidence, identical before/after service states, and absence of contradictory success. Unknown or changed evidence is HOLD, never automatic resend. StandardErrorContent only classified; no raw stderr exported from previous command.
- Product account SQL, DB port, product unit tests and real account behavioral runner are byte identical to R1. No business-rule change and no new feature. All previously required real PG17 gates remain required. R2 runs a new isolated cluster after proven R1 cleanup; no production DB access or Git write.

## Validation in creation environment
- Original embedded payload hash and manifest validated before repair.
- 7 new Node harness/evidence tests PASS (mocked SSM response derived from uploaded report); 167 existing Node test runs PASS; total 174 runs, no failures/skips/cancellations.
- Full R2 --self-test exit 0, static SQL checks only. Remote wrapper bytes 49,217, request size and shell syntax gates PASS.
- R2 remote manifest `5ba7b0615d124632f17d1248da094f169935fadd6ee9af8304236c285e5f65f8`; compressed payload `64dd489a0a8d27493f5784fb15140171834f58a0a75570f00bd4f14f51bce0f6` (self-test without dev pause; manifest independent of pause flag).
- AWS R2, real PG17 DDL and behavioral execution, actual prior stderr classification, browser UI: NOT RUN in creation environment. Release HOLD. No additional product workstream. After real success, combine evidence persistence and remaining integration preparation where safe.
