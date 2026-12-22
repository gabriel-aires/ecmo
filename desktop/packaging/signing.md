# Verify before extraction

Use OpenSSH with `ssh-keygen -Y` on a trusted workstation. This procedure covers individual archives and package manager manifests. It is independent of SSH host trust, Git approval, Apple notarization and Windows Authenticode.

**No production key has been enrolled.** Treat all existing downloads as evaluation builds. Until the maintainer publishes a fingerprint through an independent channel, there is no authenticated public release.

## Operator

1. Obtain the **release** public key independently of the archive. Compare `ssh-keygen -lf maintainer.pub` with the pinned fingerprint. Stop if it differs or if the maintainer has revoked it.
2. Store a single line in a private allowed-signers file, replacing the key with the verified public key. Keep this file outside the download directory.

```text
ecmo-desktop ssh-ed25519 <verified-public-key>
```

3. Obtain the archive and its adjacent `.sig`. Select the expected version from the release announcement. The following example verifies the bytes before any archive inspection and needs no ECMO code.

```sh
set -eu
version=0.1.0
file=ecmo-libui-linux-x86_64.tar.gz
ssh-keygen -Y verify -f "$HOME/.ssh/ecmo-release-signers" -I ecmo-desktop \
  -n "ecmo-desktop-v$version-$file" -s "$file.sig" < "$file"
```

Use the original filename. Verify the Homebrew cask or Scoop manifest the same way before installing it. Work in a private directory. A valid signature does not establish freshness. Reject older versions unless performing an intentional rollback.

## Maintainer

Use a dedicated, protected release key outside the checkout. Prefer a hardware-backed key or an encrypted key in an agent. Never reuse a host login key. Do not send private keys to the build job. Register the public key and verify the expected identity first. On compromise stop distribution, withdraw the key, communicate the replacement out of band and rebuild from a reviewed revision. Remove the old key from verifiers.

### Prepare a matched set

Use a private workspace with a single writer. Inspect the inputs and finish platform signing first. The example selects Linux only. Choose `brew` for Linux and both Macs, `scoop` for Windows, or `all` for all four archives. Use a new output directory for each attempt.

```sh
set -eu
export ECMO_RELEASE_SIGNERS="$HOME/.ssh/ecmo-release-signers"
version=0.1.0
ruby packaging/release.rb prepare linux "$version" dist build/publish "$HOME/.ssh/ecmo-release.pub"
ruby packaging/release.rb verify linux "$version" build/publish
```

The [release helper](release.rb) copies only the selected archives, signs each copy and checks the signer. It generates and signs the corresponding Homebrew or Scoop metadata. It verifies the complete set in a temporary directory before renaming it into place. A wrong signer, missing artifact or existing output stops preparation. Nothing is uploaded. Publish only the contents of the output directory, never your build tree or signing material.

Re-download the draft assets into a separate empty directory. Repeat `verify` against that directory with the same reviewed generator and pinned signers. This checks exact filenames and regenerates the manifest from the signed bytes, so a signed manifest from another build also fails. Use the same source revision and Ruby environment for both runs. The build and signing machines must be trusted. The helper cannot confirm that a binary corresponds to a reviewed commit, or that Apple or Microsoft has authenticated it.

### Inspect individual files

From a trusted checkout, after platform signing and final packaging, check the exact reviewed source tag and copy only reviewed artifacts to a clean private staging directory. The helper uses OpenSSH to sign stdin and writes a new adjacent signature. It refuses to overwrite existing signatures.

```sh
set -eu
version=0.1.0
file=dist/ecmo-libui-linux-x86_64.tar.gz
ruby packaging/signature.rb sign "$version" "$file" "$HOME/.ssh/ecmo-release.pub"
ruby packaging/signature.rb verify "$version" "$file" "$HOME/.ssh/ecmo-release-signers"
```

Use an agent-loaded key with its public file, or pass the protected private key path instead. Verify all binaries before generating metadata. Sign and verify the final metadata too. Re-download from a draft and verify again before making a release public. See [OpenSSH signing and allowed signers](https://man.openbsd.org/OpenBSD-current/man1/ssh-keygen.1).
