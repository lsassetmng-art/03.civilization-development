# R124 D4 R37E — Password recovery R2 proven persistence

Date: 2027-01-02 JST. Status: isolated PG17 proven; not deployed.
Parent: 9a5b55f6c2b924601a1fc147da7dde029c61ebad (recovery boundary).

## Responsibilities
- Password owner verifies a credential using real scrypt, rate admission and a trusted gateway; only the private orchestrator receives the one-use approval. No public session issuance or account identity exposure.
- Approval and consumer use distinct fixed-role TLS PG ports. The SQL checks credential binding, exact approval evidence, and transaction consistency; approval write and exact receipt read are separate PL/pgSQL statements. Failure rolls back the transaction. No application-side bypass.
- Preserve the exact AWS-tested SQL, owner and PG port as the implementation package; preserve the runner and its complete staged layout as frozen evidence, not as additional deployable components. Fixture aliases are not production import paths.
- Preserve R1 failure evidence, R2 success evidence, and payload hashes. No replacement of existing packages, no release or migration.

## Verification
Original R2 runner self-test: 25 tests, 12 dependency blobs, 3 SQL body pins. AWS SSM c7af7d3b-3e4a-468c-be18-7bbcf45c6529: isolated PG17 PASS, approval write/read, exact target/multi-device, credential change, commit evidence, ACK race, immutable proof, restart, cleanup and PID preservation. Manifest SHA256 52272d1063ba85849eb8291925cf7cf461e1b61acdfe56b28167855ce24f9532; tar SHA256 c321f2d90d8dfb8204af46b17133e276ad2dd861a532f5341e3a3dc028889849. Recompute both by the exact original runner before persistence. This is report evidence, not a fresh AWS call.

## Git boundary
Add-only isolated successor branch from fixed parent. Main and existing branches are never written. Verify prior dependency blob presence and the exact added tree, verify commit parent, then create a new branch without force. A pre-existing branch is accepted only if its commit has the same tree and exact parent. Unknown write response: inspect ref, never retry blindly. A failed pre-publication candidate is not referenced by any branch created here.

## Open gates
Fresh OAuth reauth, signup unissued recovery/browser clear, password public gateway and UI, real session, auth screen mount, proxy, scheduler, signing custody and AWS UI remain pending. No public integration is implied by this save. Fresh-proof source/branch inventory is read-only; integration requires exact source and a reconciled successor base. RELEASE_GATE=HOLD.
