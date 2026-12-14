# Contributing

Open an issue to discuss larger changes. Use a branch from `dev` and target `dev` with your pull request. Include a regression test and describe what failed before the fix. Use only synthetic examples. Report security concerns [privately](SECURITY.md).

## Local checks

Run `bash scripts/check.sh` from the repo root with Python 3, Node.js 22, Docker, Bash and curl. This runs the report test, browser tests and disposable PHP endpoint tests. For a quick check without Docker, run `node --test tests/share-count.test.mjs` and `python3 tests/report.py`.

Keep counters aggregate only. Changes must preserve both browser opt-outs and avoid recording raw URLs, addresses or identifiers.
