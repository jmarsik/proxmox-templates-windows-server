# Gotchas

## Strict mode in pixi activation scripts leaks into the shell

`pixi shell` sources `[activation].scripts` into the user's bash. A top-level `set -euo pipefail` in
`tools/load-env.sh` leaks: `-u` breaks prompt hooks (`...: unbound variable`) and `-e` then exits the
shell, so the env appears not to activate. Keep strict mode out of scripts that pixi sources.

## `packer validate` fails inside the Claude Code sandbox

In the sandbox every source fails with `Failed to load source type` / `plugin exited before we could
connect`: Packer cannot reach its plugin processes there. Run `packer validate` outside the sandbox, and set
`CHECKPOINT_DISABLE=1` to skip the update check to `checkpoint-api.hashicorp.com`.

## Sysprep "hangs" at the end of the build: Edge AppX registered for one user

Symptom: after the last provisioner the VM never shuts down; `sysprep.exe` keeps running in session 0.
Cause: EdgeUpdate updates Edge during the build and registers `Microsoft.MicrosoftEdge.Stable` for the logged-on
`Administrator` only. Sysprep `/generalize` then fails in `SysprepGeneralizeValidate` (0x80073cf2, "installed for a
user, but not provisioned for all users"). Without `/quiet` it shows an error dialog nobody can see in session 0.
It is a race (only when EdgeUpdate finishes before sysprep), so it looks intermittent on every version and edition.
Diagnose: `C:\Windows\System32\Sysprep\Panther\setupact.log` (directory listings show 0 bytes while sysprep holds it
open; read the content). Fix: `disable-winrm-do-sysprep.ps1` stops EdgeUpdate for the run (startup type unchanged),
removes only non-provisioned per-user AppX packages and runs sysprep with `/quiet`. Do not remove all AppX
packages: inbox apps fail to uninstall and Explorer can break.

## Template half-generalized: Packer stopped the VM while sysprep was still running

Symptom (seen on Server 2025): a clone asks to change the Administrator password at logon, Cloudbase-Init never ran
(service still Manual, no logs), the desktop is black (Explorer and ShellHost crash). In the clone
`HKLM\SYSTEM\Setup\Status\UnattendPasses` shows specialize and oobeSystem 0, `ImageState` is
`IMAGE_STATE_UNDEPLOYABLE`, and `C:\Windows\System32\Sysprep\Panther\setupact.log` of the build run stops in the
middle of generalize, exactly 120 s after it started. Cause: the last `shell-local` provisioner waited a fixed
120 s; then Packer stopped the VM itself. Generalize on 2025 takes longer. Fix: the provisioner polls the Proxmox
API until the VM is stopped. Such a clone cannot be repaired; rebuild the template.

## Server 2025: recovery partition after C: blocks extending C: in clones

Symptom: a clone with a grown disk cannot extend C: (Extend Volume greyed out); the unallocated space sits behind
the WinRE recovery partition. Cause: Server 2025 setup puts the recovery partition after C: (2022 does not create
one). Fix: `remove-recovery-partition.ps1` runs during the 2025 build: `reagentc /disable`, deletes the partition
(`delete partition override` in diskpart), extends C:, `reagentc /enable`. With no recovery partition left,
`reagentc /enable` keeps WinRE on C: (`C:\Recovery\WindowsRE`).
