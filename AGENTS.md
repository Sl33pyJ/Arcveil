# Start here

For developer and AI-agent setup, read [Build and run](docs/ai-build-run.md), then run `bash scripts/doctor.sh`. Do not install dependencies, change devices or approve permissions silently. The first-run guide is part of the public app on both platforms; keep it skippable and testable.

# Arcveil release workflow

Before pushing a user-facing change, implement its public behavior for macOS and Linux. Compare the controls, settings, defaults and audio behavior on both. Use platform-native equivalents where appropriate. Tell the owner about any unresolved differences before release.

Keep private experiments and local build artifacts outside the public source tree. Build releases from this repository only. Never copy a locally installed application into a release.

Run the macOS and Linux tests described in the READMEs and run `python3 scripts/check-platforms.py`. Check the staged changes and both downloadable packages. Publish matching builds together as a stable GitHub release tagged vMAJOR.MINOR.PATCH with the names expected by both update clients. Verify the uploaded SHA-256 digests and the latest-release endpoint.
