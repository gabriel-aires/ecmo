# How a click becomes a host change

Start with [the decisions](adr/README.md) for the tradeoffs. This map describes the desktop client. Each linked file has a reason to change. A new role normally requires changes only in your infrastructure repository.

## 1. Follow the data

```mermaid
flowchart LR
  subgraph Local["Operator workstation"]
    Window["Glimmer window"] <--> Workspace["Workspace"]
    Workspace -->|pin, trust, history| SQLite[("Private SQLite")]
    Workspace -->|read tree or save draft| Git[("Git checkout")]
    Workspace -->|JSON over stdin| Worker["Short-lived Ruby worker"]
    Worker -->|read approval| SQLite
    Worker -->|read committed objects| Git
    Worker -->|evaluate trusted Ruby| Runner["Itamae"]
    Worker -->|result via queue| Workspace
    SSH["SSH profile and known hosts"] --> Worker
  end
  Runner -->|verified SSH| Host["One non-root SSH account"]
  Worker -->|health over SSH| Host
```

- [start.rb](../start.rb) assembles the window and workspace. `--check` exercises a temporary database and generated repository without a display.
- [Window](../ui/libui.rb) renders the current selection, results and enabled actions. [Controls](../ui/controls.rb) binds menus and toolbar buttons to the same handlers. [HostInfo](../ui/host_info.rb) lists literal aliases and formats health. These modules have no independent lifecycle.
- [ParameterEditor](../ui/parameter_editor.rb) tracks committed text, unsaved input and a local draft. [ParameterDraft](../ui/parameter_draft.rb) parses each revision of that buffer using repository validation, retaining exact decimal literals. [RoleEditor](../ui/role_editor.rb) asks [RoleOrder](../ui/role_order.rb) which moves are possible and sends the result back to the same buffer. An invalid edit disables formatting and role changes immediately.
- [SourceView](../ui/source_view.rb) holds the committed text. It shares [CodeView](../ui/code_view.rb) with Parameters. Source always reads from the reviewed tree. Parameters passes the current editor buffer, including unsaved changes. Both keep the native text widget for copying. [SourceListing](../ui/source_listing.rb) turns it into bounded, colored runs with line numbers. The listing can fall back to plain text without affecting the committed bytes. [EditorFont](../ui/editor_font.rb) opts into GTK 3 monospace on Linux and keeps native defaults elsewhere.
- [CompactButton](../ui/compact_button.rb) keeps action buttons at their native size. The view that owns each action supplies its callback.
- [SystemView](../ui/system_view.rb), [RecipeView](../ui/recipe_view.rb) and [ActivityView](../ui/activity_view.rb) use [Report](../ui/report.rb) for native tables. The selection index must refer to the record shown in that row. Keep sorting disabled unless the backing records move with the visible rows. Glimmer reports cell changes before deletions when the table shrinks. Clear the departing cells before removing the rows so GTK accessibility can read valid indexes.
- [ResourceChange](../engine/resource_change.rb) converts one resource's events into a limited summary. [ChangeSet](../engine/change_set.rb) keeps nested notifications separate and computes plan evidence independently. Two different plans can look identical when details are hidden. Never authorize Apply by comparing the display strings.
- [Workspace](../ui/workspace.rb) decides which action may start. It resets the inspected identity on host changes and consumes a plan when a run starts. Tests can supply a recording client. [Client](../engine/client.rb) sends JSON to a new Ruby process. It caps worker replies at 2 MiB and bounds the pipe exchange and child exit to 150 seconds. The [SSH adapter](../engine/ssh_backend.rb) counts stdout and stderr together. A [session deadline](../engine/connection.rb) stops the connection before the parent fallback. [Activity](../ui/activity.rb) manages the provisional Apply entry and final history summary.
- [Worker](../engine/worker.rb) maps expected errors to operator guidance. [Problem](../engine/problem.rb) marks messages that we intend to display and retain. Never include arbitrary exceptions, commands, template bodies or credentials in one.
- [PrivateStorage](../engine/private_storage.rb) checks the platform’s directory and database permissions before SQLite opens. [Store](../engine/store.rb) owns the schema, Sequel queries and per-host retention. The UI writes the approval. The worker reopens the same local database to check it. The workstation account controls both. A separate local process cannot establish an independent authorization boundary.

## 2. Follow Apply

The workspace clears a preview at two different scopes. See the [transition tests](../test/workspace_test.rb) for the expected behavior.

| When this happens | What survives |
| --- | --- |
| Select another recipe or grant trust in this window | The inspected host and health remain. `clear_recipe_result` removes the plan, resource list and change summary together. |
| Start an action | The request captures the previous plan. The workspace immediately drops its copy. Only a successful Preview can supply a new plan. |
| Change host, reload the repository, save a draft, revoke trust in this window or receive a worker error | `reset` clears the inspection and the recipe result. Inspect again. |

One render shares one trust lookup. Starting an action checks again, and the worker independently checks the repository and stored trust. A second window can change SQLite between checks. ECMO has no cross-window revocation log and cannot cancel a running recipe by revoking trust.

