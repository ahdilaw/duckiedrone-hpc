# Maintainer release checklist

This is an assembled candidate, not a completed production release. The source export was captured after the final Oscar launcher and dashboard revisions. The old Podman environment script referred to a transient `/tmp` job directory and was replaced by a small portable runtime environment script. The old batch.script was only a symlink to a site template; the new batch script is an example. Stock nginx/PHP files are re-extracted from the exact image while three recovered modified configuration files are carried in this repository. The captured generated dashboard files are retained for review. No raw logs, SSH/VNC credentials, private configuration databases or SIF images are bundled.

- [ ] Confirm ownership, upstream license obligations and contributor approval; replace `LICENSE.md` with actual license/notice files as appropriate.
- [ ] On Oscar run `scripts/collect-image-metadata.sh`; verify each image's contents, architecture, origin, immutable digest and permitted redistribution. Copy reviewed SHA256SUMS and update manifest.
- [ ] Verify package versions and clean dashboard seed bootstrap; if the SIF does not contain the initialized packages, document a clean upstream initialization or provide a reviewed redistributable seed.
- [ ] Test `install.sh --local` in an empty runtime, using an approved allocation and original SIF copies/links. Test `check`, `up`, `health`, dashboard Mission Control, renderer, disarmed controller toggles, `down`, `restart` and repeatability. Record exact DTS and renderer versions.
- [ ] Verify all listeners, security assumptions, no unexpected processes, no secrets and no cross-job interference. Do not expose local APIs or change flight safety thresholds. Investigate timing/failsafe instability separately.
- [ ] The initial image upload is at `ahdilaw/duckiedrone-hpc`, revision `673a8863876b34c8a6527b67a128fbc0d9d85feb`. Keep private until redistribution and content review are complete. Verify a fresh download and separate local install using the original revision. Record checksums and provenance for future releases.
- [ ] Run `./tests/static-checks.sh`, review changes and commit the cleaned repository. Publish a public experimental tag only after the rights and reproduction gates are satisfied. Keep MCP in its separate repo.

The initial upload was reported successful by the maintainer. No clean-install cluster execution or new flight test has been performed during packaging.
