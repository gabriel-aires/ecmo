# Desktop delivery

Run commands from `desktop/`. The Linux bundle is a local evaluation build. There is no public tap, bucket, signed release or supported Windows or macOS build yet.

## Run the review checks

Use Ruby 4.0.9 and Bundler 4.0.20 with Git, GTK 3, Xvfb, xauth, tar, zip and unzip. Native gems need a C toolchain with OpenSSL and libffi headers. Quality dependencies live in their own lockfile and stay out of the end-user bundle.

```sh
export BUNDLE_GEMFILE="$PWD/packaging/quality.gemfile"
export BUNDLE_PATH="$PWD/build/quality"
BUNDLE_FROZEN=true bundle install
bundle exec rubocop --no-parallel
xvfb-run -a bundle exec ruby test/suite.rb
bundle exec reek engine ui packaging/*.rb
```

SimpleCov reports line and branch coverage in `build/coverage/index.html`. The suite requires 94% lines and 80% branches for the engine, UI and manifest generator. The entry script, packaging operations, subprocess internals and example executions need separate integration checks. Run the suite on an isolated display. It creates and closes a native window. Running individual tests directly is useful for faster feedback.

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

Run the extracted launcher on a machine without a development Ruby installation. Check Git is available at /usr/bin or /bin and that GTK 3 and a compatible glibc are installed. Use the main guide's disposable SSH exercise. Check that a moved installation, a symlink to the launcher and paths containing spaces all work. The headless check exercises Git, starter files and SQLite. It does not connect to SSH or launch GTK.

## Generate release metadata

Follow the [release signing guide](signing.md) to authenticate archives before inspection and sign the resulting manifests. The signature binds the selected version and filename.

These examples use a placeholder version. The generator reads the actual archives, checks for expected entries and calculates SHA-256. It does not upload anything, authenticate a publisher or verify a platform signature. Use a clean release folder. Review, sign and verify the release artifacts separately before publishing.

```sh
ruby packaging/distribution.rb brew 0.1.0 dist --local > build/ecmo-desktop.rb
ruby packaging/distribution.rb brew 0.1.0 dist
```

For a private local exercise, put the first output into `Casks/ecmo-desktop.rb` in a test tap. Install that tap's cask with `brew install --cask --require-sha owner/test/ecmo-desktop`, run `ecmo-desktop --check`, then uninstall it. A local file URL only works on the producing machine. For release use the second output after verifying the assets at the matching GitHub release tag `desktop-v0.1.0`. See the [Homebrew Cask Cookbook](https://docs.brew.sh/Cask-Cookbook) and [tap maintenance guide](https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap).

| Generator | Required artifacts | Status |
| --- | --- | --- |
| `brew` | ecmo-libui-linux-x86_64.tar.gz | Installed and removed in a local Linux test tap |
| `brew-mac` | Linux archive plus ecmo-desktop-macos-universal.zip with ECMO Desktop.app | Manifest fixture only. Require a signed and notarized app and Intel and Apple Silicon validation. |
| `scoop` | ecmo-desktop-windows-x86_64.zip containing ecmo-desktop/ecmo-desktop.exe | Manifest fixture only. Require a signed native launcher and Windows validation. |

Use the same version and directory arguments for the other generators. Scoop metadata belongs in `bucket/ecmo-desktop.json` in a [Scoop bucket](https://github.com/ScoopInstaller/Scoop/wiki/Buckets). Review the [manifest format](https://github.com/ScoopInstaller/Scoop/wiki/App-Manifests) before publishing. Never ship test fixtures. Exercise install, upgrade, uninstall and retained user data on each platform. The current Linux shell launcher, fixed Git search path and POSIX permissions need native equivalents, especially Windows ACL checks. Valid metadata cannot establish runtime compatibility.
