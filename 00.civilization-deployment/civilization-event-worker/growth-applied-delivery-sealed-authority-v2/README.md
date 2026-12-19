# R124-D4 R37B sealed authority transaction service v2

Adds an approval-only authoritative reviewer binding check before write and before commit, using the exact verified stored review; no caller-supplied reviewer identity. Preserves v1, all wire contracts, DB/Auth separation and HOLD semantics. Requires a dedicated Civilization approval transaction port implementing reviewerSubject; not wired or deployed. Tests use generated Ed25519 and simulated ports. See R37B AUTHORITY_BINDING_DESIGN_R2.
