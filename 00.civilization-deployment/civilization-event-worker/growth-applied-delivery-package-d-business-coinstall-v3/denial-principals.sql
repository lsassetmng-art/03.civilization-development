-- R37D R3: only the disposable Civilization cluster needs these named REVOKE targets.
-- No grant, membership, LOGIN, password, or BYPASSRLS is copied from Persona.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='20s';
DO $gate$ BEGIN
 IF current_database()<>'r37c_a_civ_fixture' OR current_user<>'postgres' OR session_user<>current_user OR inet_server_addr() IS NOT NULL OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) OR current_setting('server_version_num')::int<>170011 OR current_setting('data_directory') !~ '/[.]tmp/d23b-r6[.][^/]+/d-business/civilization/db$' OR current_setting('civilization.r37d_denial_principals_fixture_approved',true) IS DISTINCT FROM 'yes' OR to_regnamespace('civilization_auth') IS NULL OR to_regnamespace('persona_r37c_keys') IS NOT NULL OR to_regnamespace('civilization_r37c_delivery') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN('anon','authenticated','service_role')) THEN RAISE EXCEPTION 'R37D_DENIAL_PRINCIPALS_INSTALL_DENIED'; END IF;
END $gate$;
CREATE ROLE anon NOLOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS CONNECTION LIMIT -1;
CREATE ROLE authenticated NOLOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS CONNECTION LIMIT -1;
CREATE ROLE service_role NOLOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS CONNECTION LIMIT -1;
COMMIT;
