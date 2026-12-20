# 003. Treat a preview as a disposable plan

**Accepted.** A user who clicks Apply expects the same target and work they just reviewed.

Capture the destination and host key on inspection. Bind a digest of the dry-run events to the committed snapshot, alias, entry point and inspected identity. Start a new worker for Apply. Check trust again and dry-run again before making changes. Reject a different digest or empty plan. Forget the plan when selection changes or after use.

A confirmation dialog would not detect a changed directory mode. A persistent queue could run hours after a user reviewed a different state. The extra SSH round trip is worthwhile for interactive repair.

The digest is an equality check inside a trusted workstation. It does not authorize another process or predict arbitrary Ruby side effects. Itamae events omit some state, callbacks can change behavior and the remote filesystem can change after the second check. Prefer idempotent resources with guards and verification. After an interruption inspect the real machine and preview again. There is no automatic rollback.
