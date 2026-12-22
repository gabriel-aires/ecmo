# Recover an interrupted run

Start with **Activity** for the affected host and checkout. Match the recipe and commit to your intended change. An **Apply unconfirmed** row means the workstation saved the intent and has no final reply. The action may still be running, may have finished or may never have started.

## Before trying again

1. Stop other operators or windows from making overlapping changes. Check running jobs and application logs through your verified SSH session or provider console. A desktop timeout cannot cancel a remote process.
2. Use **Inspect**, then **Recipe → Target details** to confirm the destination and host key. Check the actual resource in question separately. The health snapshot cannot confirm a deployment, migration or backup.
3. If Activity names a scratch directory, inspect that exact path, its owner and permissions. Confirm the job ended. Remove only that job's verified leftovers. Never delete every matching directory. A killed worker may leave no path in Activity.
4. Review the intended Git revision and use **Preview**. Expect only outstanding resources. If a completed operation appears again, stop and check the guard before using **Apply**. For a one-off command, verify its side effects directly. Recover from backup if appropriate.
5. Apply the remaining work once, verify the application and preview again. An empty plan is useful evidence for resources with accurate state checks. It cannot prove arbitrary Ruby code is safe to repeat.

## Common messages

| Message | What to do |
| --- | --- |
| Host key missing or changed | Stop. Verify the key through the provider console. Check the alias, port and known-hosts file. Never remove a revoked key just to reconnect. |
| Plan changed | Some preview evidence changed. Investigate the drift, then inspect and preview the new state. |
| Repository changed or trust revoked | Review the current commit and local drafts. Check why access changed before trusting it again. |
| Nothing started | The local check or Activity write failed before dispatch. Check disk space, permissions and SQLite availability, then inspect and preview again. |
| Activity could not be saved | Check the displayed result and verify the host. A successful change may have an unconfirmed history entry. |
| Worker stopped or timed out | Check active jobs first. The desktop allows 150 seconds for a worker, including the 120-second SSH operation. Never assume rollback. |

## Practice on a disposable server

Use the [review environment](../packaging/README.md#run-the-review-checks), a fresh Ubuntu 24.04 guest, a dedicated non-root user with an empty home apart from SSH setup and a verified alias. The lab creates `~/ecmo-recovery`, changes its permissions and deliberately leaves private scratch space on the disposable guest. It refuses to start if the target path exists. Destroy the guest afterwards.

```sh
ECMO_DISPOSABLE_LAB=yes bundle exec ruby test/ssh_recovery.rb cedar 10
```

The [lab](../test/ssh_recovery.rb) disconnects an actual SSH session after a guarded command succeeds. It then places an original file at the destination and interrupts a replacement during SCP staging. Both faulted applies run in the test process. The lab verifies that the original text survived. The reopened workspace uses the normal worker. It should propose only the unfinished file. Each subsequent round changes directory permissions twice, checks that the stale plan leaves the second change intact, then repairs and verifies the mode. Choose 1–100 rounds. Use a fresh guest for each run.
