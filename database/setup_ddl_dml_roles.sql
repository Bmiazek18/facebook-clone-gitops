-- ==============================================================================
-- 12-FACTOR / ZERO-TRUST POSTGRESQL ROLE SEPARATION (DDL vs DML)
-- ==============================================================================
-- Principle of Least Privilege:
-- 1. 'flyway_ddl_admin': Used ONLY by the one-off Kubernetes Migration Job.
--    Has DDL privileges (CREATE, ALTER, DROP, REFERENCES, INDEX).
-- 2. 'app_dml_user': Used ONLY by the long-running application pods.
--    Has DML privileges (SELECT, INSERT, UPDATE, DELETE).
--    CANNOT ALTER, DROP, OR TRUNCATE TABLES, mitigating SQL injection risks.
-- ==============================================================================

-- 1. Create Dedicated DDL Administrator Role
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'flyway_ddl_admin') THEN
        CREATE ROLE flyway_ddl_admin WITH LOGIN PASSWORD 'supersecret_ddl_password';
    END IF;
END
$$;

-- 2. Create Restricted DML Application User Role
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'app_dml_user') THEN
        CREATE ROLE app_dml_user WITH LOGIN PASSWORD 'supersecret_app_password';
    END IF;
END
$$;

-- 3. Grant schema ownership and DDL rights to flyway_ddl_admin
GRANT CONNECT ON DATABASE users_db TO flyway_ddl_admin;
GRANT USAGE, CREATE ON SCHEMA public TO flyway_ddl_admin;

-- 4. Grant schema usage and DML-only rights to app_dml_user
GRANT CONNECT ON DATABASE users_db TO app_dml_user;
GRANT USAGE ON SCHEMA public TO app_dml_user;

-- Grant DML permissions on all existing tables and sequences
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app_dml_user;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_dml_user;

-- Ensure all future tables created by Flyway grant DML-only to app_dml_user
ALTER DEFAULT PRIVILEGES FOR ROLE flyway_ddl_admin IN SCHEMA public
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_dml_user;

ALTER DEFAULT PRIVILEGES FOR ROLE flyway_ddl_admin IN SCHEMA public
    GRANT USAGE, SELECT ON SEQUENCES TO app_dml_user;

-- Explicitly revoke DDL operations from app_dml_user
REVOKE CREATE ON SCHEMA public FROM app_dml_user;
