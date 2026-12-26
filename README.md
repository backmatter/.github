# .github

The profile of the organization, and the steps that every project shares when it releases.

## Releasing

A tag `vX.Y.Z` on `main` is a release. Each project only says in its own `release.yml` how its files
are built. The rest is the same everywhere:

| Step | What it does |
| --- | --- |
| `release/verify` | The tag, the version in `Cargo.toml` and `main` have to agree, and all crates have to be ready. |
| `release/crates` | Publishes the crates that crates.io does not have yet, without a stored token. |
| `release/github` | Makes one `SHA256SUMS`, attests every file, uploads them and opens the release. Its text is that of the draft, or the entry in `CHANGELOG.md`. |

They are actions and not a shared workflow, because they then run inside the job of the project:
trusted publishing and `gh attestation verify -R backmatter/<project>` work without any change.

```yaml
jobs:
  verify:
    runs-on: ubuntu-24.04
    outputs:
      tag: ${{ steps.verify.outputs.tag }}
    steps:
      - id: verify
        uses: backmatter/.github/release/verify@<commit>
        with:
          package: tool
          crates: tool-core tool

  # Build with the tag from above, and upload each part as "archive-…".

  crates:
    if: startsWith(github.ref, 'refs/tags/v')
    needs: archives
    runs-on: ubuntu-24.04
    environment: crates.io
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: backmatter/.github/release/crates@<commit>
        with:
          crates: tool-core tool

  github-release:
    if: startsWith(github.ref, 'refs/tags/v')
    needs: crates
    runs-on: ubuntu-24.04
    permissions:
      attestations: write
      contents: write
      id-token: write
    steps:
      - uses: backmatter/.github/release/github@<commit>
        with:
          artifacts: archive-*
```

Pin a full commit. `release/test.sh` tries the steps with stand-ins for `cargo`, `curl` and `gh`.
