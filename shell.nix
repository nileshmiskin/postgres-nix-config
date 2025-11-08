# This file defines a development environment using Nix.
# To use it, run `nix-shell` in the same directory.
#
# IMPORTANT: Ensure this file is saved with Unix-style line endings (LF),
# not Windows-style (CRLF). Windows line endings can cause errors in the
# shellHook script below. Most code editors have a setting for this.

{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  # buildInputs is a list of packages that will be available in the development shell.
  buildInputs = [
    # Needed by DaisyUI JS stuff
    #pkgs.watchman
    # Elixir 1.17.3 on Erlang/OTP 27.
    # The `beam.packages` set ensures that Elixir is built with the specified Erlang version,
    # which is the recommended way to ensure compatibility.
    #pkgs.beam.packages.erlang_27.elixir_1_18

    # The latest Long-Term Support (LTS) version of Node.js.
    # As of the latest nixpkgs, this typically points to Node.js 20.
    #pkgs.nodejs_20

    # The latest stable version of PostgreSQL.
    # This will provide the `psql` client and other command-line tools.
    pkgs.postgresql_17
  ];

  # This hook runs when you enter the nix-shell.
  shellHook = ''
    # To use livebook, we must set default location of escripts on the PATH
    # export PATH=$PATH:/home/nilesh/.mix/escripts

    # Set local directories for data and the connection socket.
    export PGDATA="$PWD/.pgdata"
    export PGSOCKET="$PWD/.pgsocket"

    # Create the directories if they don't exist.
    mkdir -p "$PGDATA" "$PGSOCKET"

    # Set PGHOST to the socket directory so clients like psql connect automatically.
    export PGHOST="$PGSOCKET"

    # Initialize the database directory if it's empty.
    if [ ! -f "$PGDATA/PG_VERSION" ]; then
      echo "Initializing PostgreSQL database in $PGDATA..."
      initdb -D "$PGDATA" > /dev/null
    fi

    # Start the PostgreSQL server in the background, telling it where to place the socket file.
    # The -o flag passes options directly to the 'postgres' command.
    # The -k option specifies the unix_socket_directories.
    echo "Starting PostgreSQL server..."
    pg_ctl -D "$PGDATA" -l "$PGDATA/postgres.log" -o "-k $PGSOCKET" start

    # Ensure host (TCP) localhost entries require md5 too
    grep -q "^host[[:space:]]\+all[[:space:]]\+all[[:space:]]\+127.0.0.1/32" "$PGDATA/pg_hba.conf" || cat >> "$PGDATA/pg_hba.conf" <<'EOF'
    host    all             all             127.0.0.1/32            md5
    host    all             all             ::1/128                 md5
    EOF

    # Reload the PostgreSQL configuration to apply changes to pg_hba.conf.
    pg_ctl -D "$PGDATA" reload

    # Create or set the postgres role password. If the DB role postgres exists, this will alter it; otherwise it creates it as a superuser. 
    psql -v ON_ERROR_STOP=1 --dbname=postgres -c "\
    DO \$\$ \
    BEGIN \
      IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'postgres') THEN \
        CREATE ROLE postgres WITH LOGIN SUPERUSER PASSWORD 'postgres'; \
      ELSE \
        ALTER ROLE postgres WITH PASSWORD 'postgres'; \
      END IF; \
    END \
    \$\$;"

    # Set up a trap to stop the server when the shell exits.
    # This is important to ensure a clean shutdown.
    trap 'echo "Stopping PostgreSQL server..."; pg_ctl -D "$PGDATA" stop' EXIT

    echo "PostgreSQL is running. You can connect with 'psql'."
  '';
}