# Security and privacy

Arcveil processes audio locally. Its diagnostic report is copied only on request and is not uploaded automatically. Review any report before sharing. The app needs system-audio recording permission on macOS to capture linked sources; it does not need Full Disk Access. Optional media controls may require separate platform permissions/integration.

Updates use HTTPS GitHub release assets, SHA-256 verification and staged replacement. These checks protect against accidental corruption and mismatched artifacts; they do not make a compromised release account harmless. Current Mac packages are ad hoc signed, not Developer ID notarized. Source and bundled third-party notices are public.

Do not post credentials, private audio or exploit details in public issues. Use GitHub's private vulnerability reporting if available; otherwise open a minimal issue asking for a private reporting channel without including sensitive details.

Supported downloadable targets and known limitations are in [Compatibility](docs/support.md). Reports should identify the exact version, platform and reproduction steps. A running desktop audio service and OS permissions remain part of the trust boundary.
