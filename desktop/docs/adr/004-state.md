# 004. Separate workstation memory from remote execution

**Accepted.** Keep native widgets on the main thread. Let a background thread wait for a short-lived Ruby process, then pass a result through a queue to the UI timer. A new process avoids reusing inventory, Ruby constants and recipe output across requests. It has the privileges of the workstation user. It offers no sandbox.

Use Sequel with a private SQLite file for favorites, last selection, per-checkout approvals and up to 100 outcomes per host and checkout. Keep raw commands, template content, credentials and plans out of history. A worker independently reads the current approval before evaluating a recipe.

Memory alone would require repeated trust prompts on every launch. A network database would complicate offline use and require a new credential. Losing the local file loses preferences and approvals. Protect its directory and avoid syncing this database between workstations.

Revisit local history if a team needs attributable, tamper-resistant audit records. The current history helps an individual recall what happened and cannot serve as compliance evidence.
