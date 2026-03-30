#!/usr/bin/env bash
# ================================================================
# PostgreSQL Init Script — n8n Database & User
# ================================================================
# Executed automatically by the postgres Docker image ONLY on the
# very first startup (i.e., when postgres_data volume is empty).
#
# All variables are injected from docker-compose environment:
#   POSTGRES_USER     → superuser (for connection)
#   POSTGRES_DB       → superuser default db (for connection)
#   N8N_DB_USER       → app user to create
#   N8N_DB_PASSWORD   → app user password
# ================================================================

set -euo pipefail

echo ">> [init-n8n] Starting n8n database initialization..."

# ----------------------------------------------------------------
# Step 1: Create the n8n application user (idempotent)
# ----------------------------------------------------------------
psql -v ON_ERROR_STOP=1 \
     --username "$POSTGRES_USER" \
     --dbname   "$POSTGRES_DB"   \
<<-EOSQL

    DO \$\$
    BEGIN
        IF NOT EXISTS (
            SELECT FROM pg_catalog.pg_roles
            WHERE  rolname = '${N8N_DB_USER}'
        ) THEN
            CREATE ROLE "${N8N_DB_USER}"
                WITH LOGIN
                     NOSUPERUSER
                     NOCREATEDB
                     NOCREATEROLE
                     PASSWORD '${N8N_DB_PASSWORD}';
            RAISE NOTICE '[init-n8n] Role % created.', '${N8N_DB_USER}';
        ELSE
            RAISE NOTICE '[init-n8n] Role % already exists. Skipping creation.', '${N8N_DB_USER}';
        END IF;
    END
    \$\$;

    -- Create the n8n database owned by the app user
    CREATE DATABASE n8n
        WITH OWNER     = "${N8N_DB_USER}"
             ENCODING  = 'UTF8'
             LC_COLLATE = 'en_US.utf8'
             LC_CTYPE   = 'en_US.utf8'
             TEMPLATE   = template0;

    -- Explicit privilege grant (belt-and-suspenders)
    GRANT ALL PRIVILEGES ON DATABASE n8n TO "${N8N_DB_USER}";

EOSQL

# ----------------------------------------------------------------
# Step 2: Configure schema-level privileges inside the n8n DB
# ----------------------------------------------------------------
psql -v ON_ERROR_STOP=1 \
     --username "$POSTGRES_USER" \
     --dbname   "n8n"            \
<<-EOSQL

    -- Allow n8n to create and manage its own tables via migrations
    GRANT ALL ON SCHEMA public TO "${N8N_DB_USER}";

    ALTER DEFAULT PRIVILEGES IN SCHEMA public
        GRANT ALL ON TABLES    TO "${N8N_DB_USER}";

    ALTER DEFAULT PRIVILEGES IN SCHEMA public
        GRANT ALL ON SEQUENCES TO "${N8N_DB_USER}";

    ALTER DEFAULT PRIVILEGES IN SCHEMA public
        GRANT ALL ON FUNCTIONS TO "${N8N_DB_USER}";

EOSQL

echo ">> [init-n8n] Done. Database 'n8n' ready for user '${N8N_DB_USER}'."
echo ">> [init-n8n] To add future client databases, add new init scripts"
echo ">> [init-n8n] as 02-init-client.sh, 03-init-client2.sh, etc."
