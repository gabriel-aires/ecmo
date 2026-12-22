# Desktop delivery

Run commands from `desktop/`. Use the [native build guide](native.md) for Linux, macOS and Windows and the [signing procedure](signing.md) before distributing a package. These are evaluation builds. There is no public tap, bucket or signed release.

## Run the review checks

Use Ruby 4.0.9 and Bundler 4.0.20 with Git, OpenSSH supporting `ssh-keygen -Y`, GTK 3, Xvfb, xauth, tar, zip and unzip. Native gems need a C toolchain with OpenSSL and libffi headers. Quality dependencies live in their own lockfile and stay out of the end-user bundle.

```sh
export BUNDLE_GEMFILE="$PWD/packaging/quality.gemfile"
export BUNDLE_PATH="$PWD/build/quality"
BUNDLE_FROZEN=true bundle install
bundle exec rubocop --no-parallel
xvfb-run -a bundle exec ruby test/suite.rb
bundle exec reek engine ui packaging/*.rb
```

SimpleCov reports line and branch coverage in `build/coverage/index.html`. The suite requires 94% lines and 80% branches for the engine, UI, signature helper, manifest generator, release preparation and tracked application staging. The entry script, packaging operations, subprocess internals and example executions need separate integration checks. Run the suite on an isolated display. It creates and closes a native window. Running individual tests directly is useful for faster feedback.

RuboCop checks Ruby and Gemfiles, excluding generated files. The configuration preserves Glimmer block binding, distinguishes callbacks from predicates and lets tests express a complete scenario. Reek is advisory and returns a nonzero exit when it finds design concerns. Review findings, especially changes in control flow and repeated calls. Avoid making an object for every widget solely to lower a count.

## Package Linux x86-64

Start a fresh shell with the same Ruby and use a separate gem installation for the runtime. Run the packager with binutils and patchelf on PATH. The packager checks the staged runtime before replacing the previous build.

```sh
sh packaging/runtime.sh
export BUNDLE_GEMFILE="$PWD/packaging/libui.gemfile"
export BUNDLE_PATH="$PWD/build/runtime"
BUNDLE_FROZEN=true bundle install
bundle exec ruby packaging/linux.rb
(cd dist && sha256sum -c ecmo-libui-linux-x86_64.tar.gz.sha256)
./build/ecmo-libui/ecmo --check
```

Run `bash test/linux_install.sh` after packaging. It uses a disposable home and test key to exercise the [Linux installer](../README.md#install-or-upgrade-on-linux) with two version labels on the same archive. It also checks damaged downloads, a signed package that fails its self-check, occupied paths and downgrade refusal.

Run the extracted launcher on a machine without a development Ruby installation. Check Git is installed at `/usr/bin/git` and that GTK 3 and a compatible glibc are installed. Use the main guide's disposable SSH exercise. Check that a moved installation, a symlink to the launcher and paths containing spaces all work. The headless check exercises worker messaging, Git, starter files and SQLite. It does not connect to SSH or launch GTK.

## Generate release metadata

Follow the [release signing guide](signing.md) to authenticate archives before inspection and sign the resulting manifests. The signature binds the selected version and filename. For a release, use [prepare and verify](signing.md#prepare-a-matched-set) to keep the archives and manifests together. The individual commands below are useful for diagnosing one artifact.

These examples use a placeholder version. Release mode requires an independent allowed-signers file and checks the adjacent OpenSSH signature before listing each archive and calculating SHA-256. Local mode accepts unsigned inputs and emits only local file URLs. Use a private staging folder without concurrent writers. The generator does not upload anything or verify platform signatures.

```sh
ruby packaging/distribution.rb brew 0.1.0 dist --local > build/ecmo-desktop.rb
export ECMO_RELEASE_SIGNERS="$HOME/.ssh/ecmo-release-signers"
ruby packaging/distribution.rb brew 0.1.0 dist > dist/ecmo-desktop.rb
ruby packaging/signature.rb sign 0.1.0 dist/ecmo-desktop.rb "$HOME/.ssh/ecmo-release.pub"
ruby packaging/signature.rb verify 0.1.0 dist/ecmo-desktop.rb "$ECMO_RELEASE_SIGNERS"
```

For a private local exercise, put the first output into `Casks/ecmo-desktop.rb` in a test tap. Install that tap's cask with `brew install --cask --require-sha owner/test/ecmo-desktop`, run `ecmo-desktop --check`, then uninstall it. A local file URL only works on the producing machine. For release use the second output after verifying the assets at the matching GitHub release tag `desktop-v0.1.0`. See the [Homebrew Cask Cookbook](https://docs.brew.sh/Cask-Cookbook) and [tap maintenance guide](https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap).

| Generator | Required artifacts | Status |
| --- | --- | --- |
| `brew` | ecmo-libui-linux-x86_64.tar.gz | Installed and removed in a local Linux test tap |
| `brew-mac` | Linux archive plus ecmo-desktop-macos-arm64.zip and ecmo-desktop-macos-x86_64.zip | Architecture-specific URLs and digests. Require signed and notarized apps before distribution. |
| `scoop` | ecmo-desktop-windows-x86_64.zip containing ecmo-desktop/ecmo-desktop.exe | Install Git for Windows under Program Files separately. Require a signed launcher and a clean Scoop install test. |

Use the same version and directory arguments for the other generators. Scoop metadata belongs in `bucket/ecmo-desktop.json` in a [Scoop bucket](https://github.com/ScoopInstaller/Scoop/wiki/Buckets). Review the [manifest format](https://github.com/ScoopInstaller/Scoop/wiki/App-Manifests) before publishing. Never ship test fixtures. Exercise install, upgrade, uninstall and retained user data on each platform. Valid metadata cannot establish runtime compatibility.
