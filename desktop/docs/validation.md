# Desktop evaluation record

## Release candidate exercises

The application and packaging revision `385c348` passed [native CI](https://github.com/gabriel-aires/ecmo/actions/runs/50947340591) on Ubuntu, Windows x64 and macOS on Intel and Apple Silicon. The local Zorin 18.2 run passed 96 tests with 869 assertions and zero skips. SimpleCov measured 1,708/1,782 lines (95.84%) and 519/609 branches (85.22%). RuboCop passed all 77 files including the later restart lab. Reek reported 251 advisories (48 engine, 176 UI, 27 packaging). The nine additional findings since the preceding review cover release automation and SSH/worker limits. The previous counts below are historical.

| Exercise | Observed result |
| --- | --- |
| [Release preparation](../packaging/signing.md) and [Linux installer](../test/linux_install.sh) | Signed the same real archive under two test versions using a temporary key. Upgrade and launch passed in a disposable home with spaces. Wrong version, tampering, a signed failing runtime and downgrade all stopped. Old launcher and state survived failed checks. |
| Linux Homebrew | An isolated local test tap installed 0.2.0, upgraded to 0.2.1, passed both launcher checks and uninstalled. These were local file URLs and test labels on the same build. No public channel was used. |
| [Two-host journey](../test/ssh_journey.rb) | The rebuilt package refused unknown, mismatched and revoked keys. A Git change blocked Apply. A fresh review converged each host to its own files and modes. Independent SSH checks confirmed both. |
| [Extended recovery](../test/ssh_recovery.rb) | Before the deadline fix, the bundled runtime with the updated engine completed 40 repairs in 303 seconds after a lost reply and interrupted SCP. All stale plans stopped. Every tenth round reopened the workspace. History ended at 100 rows. Two private scratch directories remained until guest disposal. |
| [Volume pressure](../test/storage_pressure.rb) | A dedicated 2 MiB tmpfs in Ubuntu returned ENOSPC. No Apply reached the recording client. After freeing space the database passed integrity checks and a fresh preview allowed one Apply. |
| [Stalled preview](../test/ssh_stall.rb) | A 135-second guard delayed the initial timeout to 136.2 seconds. After changing cleanup, a 180-second guard returned a failure after 120.7 seconds with a private scratch path. Fresh inspection worked and Apply stayed disabled. |
| [Forced restart](../test/workstation_restart.rb) | Stopped a disposable LXD workstation during simulated dispatch and started it again. One unconfirmed event, retained trust, no replay and a clean SQLite integrity check. |

The evaluated Linux archive had SHA-256 `250ce7a58f4ff089bc2806edaec8fac37bad20018d60480131e5aa6572ad351b`. This identifies one local build. It carries no public publisher endorsement. Read the [release decision](security-review.md) before distributing anything.

## Earlier walkthrough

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

## Quality checks at cfae6ba

The [review commands](../packaging/README.md) passed **87 tests and 816 assertions** with no skips on Zorin. SimpleCov reported 1,615 of 1,677 executable lines (96.30%) and 490 of 570 branches (85.96%) across the engine, UI, signature helper and manifest generator. Child process execution does not automatically contribute to these counters. Keep the live SSH check.

RuboCop 1.93.0 inspected 71 files with zero offenses. The native window test checks the number of trust reads per render, revocation between rendering and dispatch, external edits during typing and restoring a saved draft. The [workspace tests](../test/workspace_test.rb) cover reapproval. The [recovery tests](../test/apply_recovery_test.rb) check failed Apply and uncertain outcomes. The [repository tests](../test/repository_test.rb) cover Git batch framing and adding a draft at the file limit.

## Reek review after the five-tab layout

Between `220a253` and `cfae6ba`, Reek 6.6.0 went from **291 to 242 advisories**. Run `bundle exec reek engine ui packaging/*.rb` from the desktop review environment. Neither detector settings nor scan scope changed. The tests and coverage above refer to the same final code.

| Area | Before | After | What to review |
| --- | ---: | ---: | --- |
| Engine | 55 | 45 | [Storage checks](../engine/private_storage.rb), [portable paths](../engine/git.rb) and [preview evidence](../engine/change_set.rb) |
| UI | 215 | 176 | [Run outcomes](../ui/activity.rb), [role edits](../ui/role_order.rb), [source wrapping](../ui/source_listing.rb) and [native buttons](../ui/compact_button.rb) |
| Packaging | 21 | 21 | Keep build order visible in each builder and common work in [Stage](../packaging/stage.rb). |

### How to judge the remaining findings

| Advisories | Review decision |
| --- | --- |
| 91 statement counts | Keep related widget declarations, schema definitions and ordered safety checks together. Review the editor's update path before adding another mode. |
| 72 instance variable assumptions | 70 concern view state set during construction, rendering or selection. Exercise that lifecycle with the real window. Workspace clears its plan on host selection. Itamae initializes backend options. |
| 8 repeated calls, down from 34 | Six set properties on different widgets. One recurses through hashes and arrays. Line wrapping recalculates available width after a possible row change. |
| 24 utility functions or feature envy | Formatting belongs close to its view. Reading several attributes from the same file stat keeps the permission decision together. |
| 20 control parameters, Boolean defaults, nil checks or repeated conditions | Preserve explicit widget states and independent busy guards. A false trust value must never trigger a second lookup. |
| 19 size, parameter or data grouping findings | Keep path and host explicit in history queries. Revisit Workspace if it needs to manage concurrent operations. |
| 8 other findings | Two private bang methods implement Specinfra callbacks. Four rescue variables follow RuboCop naming. Two nested loops stage Linux libraries and check macOS dependencies. |

### Regression checks worth keeping

- A first draft beside a committed `Node.json` used to create a second file on Linux. The next checkout review would reject the pair. [RepositoryTest](../test/repository_test.rb) now checks the failure occurs before writing and that Git stays clean.
- A file occupying the state directory now produces an actionable error. [StoreTest](../test/store_test.rb) verifies that it survives unchanged and that linked directories cannot redirect database creation.
- [RoleOrderTest](../test/role_order_test.rb) checks all six permutations of three roles. [WindowTest](../test/window_test.rb) covers invalid drafts, precise decimals, external edits and trust labels. [SourceListingTest](../test/source_listing_test.rb) reconstructs Unicode JSON at five widths.
- Repeat trust checks after slow operations. [ConvergeTest](../test/converge_test.rb) revokes approval during a dry run and verifies that execution stops.

The Linux package at `c5110da` passed the GTK walkthrough against a fresh Ubuntu guest. Preview after Apply found no changes. In a separate guest, [the recovery lab](../test/ssh_recovery.rb) ran with the packaged Ruby runtime. An interrupted transfer left the original file intact, a partial write recovered after restart and two drift repairs converged. The two disconnects left two mode 0700 scratch directories owned by the deployment account. On a persistent host, inspect the exact path from the failure message before cleanup. The lab disposed of the guest.

After the Git changes at `cfae6ba`, the rebuilt Linux x86-64 package passed its self-check and SHA-256 check. A fresh pair of Ubuntu guests passed [the two-host journey](../test/ssh_journey.rb). The client refused unknown, mismatched and revoked host keys, then accepted the verified key. Changing HEAD invalidated Apply. Independent SSH checks confirmed the expected contents and modes for both hosts. These checks use disposable accounts and do not certify a release signature.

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
