-- Read-only catalog check; all three roles must have no explicit authority anywhere.
SELECT count(*)=3 AND coalesce(bool_and(NOT r.rolcanlogin AND NOT r.rolinherit AND NOT r.rolsuper AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT r.rolbypassrls AND r.rolconnlimit=-1 AND r.rolvaliduntil IS NULL AND r.rolpassword IS NULL
 AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.roleid=r.oid OR m.member=r.oid OR m.grantor=r.oid)
 AND NOT EXISTS(SELECT 1 FROM pg_db_role_setting s WHERE s.setrole=r.oid)
 AND NOT EXISTS(SELECT 1 FROM pg_shdepend d WHERE d.refclassid='pg_authid'::regclass AND d.refobjid=r.oid)),false)
FROM pg_authid r WHERE r.rolname IN('anon','authenticated','service_role');
