-- Read-only catalog snapshot. Compare ACL semantics, not aclitem[] display.
-- PUBLIC is represented by null, distinct from every actual role name.
SELECT jsonb_build_object(
 'name',d.datname,'owner',pg_get_userbyid(d.datdba),
 'encoding',d.encoding,'locale_provider',d.datlocprovider::text,
 'is_template',d.datistemplate,'allow_connections',d.datallowconn,
 'connection_limit',d.datconnlimit,'collate',d.datcollate,
 'ctype',d.datctype,'locale',d.datlocale,'collation_version',d.datcollversion,
 'acl',coalesce((SELECT jsonb_agg(jsonb_build_array(
   CASE WHEN a.grantee=0 THEN NULL ELSE pg_get_userbyid(a.grantee) END,
   pg_get_userbyid(a.grantor),a.privilege_type,a.is_grantable))
   FROM aclexplode(coalesce(d.datacl,acldefault('d',d.datdba))) a),'[]'::jsonb),
 'raw_acl_is_null',d.datacl IS NULL
)::text FROM pg_database d WHERE d.datname=current_database();
