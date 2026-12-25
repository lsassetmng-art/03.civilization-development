# Package C stage contract v1

Permanent pure verification boundary for the six existing consumption/evidence stages. It binds signed operations to exact committed-row digests and newly signed owner observations; recovery requires historical initial-consumption proof plus current separate grant and executor signatures. See the accompanying design for input provenance and physical-storage prerequisites. It never authorizes SQL, proves commit, grants execution or clears quarantine. No DB, TLS, key issuance, or production integration in this package.

`stage-contract.test.mjs` uses synthetic Ed25519 keys and frozen upstream source contracts. `verify.sh` at the bundle root validates the archive and executes TAP regression tests in place, without accessing repos, AWS, or databases. Only this package's three files are new implementation; bundled dependencies are frozen verification inputs, not replacement files.
