# R37C V4 appointment transaction service

Fixed prepare and execute factories, based on R31's two private operations. This package is orchestration only; no LOGIN/GRANT, SQL installation, HTTP endpoint, or runtime execution authorization. Requires distinct trusted ports, exact evidence readback and positive COMMIT/ROLLBACK command acknowledgement. See the canonical service design. Do not expose an owner connection or accept expected keys, claims, or DB ports from a request.