```mermaid
sequenceDiagram
  actor Operator
  participant UI as Workspace
  participant W as Worker
  participant G as Git and SQLite
  participant H as Selected host
  Operator->>UI: Inspect
  UI->>W: Alias
  W->>H: Verify SSH key and account, read health
  W-->>UI: Identity and health
  Operator->>UI: Preview a reviewed entry
  UI->>W: Commit, host, entry, inspected identity
  W->>G: Recheck snapshot and approval
  W->>H: Verify target and dry-run
  W-->>UI: Resource summary and plan digest
  Operator->>UI: Apply
  UI->>G: Record unconfirmed Apply before dispatch
  UI->>W: Same request plus plan digest
  W->>G: Recheck snapshot and approval
  W->>H: Reconnect and repeat dry run
  alt Changed target, inputs or plan
    W-->>UI: Refuse and invalidate
  else Same nonempty plan
    W->>G: Recheck trust and drafts, build a fresh snapshot
    W->>H: Run recipe only if checks pass
    W-->>UI: Outcome
  end
  UI->>G: Complete the original activity row on reply
```

Each request creates a new worker. The diagram condenses them into one lane. The worker aborts at the **first** failed check. A target mismatch stops the dry run. A plan mismatch stops application. Both leave the operator responsible for checking real host state.

1. [Converge.call](../engine/converge.rb) dispatches inspection or reopens a trusted checkout. [Repository](../engine/repository.rb) uses [Git](../engine/git.rb) to read regular blobs, checks the requested host entry and materializes a private temporary copy. It never checks out or loads dirty Ruby files.
2. [Connection](../engine/connection.rb) uses Net::SSH's strict verifier and exposes the verified fingerprint. The [SSH adapter](../engine/ssh_backend.rb) reuses the session for direct uploads and checks raw command exit status. [Health](../engine/health.rb) uses one fixed probe per request. It selects base commands on the remote OS and validates numeric fields before display.
3. [RecipeRunner](../engine/recipe_runner.rb) supplies that same backend to Itamae. It creates a private parent around the remote scratch directory and attempts cleanup on every normal exit or exception.
4. [ChangeSet](../engine/change_set.rb) collects Itamae events. Paths for simple files and directories can appear in the window. Commands and content stay out of the activity history. The event digest includes state changes and excludes transient Ruby callback addresses.
5. The worker returns an outcome. A background thread queues it. The window timer calls `Workspace#poll` on the UI thread, which updates the display and records history. If the connection dies after a change, the result can be uncertain. Follow the [interrupted run checklist](recovery.md).

## 3. Change the right thing

| Goal | Start here | Check |
| --- | --- | --- |
| Add a reusable role | [Starter role](../recipes/starter/roles/identity/default.rb) and its template | Two hosts use different labels. Repeating the run leaves both unchanged. |
| Offer a one-off task | [Host recipe](../recipes/host/staging.rb) | The default entry never runs the task. |
| Change generated defaults | [Scaffold](../engine/scaffold.rb) and [starter guidance](../recipes/starter/README.md) | New repositories and added hosts agree. Existing repositories keep their choices. |
| Change approval scope | [Repository](../engine/repository.rb), [Store](../engine/store.rb) and [Converge](../engine/converge.rb) | Exercise stale commits, dirty parameters, revoked trust and changed identity. |
| Add a host OS | Health and role prerequisites | Replace Linux assumptions in probes, file verification and cleanup. Require real guest tests. |
| Add a desktop OS | [Packaging guide](../packaging/README.md) | Check native runtime, SSH paths, file permissions, updates and uninstall. |

## 4. Patterns and their cost

These are the design choices used by the desktop client. Most rely on ordinary Ruby methods and blocks.

| Pattern | Where and why | Cost or boundary |
| --- | --- | --- |
| Presentation Model | Workspace keeps ephemeral decisions independent of GTK, allowing tests without a display. | Widget-specific edit state stays in ParameterEditor. Test the integration as well. |
| Dependency injection | Workspace accepts a store and client. Converge accepts a transport. Tests substitute the network while running real Git and Itamae. | Inject only external boundaries. A fake SSH endpoint cannot validate a host key. |
| Repository | Repository presents Git blobs as hosts, roles and entries. It centralizes path and snapshot checks. | A whole-tree review can be expensive. Size and file counts are bounded for ordinary checkouts. |
| Data gateway and Active Record | Store hides SQLite queries and uses a Sequel model for run rows. Simple singleton and lookup tables use datasets. | Keep schema changes compatible with existing workstation data. |
| Application service | Converge coordinates authorization checks, identity and execution for one request. | Avoid pushing UI concerns or distribution logic into it. |
| Adapter | RecipeRunner::Backend supplies the inspected SSH session through Itamae's backend interface. | It depends on Itamae's backend contract. Retest upgrades with a live guest. |
| Observer | ChangeSet subscribes to Itamae resource events. Glimmer callbacks handle input. | Event coverage depends on the underlying resource. A preview cannot constrain arbitrary Ruby. |
| Producer and consumer | A worker thread produces results. A queue hands them back to the native UI thread. | One action at a time. This queue does not persist, schedule or retry work. |
| Scoped resource management | Blocks and ensure clauses release temporary files, database handles and scratch space. | A forced process kill or SSH outage can interrupt cleanup. |
| Optimistic concurrency check | A repeated dry run compares the observed plan with the reviewed one. | A later race is still possible. This is neither a lock nor a transaction. |
| Composition | A host includes selected roles in order and can expose the same role independently. | Authors must avoid conflicting resources and explicitly handle removals. |

## 5. Review checklist

Read the [lab record](validation.md) before extending the product. Treat a test that checks an error message as weaker evidence than a test that also confirms the target remained unchanged. Whenever you add a new action, specify what invalidates it, what data reaches history and how an operator recovers from a lost reply.
