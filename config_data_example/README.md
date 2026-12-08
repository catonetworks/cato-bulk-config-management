# config_data_example

Self-contained SAMPLE / reference-test config set (no real tenant data).
Every resource type has a **minimal** and a **kitchen-sink** instance; kitchen-sink policy rules use name-only predicates referencing the example objects plus real Cato catalog names (country/service/appCategory). All cross-references resolve within the set.

    python3 scripts/deploy_all.py --profile <p> --config-dir config_data_example --mode plan
