# Desktop evaluation record

## What ran

The Zorin Linux workstation ran the packaged CRuby 4.0.9 runtime against two disposable Ubuntu 24.04 LXD instances. Each had a dedicated non-root account. The lab obtained the host keys from the guest console and used an isolated SSH profile. The guests and temporary credentials were disposable. Use [the operator guide](../README.md) and [SSH journey](../test/ssh_journey.rb) to repeat on fresh machines.

| Check | Observed result |
| --- | --- |
| First inspect | Each host returned its own SSH identity and live capacity snapshot. |
| Change the commit after preview | Apply refused the stale revision. Reopening the repository required trust again. |
| Select the custom host task | The directory appeared on Birch. Repeating preview reported no work. |
| Run different role sets | Birch wrote `Edge: birch` with no backup directory. Cedar wrote `Managed host: cedar` and created its backup directory with mode 0700. |
| Run staging on Birch | The import directory had mode 0750. Cedar had no import directory. |
| Earlier manual drift exercise | Changing 0755 to 0750 after preview stopped Apply. A fresh preview and apply restored 0700. A linked staging path failed. |
| Native UI | Under Xvfb, a real GTK window rendered multiple aliases and committed source. The test used a fake inspection client. Unsaved input blocked switching and the saved draft disabled recipe execution. |
| Local distribution | A Linux Homebrew test tap installed the bundle by SHA-256. The linked command passed `--check` and uninstalled. Windows and macOS tests cover manifest structure using fixtures. |

## Quality checks

The [review commands](../packaging/README.md) passed 40 tests and 279 assertions with no skips. SimpleCov reported 909 of 964 executable lines (94.29%) and 249 of 305 branches (81.63%) across engine, UI and the manifest generator. Child process execution does not automatically contribute to these counters. Maintain the live smoke test even with high coverage.

RuboCop 1.93.0 inspected 40 files with zero offenses under the checked-in configuration. Reek 6.6.0 reported **181 advisory warnings** across engine, UI and Ruby packaging scripts. The largest groups were 58 statement-count warnings, 41 instance-variable initialization warnings and 31 repeated-call warnings. The GTK DSL initializes many controls when the window is built. Review lifecycle mistakes separately from harmless repeated widget lookups.

The audit separated the editor, menu and source views, moved event collection out of execution, and removed the alternative worker protocol and toolkit packaging. Remaining priorities include reducing repeated state checks between the editor and workspace, exercising more GUI callbacks through native input and checking the SSH adapter with more failure conditions.

## Release limits

This is a Linux evaluation build. Before a wider release, review third-party licenses and dependencies, sign the release and check the installation on a fresh desktop. Exercise disconnects during a write, interrupted scratch cleanup and a shared checkout edited concurrently. Obtain independent review of local Ruby trust, SSH handling and history redaction. There is no unattended repair, hardened Ruby sandbox or rollback guarantee. No test here establishes production readiness or commercial demand.
