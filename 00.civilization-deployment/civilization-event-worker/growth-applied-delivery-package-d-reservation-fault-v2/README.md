# R37D reservation fault v2 (isolated fixture only)

The authoritative implementation is the SHA-pinned R3 runner plus `derive-runner.cjs`, `fault-barrier.mjs` and `reservation-evidence.mjs`. No production module is edited. The derived fault-only runtime is not a deployment entrypoint. It must never issue a signature or dispatch a write. Original distribution hashes and derived runner hash are specified in design 0601310.

`node derive-runner.cjs <verified R3 runner> <output>`; `R37D_RUNNER=<output> node --test reservation-fault.test.mjs`. The distribution also verifies the saved R3 and normal-day reports/SSM plans, runs the runner's self-test, and persists the design and implementation as separate append-only Git commits. `--auth` performs lightweight AWS login/STS only; `--run` and `--resume` do not open a browser.

The older `fault-boundary.test.mjs`, `role-fault-fixture.mjs`, `run-linux-tests.sh` and 3 TAP logs are frozen evidence from the earlier real-Linux/simulated-DB tests. They are not represented as new runs. `reconstructed-unit.tap` and `runner-selftest.log` are local R2 evidence only. No production DB access or release. AWS actual fault tests are still required.
