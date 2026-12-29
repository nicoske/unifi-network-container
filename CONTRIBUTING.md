# Contributing

Open an issue before a large change.

- **One change per pull request.** The title follows [Conventional Commits](https://www.conventionalcommits.org) and becomes the commit message: `fix: keep the inform host after a restore`.
- **Test it.** The CI runs the same scripts:

  ```sh
  docker build -t unifi-network:local .
  test/compose.sh
  test/kubernetes.sh postgres
  test/migration.sh
  ```

- **Pin everything.** Images by digest, actions by commit.
- **No Ubiquiti files.** No part of the UniFi package goes into this repository, an issue or a pull request.
- **No privileges.** The container keeps its read-only root filesystem and has no capabilities.

## Releases

[release-please](https://github.com/googleapis/release-please) keeps a release pull request open with the changelog and the next version. Merging it creates the release and its image.

| Commit | Release |
|---|---|
| `fix:` | patch |
| `feat:`, such as a new Network version | minor |
| `feat!:`, `fix!:` | major, or minor before 1.0.0: read the notes before the upgrade |
| other types | none |
