{
  description = "A very basic flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    nixpkgs-neo4j.url = "github:nixos/nixpkgs/7a339d87931bba829f68e94621536cad9132971a";
  };

  outputs = { self, nixpkgs, nixpkgs-neo4j }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs { inherit system; };
    pkgs-neo4j = import nixpkgs-neo4j { inherit system; };
    deps = with pkgs; [
      bloodhound-ce
      postgresql
      pkgs-neo4j.neo4j
    ];
    configBloodHoundCE = pkgs.writeText "bh.conf" ''
{
  "log_level": "INFO",
  "database": {
    "connection": "postgres://bloodhound:bloodhound@localhost:5432/bloodhound?sslmode=disable"
  },
  "neo4j": {
    "connection": "neo4j://neo4j:bloodhound@127.0.0.1:7687"
  },
  "bind_addr": "0.0.0.0:8080"
}
    '';
    bhceapp = pkgs.writeShellApplication {
      name = "bhce";
      runtimeInputs = deps;
      text = ''
        export NEO4J_HOME=/opt/neo4j-test
        if [[ ! -d "/run/postgresql" ]]; then
          mkdir /run/postgresql
          chown postgres /run/postgresql
        fi

        if [[ ! -d "/opt/neo4j-test" ]]; then
       	  mkdir -p /opt/neo4j-test/conf
          ${pkgs-neo4j.neo4j}/bin/neo4j-admin set-initial-password bloodhound
          ${pkgs-neo4j.neo4j}/bin/neo4j start
        else
          neo4j start
        fi

        if [[ ! -d "/opt/psql" ]]; then
          mkdir /opt/psql
          chown postgres -R /opt/psql
          gosu postgres ${pkgs.postgresql}/bin/initdb -D /opt/psql
          gosu postgres ${pkgs.postgresql}/bin/pg_ctl -D /opt/psql start
          gosu postgres ${pkgs.postgresql}/bin/psql -c "CREATE USER bloodhound WITH PASSWORD 'bloodhound';"
          gosu postgres ${pkgs.postgresql}/bin/psql -c "CREATE DATABASE bloodhound OWNER bloodhound;"
        else
          gosu postgres ${pkgs.postgresql}/bin/pg_ctl -D /opt/psql start
        fi



        echo "[+] waiting for all the components to go online..."
        sleep 5
        echo "[+] starting bloodhound-ce"
        ${pkgs.bloodhound-ce}/bin/bloodhound-ce -configfile ${configBloodHoundCE} || true
        ${pkgs-neo4j.neo4j}/bin/neo4j stop
        gosu postgres ${pkgs.postgresql}/bin/pg_ctl -D /opt/psql stop
      '';
    };
  in {
    packages.x86_64-linux.default = bhceapp;

  };
}

