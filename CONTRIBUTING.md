# Contributing to Arcveil

Start with [the developer and AI-agent handoff](docs/ai-build-run.md), [architecture](docs/architecture.md) and the read-only `bash scripts/doctor.sh` environment check.

Describe the problem and platform in an issue before making a large change. Small fixes can come directly as pull requests. Preserve license notices and document the source and license of added assets or dependencies.

macOS and Linux share the headphone renderer, tuning format and public behavior. Implement controls on both platforms using native equivalents. Keep UI updates outside the render callback; do not allocate, lock, perform disk/network operations or log audio in a callback. Keep each source's routing and processing state independent.

Run `bash scripts/test-macos.sh` on Apple Silicon with macOS 15 or newer. On Linux, install the development dependencies in `linux/README.md`, then run `make -C linux arcveil test tuning-test multichannel-test`, the isolated routing tests in that guide and `python3 linux/tests/update_test.py`. Run `python3 scripts/check-platforms.py` on either platform.

Tests that create audio devices must run in a disposable audio session, never against a user's desktop server. Report physical hardware and desktop combinations tested; an emulated build does not prove device latency or perceived surround quality. Private Design Lab experiments and local preferences must stay out of pull requests and release artifacts.

Release checks are in `AGENTS.md`. Downloaded packages must be built from the public tree, tested and verified against their published hashes. A successful CI run is a regression check, not a claim of compatibility with every device.
