# Build and test native evaluation packages

Use a fresh checkout for each build. Run commands from `desktop/` with Ruby 4.0.9 and Bundler 4.0.20. Build on the target OS and CPU. The [hosted workflow](../../.github/workflows/desktop.yml) shows the pinned runner setup and commands. Its jobs have read-only repository access and never receive publisher keys.

## Prepare the runtime

Use Bash, including Git Bash on Windows. Install Git, curl, tar and a native build toolchain. Use RubyInstaller x64 UCRT with Devkit on Windows. Use the Xcode command-line tools on macOS.

```sh
export BUNDLE_GEMFILE="$PWD/packaging/libui.gemfile"
export BUNDLE_PATH="$PWD/build/runtime"
export BUNDLE_FROZEN=true
bundle install
sh packaging/runtime.sh
bundle exec ruby packaging/native_check.rb
bundle exec ruby start.rb --check
```

Use a complete Git checkout. [ApplicationFiles](application_files.rb) checks for edits to packaged application files and copies paths listed by Git. An untracked recipe or ignored `.env` stays out of the build. Tracked secrets would still ship. Inspect the tracked tree, use a trusted clean builder and check the final archive before signing. Never commit credentials.

The build copies the locked runtime gems, Ruby standard library, license notices, recipes and client. It does not include your approval database or private IaC checkout. Keep the source tree clean. Inspect staged files and third-party license obligations before distributing anything.

## Linux x86-64

Follow the [Linux instructions](README.md#package-linux-x86-64). The packaged launcher uses `/usr/bin/git`. Keep GTK 3 installed. Check that `ldd ecmo-libui/runtime/bin/ruby` shows no missing libraries. If libruby is shared, its path should be inside the extracted directory.

## macOS

Build separately on Apple Silicon and Intel. The version in this example is for testing.

```sh
bundle exec ruby packaging/macos.rb 0.0.0
dest=$(mktemp -d)
ditto -x -k dist/ecmo-desktop-macos-*.zip "$dest"
"$dest/ECMO Desktop.app/Contents/MacOS/ecmo" --check
```

The builder rewrites non-system load paths to reference bundled libraries. The ad hoc signatures after rewriting allow local testing. They do not establish publisher identity. Test the app from Finder on a clean Mac without Homebrew or development Ruby. Check that Git is installed and the agent is available from the graphical session.

Before distribution, follow Apple's [guidance on nonstandard bundle layouts](https://developer.apple.com/documentation/xcode/embedding-nonstandard-code-structures-in-a-bundle). Review embedded executables and licensing, sign nested code and the outer application with Developer ID, notarize, staple and validate Gatekeeper on a freshly downloaded copy. Recreate the ZIP after stapling and only then sign the final archive.

## Windows x64

Install Git for Windows at `C:\Program Files\Git`. Building the launcher requires the .NET Framework x64 compiler. The local storage check requires Windows PowerShell 5.1 and a policy allowing the reviewed script. Do not disable execution policy to make a build pass.

Use a trusted RubyInstaller environment. If Devkit lives outside the Ruby installation, set `RI_DEVKIT` to its absolute Windows path ending in `msys64` before building. Review the printed DLL locations. Stop and investigate an unexpected path instead of widening the allowed directories.

```sh
bundle exec ruby packaging/windows.rb
```

In a new PowerShell session at the same directory, set a temporary extraction parent and run the ZIP check.

```powershell
$env:RUNNER_TEMP = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
./packaging/windows_check.ps1
```

The test modifies the process environment and extracts into a new folder. Close this shell afterwards. Run `ecmo-desktop.exe` from Explorer in a standard user session without RubyInstaller, Devkit or development PATH entries. Confirm the window opens and that your SSH agent works. The default approval directory is `%LOCALAPPDATA%\ECMO`. Use a private local NTFS folder and avoid shared, redirected or linked directories.

Before distribution, review native dependencies, sign the launcher and scripts with the publisher's certificates and verify the results with [SignTool](https://learn.microsoft.com/en-us/windows/win32/seccrypto/using-signtool-to-verify-a-file-signature) and PowerShell. Repeat the extraction checks before [signing the ZIP](signing.md).

## Acceptance on every platform

1. Start from a fresh standard user account. Verify the archive against an independently pinned publisher key before extraction.
2. Run `--check` in a path with spaces. It uses a temporary store and repository and sends an invalid action to the packaged worker to exercise its JSON channel without contacting a host.
3. Launch graphically. Run the [two-host exercise](../README.md) using a disposable clone and accounts. Confirm host key refusal, draft recovery, preview, apply, repeat preview and trust revocation.
4. Install through the intended package manager, upgrade, remove and reinstall. Check the retained data directory and reapproval behavior. Uninstall must never remove the operator's Git checkout.
5. Record OS, CPU, artifact hash and any failure. Headless startup alone cannot establish GUI, SSH or upgrade compatibility.
