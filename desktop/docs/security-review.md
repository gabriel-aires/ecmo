# Desktop security review

This is a maintainer review of the code through `87c0308`. Independent review remains a release gate. The supported evaluation scenario is one trusted workstation, a dedicated unprivileged Ubuntu account, a trusted SSH profile and a private checkout whose authors may run code locally. Keep credentials and secrets outside the checkout.

## What changed and how to verify it

| Boundary | Decision | Evidence |
| --- | --- | --- |
| SSH identity | Require known-host verification, a public key and a non-root account. Compare destination and verified fingerprint again for recipes. | [Verifier tests](../test/connection_test.rb), [account policy](../test/engine_test.rb) and the disposable guest exercise below |
| File transfer | Send files and directories directly to Itamae's scratch destination over the verified session. Avoid Specinfra's extra staging path. | [SSH adapter](../engine/ssh_backend.rb) and [callback tests](../test/ssh_backend_test.rb) |
| Transport failure | Require a reported exit status before Specinfra builds its result. Treat a signal or unconfirmed cleanup as an error. | [SSH adapter tests](../test/ssh_backend_test.rb) and [cleanup tests](../test/converge_test.rb) |
| Approval | Check approval before connecting, again before preview and again before applying. Rebuild each snapshot from committed blobs. | [Tests](../test/converge_test.rb) change trust and drafts while the repeated preview finishes. |
| Recipe display | Only show operations, resource types, constrained file paths and selected attributes. Keep raw file contents and command names out of the table and history. | [Nested event and redaction tests](../test/resource_change_test.rb) |
| Lost reply | Persist an unconfirmed entry before Apply. Never replay a request or restore a saved plan. | [Restart and storage failures](../test/apply_recovery_test.rb) |
| Hung subprocess | Bound the pipe exchange and child exit. Discard even valid JSON on unsuccessful exit. | [Real subprocess tests](../test/client_test.rb) |

The adapter depends on private hooks in Specinfra 2.95.2. When upgrading, inspect the installed SSH backend and command result defaults. Repeat the callback tests and a live template deployment. A change in the dependency's upload or command path may bypass an override without producing a syntax error.

## Display and persistence follow-up

For the desktop revision at `23202f2`, an Apply writes its provisional record before dispatch. If the final database update fails, Activity continues to show an unconfirmed row. Treat the row as uncertainty even when you saw the worker return successfully. A completed operation can change the host despite a local write failure. The [recovery tests](../test/apply_recovery_test.rb) check the in-memory and on-disk results.

The Recipe table is a summary. A path can still reveal an application or customer name. Avoid sensitive filenames and review screenshots before sharing. Details stay in memory. History stores the summary message, outcome and elapsed time. Opening an older database adds nullable columns and preserves existing messages.

## Evidence from disposable Ubuntu guests

- Using the rebuilt Linux package, a temporary SSH profile and host keys from the guest console, inspection refused an empty known-hosts file, a different guest's key and an explicitly revoked key. Each test left the fixture intact. The correct key then succeeded. Both guests completed the [normal journey](../test/ssh_journey.rb).
- Two [recovery exercises](recovery.md#practice-on-a-disposable-server) ran for 10 and 30 rounds. Each dropped a real verified connection once after a write, reopened the workspace, left the guarded step alone and completed the missing file. All 40 stale applies were refused. All 40 fresh repairs restored 0700 and converged. Each guest retained one private 0700 scratch directory owned by the deployment user after the disconnect. The second run checked the new cleanup guidance.
- A third guest repeated the lost reply and also closed the SSH transport during SCP staging of a 96 KiB file. The old destination still contained the original text. After restart the new file reached the expected size and the next preview was empty. Two additional stale-plan and repair rounds passed. The guest retained two private 0700 scratch directories until disposal. This checks the tested file resource, without assuming other recipes have atomic writes.
- The [storage tests](../test/apply_recovery_test.rb) use a temporary database with a [SQLite page limit](https://www.sqlite.org/pragma.html#pragma_max_page_count) to force a real full-database error. Apply stayed disabled until a new inspection and preview, the integrity check returned `ok` and trust survived reopening. A separate child process exited abruptly during simulated dispatch. Restart showed one unconfirmed entry and no replay. These tests leave the workstation filesystem and network untouched.
- Bundler Audit 0.9.3 with Ruby Advisory Database revision `f4554ca8` reported no matches for either locked gem set. This check excludes the interpreter, OS packages, native runtime dependencies and application logic.

## What remains exposed

- Approved Ruby runs as the workstation owner even during Preview. It can read accessible files, use available credentials and perform side effects. A worker provides process isolation for state and logs, without a security sandbox. Trust the entire commit, including included roles and templates.
- Trust is sampled at the points above. Revocation cannot stop running Ruby. A second window or another operator can act concurrently. Use one writer per host. A repeated dry run cannot make arbitrary commands atomic or predict every side effect.
- An SSH interruption or local worker termination can leave remote processes and files behind. The deadline covers the direct worker. It does not provide process-tree containment, output quotas or automatic rollback. Follow the [recovery guide](recovery.md).
- History is local, bounded and editable by the workstation owner. It can include aliases, targets, commit identifiers, recipe names and generated scratch paths. Do not use it as independent audit evidence.

## Before 1.0

Have a separate reviewer trace a real Apply from [the diagram](code-map.md#2-follow-apply). Review the trusted workstation assumptions, private file checks, untrusted host output, concurrent edits, SSH options and redaction. Exercise abrupt OS shutdown, real disk exhaustion, long network stalls and sustained multi-hour workloads on isolated systems. Repeat GUI, agent, update and uninstall checks on clean native desktops. Archive the results alongside the exact release revision.
