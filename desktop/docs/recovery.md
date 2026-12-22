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

The [lab](../test/ssh_recovery.rb) disconnects an actual SSH session after a guarded command succeeds. It then places an original file at the destination and interrupts a replacement during SCP staging. Both faulted applies run in the test process. The lab verifies that the original text survived. Every tenth repair reopens the workspace, checks the retained row IDs and approval, and requires a fresh inspection. Every reply must stay within the 100-row history limit. The reopened workspace uses the normal worker. It should propose only the unfinished file. Each subsequent round changes directory permissions twice, checks that the stale plan leaves the second change intact, then repairs and verifies the mode. Choose 1–100 rounds. Use a fresh guest for each run.

### Two-hour endurance test

Use a fresh disposable account on Ubuntu, OpenBSD or FreeBSD with the same
isolated SSH profile as above. The test uses the workstation bundle and the
real SSH transport. Keep the desktop and guest awake for the whole run.

```sh
ECMO_DISPOSABLE_LAB=yes bundle exec ruby test/ssh_recovery.rb cedar soak
```

The timer starts after the initial interruption and recovery exercises. The
test completes the first full repair round that reaches two hours. Every tenth
round reopens the workspace and checks the saved activity IDs, trust and loss
of the old plan. Expect a completion line with elapsed seconds, round count and
at most 100 history rows. A partial log is insufficient evidence. This is an
opt-in local exercise outside the normal CI jobs.

### A lost connection during Apply

The [BSD lab](../test/bsd/guest.sh) also tests a real network interruption.
A temporary loopback relay forwards encrypted SSH bytes. A second verified
session waits until a guarded command writes a marker, then the test closes
the relay while the command sleeps. The workstation must record failure,
discard the plan and require inspection. Reopening the workspace and previewing
over the original direct connection must leave exactly one write and no work.
This exercises a guarded command. A lost connection cannot guarantee rollback
or prevent an unguarded command from repeating.

### Low storage on the workstation

Run [the volume test](../test/storage_pressure.rb) only inside a disposable Linux guest. As its administrator, create an empty `/mnt/ecmo-test` and mount a dedicated tmpfs with `mount -t tmpfs -o size=2M,mode=1777 tmpfs /mnt/ecmo-test`. As a non-root account with the review environment, run the following from `desktop/`.

```sh
ECMO_DISPOSABLE_LAB=yes bundle exec ruby test/storage_pressure.rb
```

This fills only the small mount. The test uses real SQLite with a recording client. It checks that Apply never reaches the client while storage is full, then frees the filler, verifies database integrity and reopens the workspace. A fresh inspection and preview must allow exactly one Apply. Dispose of the guest afterwards. On a real workstation, free unrelated space first. Preserve the SQLite database and its [recovery files](https://www.sqlite.org/howtocorrupt.html#deleting_a_hot_journal).

### A long-running remote guard

On a fresh disposable Ubuntu account with a verified SSH alias, run the following from the review environment.

```sh
ECMO_DISPOSABLE_LAB=yes bundle exec ruby test/ssh_stall.rb cedar
```

[This lab](../test/ssh_stall.rb) runs a 180-second sleep in a preview guard. The 120-second SSH deadline should interrupt it before the 150-second worker fallback. The session closes without attempting another command on the busy channel. Expect a private scratch path in the message, no usable plan and a successful new inspection. A remote process can continue after disconnect. Dispose of the guest afterwards.

### Abrupt workstation shutdown

Use a fresh disposable guest that retains its disk across a restart. Give a non-root user the review environment. [The two-phase test](../test/workstation_restart.rb) uses a recording client and never connects to a real host.

1. From `desktop/`, run `ECMO_DISPOSABLE_LAB=yes bundle exec ruby test/workstation_restart.rb prepare`.
2. Wait for `~/ecmo-restart-test/dispatched` in that account. The simulated worker pauses for five minutes after dispatch. Force-stop **only the disposable guest** from its management console during that pause.
3. Restart the guest and run `ECMO_DISPOSABLE_LAB=yes bundle exec ruby test/workstation_restart.rb verify` as the same user. Expect one unconfirmed Apply, retained approval, no replay and a successful integrity check. Dispose of the guest.

An LXD container shares the workstation kernel. This exercise checks process loss across a guest restart. It cannot simulate loss of the host’s write cache.
