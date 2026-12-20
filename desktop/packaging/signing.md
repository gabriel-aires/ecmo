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

From a trusted checkout, after platform signing and final packaging, check the exact reviewed source tag and copy only reviewed artifacts to a clean private staging directory. The helper uses OpenSSH to sign stdin and writes a new adjacent signature. It refuses to overwrite existing signatures.

```sh
set -eu
version=0.1.0
file=dist/ecmo-libui-linux-x86_64.tar.gz
ruby packaging/signature.rb sign "$version" "$file" "$HOME/.ssh/ecmo-release.pub"
ruby packaging/signature.rb verify "$version" "$file" "$HOME/.ssh/ecmo-release-signers"
```

Use an agent-loaded key with its public file, or pass the protected private key path instead. Verify all binaries before generating metadata. Sign and verify the final metadata too. Re-download from a draft and verify again before making a release public. See [OpenSSH signing and allowed signers](https://man.openbsd.org/OpenBSD-current/man1/ssh-keygen.1).
