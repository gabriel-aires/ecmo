# ECMO Desktop

Manage Ubuntu, OpenBSD and FreeBSD hosts one at a time from a native Ruby and Glimmer LibUI workstation app. Review a Git commit, inspect a machine over SSH, preview an Itamae recipe and apply it. There is no web service, remote agent or scheduled job. Nothing runs while the app is closed.

**Evaluation builds.** We tested the Linux desktop on Zorin x86-64 with GTK 3 against disposable Ubuntu and BSD servers. Use dedicated unprivileged accounts. The [native build guide](packaging/native.md) also covers macOS on Apple Silicon and Intel and Windows x64. Those packages still need interactive testing. There is no signed public release yet.

## Which machines can I manage?

| Managed server | What Inspect measures | Starter recipes |
| --- | --- | --- |
| Ubuntu 24.04 | Memory minus MemAvailable, systemd state | Directory, identity template, staging |
| OpenBSD 8.0 | Managed pages minus free pages, including cache | Same, using native BSD file checks |
| FreeBSD 15.2-RELEASE | VM pages minus free pages, including cache | Same, using native BSD file checks |

Each snapshot also includes OS, uptime, CPU count and root disk use. A high BSD
memory bar alone does not establish memory pressure. The system state row is
blank on BSD because it reports systemd status.

Use an SSH account with a writable home, a POSIX-compatible shell, SCP and
the usual base commands in PATH. For example, choose `/bin/sh` for the
deployment account on FreeBSD. Keep the workstation and host roles separate.
The BSD systems are SSH destinations. No desktop, Ruby or agent installation is
needed on them. We exercise amd64 guests. Custom Itamae resources, especially
packages, services and commands, need review on each OS. ECMO never adds sudo.

**Existing repository?** Compare [roles/helpers.rb](recipes/starter/roles/helpers.rb)
with your copy before adding BSD hosts. Merge the portable checks, commit,
reload and review. ECMO leaves existing repositories alone.

## Workstation prerequisites

Install Git at `/usr/bin/git` on Linux or macOS, or `C:\Program Files\Git\cmd\git.exe` on Windows. Windows also needs Windows PowerShell 5.1 with permission to run the private storage check. Keep your system execution policy in place.

![Host inventory and connection snapshot](screenshots/libui.png)

[Review slides (PDF)](output/pdf/ecmo-desktop-review.pdf) · [Code map and diagrams](docs/code-map.md) · [Architecture decisions](docs/adr/README.md) · [Test record](docs/validation.md) · [Build and distribution](packaging/README.md)

## Install or upgrade on Linux

For a signed Linux x86-64 build, use a trusted copy of [the installer](packaging/install-linux.sh) from this checkout. It requires Bash, GNU coreutils, tar, flock, OpenSSH, Git and GTK 3. No system Ruby or administrator account is needed. There is no production release key yet. The version below illustrates the process.

