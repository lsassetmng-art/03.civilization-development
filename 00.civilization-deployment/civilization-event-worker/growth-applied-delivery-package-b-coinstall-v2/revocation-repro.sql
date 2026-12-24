-- Isolated test: planner must reject the original ambiguous predicate.
DO $probe$
#variable_conflict error
DECLARE body jsonb:='{}'::jsonb; original jsonb; rejected boolean:=false;
BEGIN
 BEGIN
  SELECT x.body INTO original FROM persona_admin.execution_appointment_evidence_v4 x WHERE x.body->>'deployment'=body->>'deployment';
 EXCEPTION WHEN ambiguous_column THEN rejected:=true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'R37C_B_R2_REPRO_MISSING'; END IF;
END $probe$;
