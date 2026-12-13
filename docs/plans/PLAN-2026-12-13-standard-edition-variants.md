# Plan: Windows Server 2022/2025 Standard edition variants

Add Standard edition template variants next to the existing Datacenter ones, built from the same ISOs.

## Finding

`vm_os_edition` had no effect on the install: both `Autounattend.xml` files hardcoded
`Windows Server <ver> SERVERDATACENTER` as `/IMAGE/NAME`. The variable only reached the template description.

## Changes

1. `autounattend/<ver>-desktop/Autounattend.xml` becomes `Autounattend.xml.pkrtpl`; `/IMAGE/NAME` is
   `Windows Server ${os_version} ${os_edition}`. Both sources pass it via `cd_content` + `templatefile()`.
   One file per Windows version, shared by both editions.
2. Variant names: `2022-desktop` / `2025-desktop` are renamed to `2022-datacenter-desktop` /
   `2025-datacenter-desktop`; new `2022-standard-desktop` / `2025-standard-desktop`.
   Datacenter keeps its vmid, `vm_name` gets `dc` (`win2022-dc-desktop-tpl` 9022, `win2025-dc-desktop-tpl` 9025).
   Standard: `win2022-std-desktop-tpl` 9122, `win2025-std-desktop-tpl` 9125.
3. No new source blocks: `build.sh` maps each variant to the existing `win2022_desktop` / `win2025_desktop`
   source; the pkrvars file supplies edition, name and vmid.
4. Tags gain the edition without the `SERVER` prefix, lower-cased (`datacenter` / `standard`).
5. `build.sh`, `pixi.toml` tasks (`validate-/build-<ver>-datacenter|standard`) and README updated.

## Checks

- `packer validate` passes for all four pkrvars files -> verify: run it.
- Rendered Autounattend contains the right `/IMAGE/NAME` -> verify: `packer console` on `templatefile()`.
- Real build of a Standard variant installs Standard -> verify: user runs a build.
