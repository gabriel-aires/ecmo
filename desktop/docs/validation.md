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

The [review commands](../packaging/README.md) passed **48 tests and 368 assertions** with no skips. SimpleCov reported 970 of 1,029 executable lines (94.26%) and 256 of 314 branches (81.52%) across the engine, UI and manifest generator. Child process execution does not automatically contribute to these counters. Keep the live SSH check.

RuboCop 1.93.0 inspected 41 files with zero offenses. The native window test checks the number of trust reads per render, revocation between rendering and dispatch, external edits during typing and restoring a saved draft. The [workspace tests](../test/workspace_test.rb) cover reapproval and failed Apply. The [repository tests](../test/repository_test.rb) cover Git batch framing and adding a draft at the file limit.

## How to read the Reek results

Run `bundle exec reek engine ui packaging/*.rb` in the review environment. Reek 6.6.0 returned **146 advisories** at `d22dab1`, down from 181 at `df17cfc`. The scan includes the new Git reader. No detector settings or exclusions changed.

| Area | Before | After | Main change |
| --- | ---: | ---: | --- |
| Engine | 48 | 34 | Separate preview and apply, isolate Git decoding, share draft limits and move starter selection into Scaffold |
| UI | 121 | 103 | Share one trust read per render, keep editor input separate from disk state and invalidate the plan with its displayed changes |
| Packaging | 12 | 9 | Generate one Linux install stanza for both casks |

Use a warning to ask which behavior could go wrong. For example, the same trust lookup ran several times during a render. Reading it once keeps the toolbar and menu consistent. Repeating it at dispatch is intentional because approval can change between a render and a click.

| Remaining findings | Review decision |
| --- | --- |
| 62 statement counts, up from 58 | Keep native layouts, schema declarations and ordered checks together when the sequence is easier to review in one place. Clearing a plan on reapproval adds a statement and fixes a reproduced failure. |
| 41 instance variable assumptions | 39 concern the window, source view and parameter editor, where Glimmer construction precedes refresh. Itamae initializes backend options. Workspace resets the plan on host selection. Test lifecycle transitions before adding placeholder assignments. |
| 6 repeated calls, down from 31 | Four repeat layout directives on different widgets. One creates two independent tables with the same columns. The last covers recursion through both arrays and hashes. |
| 37 other findings | Keep explicit busy guards and Boolean widget states. LibUI interprets a nil enabled value as a read. Small formatting helpers can stay with their callers. Keep the conventional Ruby rescue variable and the explicit local packaging flag. |

The main design risk still lies in [Workspace](../ui/workspace.rb). A second concurrent operation would change the single pending action assumption. Revisit ownership of the result queue then. For now the [reset rules](code-map.md#2-follow-apply) fit in one place.

## Release limits

This is a Linux evaluation build. Before a wider release, review third-party licenses and dependencies, sign the release and check the installation on a fresh desktop. Exercise disconnects during a write, interrupted scratch cleanup and a shared checkout edited concurrently. Obtain independent review of local Ruby trust, SSH handling and history redaction. There is no unattended repair, hardened Ruby sandbox or rollback guarantee. No test here establishes production readiness or commercial demand.
