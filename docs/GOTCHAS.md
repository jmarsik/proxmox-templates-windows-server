# Gotchas

## Strict mode in pixi activation scripts leaks into the shell

`pixi shell` sources `[activation].scripts` into the user's bash. A top-level `set -euo pipefail` in
`tools/load-env.sh` leaks: `-u` breaks prompt hooks (`...: unbound variable`) and `-e` then exits the
shell, so the env appears not to activate. Keep strict mode out of scripts that pixi sources.
