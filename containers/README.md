# Container distribution

Nine original images, approximately 7.1 GB in total as reported by the export inventory. `images.txt` is the authoritative filename list. `manifest.json` records observed rounded sizes and the two upstream tags recovered from development logs; tags alone do not pin image content. Other upstream origins and exact digests remain unknown.

## Maintainer procedure (Oscar)

Use the existing nine SIFs instead of repulling mutable tags. Run on a node where reading/hashing images is permitted:

```bash
./scripts/collect-image-metadata.sh "$HOME/scratch/duckie-sif"
```

This writes `image-review/SHA256SUMS`, exact sizes and Apptainer metadata/definition files, without copying the binaries or uploading anything. Review metadata for secrets and check each upstream image, dependency and any modified image for redistribution rights, notices and sensitive files. Inspect the actual image contents as well; metadata alone does not establish safety or licensing. If redistribution is not permitted, document the authorized upstream build/pull route instead.

After review, copy only the approved checksums to the Git repository:

```bash
cp image-review/SHA256SUMS containers/SHA256SUMS
./scripts/verify-images.sh "$HOME/scratch/duckie-sif"
```

Record verified origin references, digests, architecture, build procedure, and licensing in `manifest.json`. Do not commit raw inspect files without review.

## Hugging Face dataset

The original nine images and `SHA256SUMS` were uploaded to [ahdilaw/duckiedrone-hpc](https://huggingface.co/datasets/ahdilaw/duckiedrone-hpc) at revision `673a8863876b34c8a6527b67a128fbc0d9d85feb`. Distribution remains subject to upstream permissions, image-content review and Hugging Face hosting terms. Keep the repository private until those requirements are satisfied.

From the Git repository, in an approved Python environment:

```bash
source ./duckie-env.sh
./scripts/download-images.sh
./install.sh --local
```

The download script defaults to `main`. To reproduce the original upload, set `HF_REVISION` to the commit above before downloading. The installer requires only the nine local image files, not a checksum manifest. For optional integrity checking, obtain a reviewed `SHA256SUMS` from a trusted source for the corresponding revision, then run:

```bash
./scripts/verify-images.sh "$SIF" /path/to/reviewed/SHA256SUMS
```

For maintainers, keep generating checksums and provenance for every new image release. `scripts/stage-hf.sh` retains strict checksum verification before staging. When images change, create a new manifest rather than assuming the old one still applies. Do not publish credentials or raw unreviewed metadata. See the [HF CLI guide](https://huggingface.co/docs/huggingface_hub/guides/cli).
