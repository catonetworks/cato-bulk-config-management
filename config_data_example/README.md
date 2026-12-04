# config_data_example

Generic, scrubbed, internally-consistent SAMPLE config set.
No real tenant data. All cross-references are name-only and resolve within this set.
Point the tooling at it with:

    python3 scripts/deploy_all.py --profile <p> --config-dir config_data_example --mode plan
