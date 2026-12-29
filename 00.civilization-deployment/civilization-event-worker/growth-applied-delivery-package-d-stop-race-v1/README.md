# R37D stop race PG17 isolated regression

Use derive-stop-runner.cjs only with the pinned COMMIT-cut R1 runner. Production code, SQL and privileges are unchanged. This package contains fixture-only stop contenders and an independent observer, not a stop authority or deployment interface. The terminal stop is committed once; the two write-first rollback cases are not counted as committed stops. See 0601320 for the exact test scope and outstanding cases. Local TAP evidence uses mocked database responses; AWS real PG17 is a distinct gate.