1. [Verify the release key](packaging/signing.md#operator) independently. Save the allowed-signers line in `~/.ssh/ecmo-release-signers` with mode 0600. Never use a key supplied only with the download.
2. Download `ecmo-libui-linux-x86_64.tar.gz` and its `.sig` into the same folder. Close ECMO. From `desktop/`, supply the version you expect.

   ```sh
   bash packaging/install-linux.sh 0.1.0 "$HOME/Downloads"
   "$HOME/.local/bin/ecmo-desktop" --check
   ```

3. Launch `~/.local/bin/ecmo-desktop`. To upgrade, repeat with a newer version. The installer checks the signature before extraction and runs the new copy's self-check before switching the launcher. Older copies stay under `~/.local/opt/ecmo-desktop/`. A failed check leaves the current launcher in place. The installer refuses to replace unrelated files or follow linked installation directories.

To uninstall, close the app, confirm the launcher points into that folder with `readlink ~/.local/bin/ecmo-desktop`, then remove that link and the version folders with your file manager. Your checkout, SSH profile and local state in `~/.local/share/ecmo` remain. That state includes trust decisions. Revoke trust before uninstalling if you plan to reuse the state without prior approvals.

## First session

1. Configure a direct SSH alias in a trusted `~/.ssh/config`. Specify a non-root user with a writable home and a public key. Load an encrypted private key into your local agent beforehand. ECMO does not enable agent forwarding, password prompts, proxy commands or automatic sudo.

   ```sshconfig
   Host cedar
       HostName 192.0.2.44
       User deploy
       IdentityFile ~/.ssh/id_ed25519
       IdentitiesOnly yes
   ```

2. Confirm the host fingerprint independently through your VPS console before accepting it with `ssh cedar`. Unknown and changed keys stop the connection. Set `ECMO_SSH_CONFIG` to use another trusted profile. The sidebar lists literal aliases from the main file. Use **Host → Pin or unpin alias** for favorites.
3. On Linux run `./build/ecmo-libui/ecmo cedar` after a build. To try your own Linux archive, use the commands below in a fresh directory. The checksum only detects corruption. For downloads, [verify the publisher signature](packaging/signing.md) before extraction. On macOS open **ECMO Desktop.app** and on Windows open **ecmo-desktop.exe**, then select the alias in the sidebar.

   ```sh
   sha256sum -c ecmo-libui-linux-x86_64.tar.gz.sha256
   tar -xzf ecmo-libui-linux-x86_64.tar.gz
   ./ecmo-libui/ecmo cedar
   ```

4. **Inspect** reads the destination, OS, system state, uptime, CPUs, RAM and root disk over SSH. The **Recipe** tab shows the destination. Choose **Target details** for the full SSH fingerprint, entry point and Git revision. You can inspect without opening a repository.
5. Type `cedar,birch` in the alias field and select **New repo** with an empty folder. ECMO makes an unsigned local initial commit with no remote. Alternatively, clone your private infrastructure repository using Git and **Open** its root. Once a repository is open, use the **Repository** menu to open or initialize another one. Select one host in the sidebar. **Host → Add to repository** creates files for a new alias without committing.
6. In **Source**, review the entire committed tree, especially included roles, helpers and templates. **Trust this commit** allows local Ruby execution for all its hosts. Trust each new revision once. **Repository → Revoke trust** removes that decision. ECMO does not check Git signatures or pull updates.
7. Choose **Inspect**, open **Recipe**, select the entry point and choose **Preview**. Check the target and proposed resources. **Apply** becomes available only for a nonempty plan. Verify the result and preview again. After a timeout or unexpected result, inspect the actual host before retrying. A failed run may have made partial changes.

**System** shows a snapshot taken when the connection opened, before recipe work. Choose **Inspect** to refresh. Doing so clears a pending plan.

**Source** numbers the lines in the committed file. A bent arrow marks a continuation. Clear **Wrap long lines** for a wider view. Choose **Plain text** to copy source or read a file that exceeds the highlighting limits. **Highlight** switches back. The approval controls appear only for an untrusted revision.

![Reviewing committed Ruby with Rouge](screenshots/source.png)

**Recipe** lists the effects reported by Itamae. Select a row and choose **Change details** for the path and available details. In this example the starter proposes a private directory and a file. The mode values come from the resource attributes. A dash means ECMO has no displayable path. A generic change means the events give too little information for a more specific label. Check Source for commands, templates and notifications.

![Two proposed changes with paths and permissions](screenshots/recipe.png)

## Configure a host

```text
hosts/
  cedar/
    node.json       # host values, shared role order and task settings
    default.rb      # compose roles
    backups.rb      # run just one shared role
    staging.rb      # independent task
  birch/            # same layout, independent values
roles/
  backups/default.rb
  identity/default.rb
  identity/templates/identity.erb
  helpers.rb
```

Open **Parameters** to read the selected host’s highlighted `node.json`. The heading identifies committed values or unsaved edits. If a local file differs, check your Git diff before continuing. The app never loads an existing checkout draft in place of the reviewed commit.

- **Edit JSON** opens the native text editor for typing, selection and copying. **View JSON** shows the current draft with line numbers and syntax colors. Switching views leaves the draft intact. For files beyond the highlighting limits, use the text editor or **Plain text**.
- **Manage roles** reveals the ordered list and its controls. Choose a role and use **Add role**, **Remove**, **Earlier** or **Later**. The buttons edit the same JSON as the text editor. They reformat the draft and leave custom settings in place. Each recipe decides how to use the role list. In the starter, `default.rb` runs it in order. Selecting `backups.rb` runs that role independently.

While editing, use **Format JSON** for indentation. If the role controls become unavailable, check the validation message and fix the text. **Reset to commit** discards unsaved edits in the window. It leaves files on disk alone.

For example, this version of Birch only manages an identity file by default. The backup role remains available on demand. Staging uses a different directory and allows group access.

```json
{
  "host": "birch",
  "roles": ["identity"],
  "settings": {
    "identity": {"name": "ecmo-host.txt", "mode": "0600", "label": "Edge"},
    "backups": {"name": "ecmo-backups", "mode": "0700"}
  },
  "tasks": {
    "staging": {"name": "ecmo-imports", "mode": "0750"}
  }
}
```

**Save local draft** writes only this host's node.json. Once saved, use Git or your editor to revise a draft. ECMO refuses to overwrite local changes and blocks execution for a modified host parameter file. Save before closing the window. Other uncommitted files are ignored during execution.

```sh
git diff -- hosts/birch/node.json
git add -- hosts/birch/node.json
git commit -m "Set Birch identity and import directory" -- hosts/birch/node.json
```

**Reload**, review the new commit, then inspect and preview. In the starter, `host` is display data. The folder name selects the SSH alias. Each role name must appear once at most and match an existing `roles/<name>/default.rb`. Use `[]` for no default roles. A host may also consist entirely of independent Ruby files. Only immediate `.rb` files under a host are selectable. Helpers can live in subdirectories. Role, task and custom keys are passed through Itamae's node object. The app validates JSON and role references. Each recipe is responsible for its own input checks.

![Highlighted JSON in the Parameters tab](screenshots/parameters.png)

[Manage roles](screenshots/roles.png) · [Edit JSON](screenshots/edit.png)

**Starter effects** are limited to the SSH user's home. The backup example prepares a directory, without taking a backup. Identity replaces the entire named text file. Staging creates a directory only when selected. Names, labels and modes are constrained by the examples. [Read their rules](recipes/starter/README.md). Removing a role or renaming a path leaves previously managed resources in place.

## Bring your own roles

Copy reviewed source into `roles/<name>/`, commit it with any new settings and add the role name to the desired host lists. For an independent action, add a file such as `hosts/cedar/report.rb` that reads `node.fetch('tasks').fetch('report')`. Start with [staging.rb](recipes/host/staging.rb) or the [identity template role](recipes/starter/roles/identity/default.rb). Validate values before use. Prefer Itamae resources to interpolating inputs into commands. Use the same workflow for personal, community and purchased code. No account, license service or privileged recipe class is involved.

Keep a dedicated complete clone with a regular .git directory. Use simple filenames, UTF-8 text, up to 512 files and 2 MiB of committed content. Symlinks, submodules, binary files and most hidden names are rejected. Keep secrets out of this repository, even if private.

Use the same spelling and case for every path component. ECMO rejects ambiguous directory names, trailing periods and Windows device names on all platforms. Keep `node.json` line endings identical to the commit. Use `*.json text eol=lf` in your Git attributes when sharing checkouts across operating systems.

## Trust and recovery

Select an **Activity** row to see its message. If the same result already appears in the status bar, ECMO shows it there once. Failed runs also show recovery guidance. The duration covers dispatch through receipt by the desktop. **Recorded** identifies older history without a stored outcome. A dash means no duration was recorded. The last Preview below found no remaining work, so Apply is disabled.

![Activity after applying and previewing again](screenshots/activity.png)

**Apply unconfirmed** means the workstation has no final result. Check active jobs and actual application state before retrying. ECMO never replays the request. See [Recover an interrupted run](docs/recovery.md) and the [security review](docs/security-review.md).

- **Preview runs executable code on your workstation.** Ruby, templates and remote guards can have side effects. Only use code you would run directly. The separate worker isolates dependencies and output. It has your workstation privileges. Use trusted SSH accounts and workstations.
- The worker reads committed Git blobs into a private temporary tree. Apply rechecks the approved snapshot, destination and SSH key, then repeats the dry run and compares Itamae events. It checks approval and parameters again and uses a fresh copy for execution. If the plan differs, inspect and preview again. These checks cannot make arbitrary code deterministic or eliminate concurrent filesystem changes. There is no automatic rollback.
- The worker creates temporary remote scratch space beneath a private directory and attempts cleanup on exit. After interruption, verify ownership and that no jobs are active before removing leftover scratch directories.
- **Activity** shows up to 100 outcomes per repository and host. Sequel stores history, pins, workspace and commit approvals in `desktop.sqlite3`. Plans, credentials, source and raw recipe logs are excluded. A fresh data directory requires fresh approvals.
- **Private storage** defaults to `~/.local/share/ecmo` on Linux and macOS and `%LOCALAPPDATA%\ECMO` on Windows. Override it with `ECMO_DATA_DIR` only in a trusted local directory. On Unix use your own directory (0700) and files (0600). On Windows keep access restricted to your user, SYSTEM and Administrators. If the storage check fails, investigate ownership, permissions and links before trusting any existing approval.
- Keep the database and its SQLite recovery files private (0600) and free of links. If ECMO refuses them, close every instance and inspect ownership and backups. If you cannot establish their integrity, use a new private directory and review each checkout again. Changing permissions alone cannot restore trust.

## Build and test

Follow the [packaging guide](packaging/README.md) for the locked development environment, native tests and Linux bundle. Run `./build/ecmo-libui/ecmo --check` for a local runtime check.

For the optional SSH journey use **two disposable Ubuntu accounts with empty home directories apart from SSH setup**. This creates files and changes permissions. Set `ECMO_DISPOSABLE_LAB=yes` and run `bundle exec ruby test/ssh_journey.rb birch cedar` with your test aliases and the quality Gemfile. It exercises custom code, stale commit refusal, different per-host settings, a standalone task and convergence.

## Review in six parts

The draft PRs form a stack. Review the changes relative to each PR's stated base. Start with the oldest. If you squash or rebase, update each dependent branch to avoid reviewing the same changes twice.

1. [Desktop decisions](https://github.com/gabriel-aires/ecmo/pull/1) explain the security and usability tradeoffs.
2. [Infrastructure layout](https://github.com/gabriel-aires/ecmo/pull/2) shows generated examples and Git snapshot checks.
3. [Execution engine](https://github.com/gabriel-aires/ecmo/pull/3) follows the SSH identity and preview.
4. [Native window](https://github.com/gabriel-aires/ecmo/pull/4) covers the operator experience.
5. [Delivery](https://github.com/gabriel-aires/ecmo/pull/5) covers packaging and test thresholds.
6. [Code map](docs/code-map.md) ties the implementation to the design decisions.
