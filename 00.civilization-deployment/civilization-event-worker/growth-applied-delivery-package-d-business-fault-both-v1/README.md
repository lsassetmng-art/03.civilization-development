# R37D both-destination business fault fixture (R1)

Isolated test code only; not a deployable runtime or a production transport. Derived from the frozen R3 business fixture. The new adapter only redirects the selected destination's dedicated write connection through the previously verified raw TCP fault proxy. It never fabricates a successful COMMIT or an execution permission. It adds the Persona completion-write ACK-loss case without increasing the 24-stage workflow row count. No new database permissions.

Reproduce the derived fixture using `node derive-fixture.cjs <R3 business-coinstall-v1 directory> <new output directory>`; the old input digests are mandatory. Run the independent mock tests with `node --test commit-cut-both.test.mjs`. Full regression evidence is included in the ZIP. The new derived fixture and shell driver must be incorporated into the AWS runner with a new mandatory exact result marker before any AWS execution. No standalone Termux execution is requested.
