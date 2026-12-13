# Gotchas

## Strict mode in pixi activation scripts leaks into the shell

`pixi shell` sources `[activation].scripts` into the user's bash. A top-level `set -euo pipefail` in
`tools/load-env.sh` leaks: `-u` breaks prompt hooks (`...: unbound variable`) and `-e` then exits the
shell, so the env appears not to activate. Keep strict mode out of scripts that pixi sources.

## `packer validate` fails inside the Claude Code sandbox

In the sandbox every source fails with `Failed to load source type` / `plugin exited before we could
connect`: Packer cannot reach its plugin processes there. Run `packer validate` outside the sandbox, and set
`CHECKPOINT_DISABLE=1` to skip the update check to `checkpoint-api.hashicorp.com`.
