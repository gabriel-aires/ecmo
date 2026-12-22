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

## Five-tab walkthrough

The screenshots in the guide come from a single run of the Linux package at `aa56630` with a disposable Ubuntu 24.04 guest. The non-root account previewed two creates, applied a directory and a template and found no work on a second preview. Reopening the repository retained trust without restoring permission to apply the old plan.

The GTK walkthrough used a 980 × 680 window, then resized it to 1280 × 866. It exercised the JSON, role ordering, edit and source views. Clearing Activity on repository close previously triggered a GTK accessibility warning about an invalid row. The walkthrough finished without that warning after outgoing cells were cleared before deletion.

The native test checks clearing the capacity meters on host change, selection of redacted resource details, ordered roles, invalid input, long decimal values and recovery guidance. Plain Ruby tests cover long source lines, UTF-8, token limits, migration of old history and a failed final database write.

One exit-status test hit its one-second fixture deadline under load. The test previously counted the time to start Ruby as part of the pipe exchange. It now waits for the test child to signal readiness. The production deadlines are unchanged. A verbose run under storage pressure took 70 seconds, including about 15 seconds for the 102 separate SQLite records in the retention test. Avoid comparing these workstation timings with SSH latency.

## Release rehearsal

At `23202f2`, the Linux x86-64 archive passed its checksum and a disposable-key signing and verification rehearsal. The [recovery lab](../test/ssh_recovery.rb) ran on another fresh Ubuntu guest with the bundled Ruby and gems. The original destination survived interrupted SCP. After restart the missing file converged and both stale-plan repair rounds passed. Two private 0700 scratch directories remained under the deployment account until guest disposal. See the [cleanup procedure](recovery.md).

The [native workflow at 87c0308](https://github.com/gabriel-aires/ecmo/actions/runs/50650384990) exercises Ubuntu x86-64, macOS on Intel and Apple Silicon, and Windows x64. It extracts archives into paths with spaces and starts the worker without contacting a server. It also checks that Windows rejects a shared approval directory. Only the Linux desktop has completed the two-host SSH journey.

**Lesson from relocation.** A successful start left a failure hidden on both Macs. Launching the child through Ruby's configured path loaded an incompatible Ruby library. The [client](../engine/client.rb) now selects the adjacent interpreter in a package. Keep the worker round trip in `--check` even when all libraries load in the parent.

Using a disposable key, the Linux rehearsal rejected an unsigned archive, signed the actual tarball, generated and signed its Homebrew cask, then verified both. The extracted launcher passed `--check` with invalid inherited Ruby and LibUI settings. [Negative tests](../test/signature_test.rb) cover a different key, identity, version, filename and modified content. No production key was used.

## Quality checks

The [review commands](../packaging/README.md) passed **78 tests and 663 assertions** with no skips on Zorin. SimpleCov reported 1,567 of 1,626 executable lines (96.37%) and 483 of 563 branches (85.79%) across the engine, UI, signature helper and manifest generator. Child process execution does not automatically contribute to these counters. Keep the live SSH check.

RuboCop 1.93.0 inspected 66 files with zero offenses. The native window test checks the number of trust reads per render, revocation between rendering and dispatch, external edits during typing and restoring a saved draft. The [workspace tests](../test/workspace_test.rb) cover reapproval and failed Apply. The [repository tests](../test/repository_test.rb) cover Git batch framing and adding a draft at the file limit.

Reek reports **291 advisories** (55 engine, 215 UI, 21 packaging), up from 255 before the layout changes. The UI has 75 instance-variable assumptions and 57 statement-count findings. Many refer to controls Glimmer creates during build and updates during a later render. Keep native lifecycle tests for those calls. The parameter editor now owns mode selection, conflict handling and draft presentation. Review those responsibilities before adding another editing mode. No Reek rules were disabled.

Keep the ordered build steps visible in each platform builder. The shared work already lives in [Stage](../packaging/stage.rb). The main maintenance pressure is now in [Store](../engine/store.rb), which combines database access with filesystem checks. If the storage rules grow, extract those checks as one unit with the corresponding permission tests. The existing checks intentionally consult the same file metadata several times.

## Earlier Reek review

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

Before distribution, review bundled libraries and their license obligations, enroll a publisher key independently, complete platform signing and run the [clean desktop checks](../packaging/native.md#acceptance-on-every-platform) including upgrades and uninstall. See the [security review](security-review.md) for verified disconnects, interrupted cleanup, concurrent changes and pending endurance work. Obtain independent review of local Ruby trust, SSH handling and history redaction. There is no unattended repair, hardened Ruby sandbox or rollback guarantee. No test here establishes production readiness or commercial demand.
