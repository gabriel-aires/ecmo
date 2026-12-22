# 005 · Who is allowed to ship ECMO?

**Decision** — Build on each target platform. Keep publisher credentials off the runners. Verify the finished archive before using its contents to generate a cask or Scoop manifest.

## Why this matters

An operator grants ECMO access to SSH credentials, infrastructure code and approvals. A malicious update could abuse that access before a single recipe runs. A checksum beside a download can detect corruption, but someone who replaces the download could replace the checksum too.

## How the decision works

1. [Stage](../../packaging/stage.rb) selects dependencies from the locked runtime. Each platform builder handles its own loader and launcher. CI extracts each package elsewhere so accidental dependence on the build path is easier to catch.
2. A maintainer reviews the revision, bundled libraries, native signatures and final archive. A dedicated OpenSSH key signs the bytes in a namespace containing the version and filename. Renaming a signed package or substituting it for a different release fails verification.
3. [Distribution](../../packaging/distribution.rb) verifies that signature against an independent allowed-signers file before generating release metadata. The [release helper](../../packaging/release.rb) signs the metadata too and regenerates it during verification to detect mismatched builds. Local development mode only generates file URLs.
4. An operator who has pinned the publisher's key can [verify a download](../../packaging/signing.md) using OpenSSH before running ECMO. The [Linux installer](../../packaging/install-linux.sh) verifies its staged copy before extracting and testing it. Package managers have their own trust rules. They do not automatically check these detached signatures.

## What remains outside this decision

A signature cannot assess the source, establish freshness or protect a compromised signing workstation. Use a private staging directory without concurrent writers. Check the intended version independently. Keep platform signing and clean installation tests as separate release gates. Never use the release key for host access or recipe approval.
