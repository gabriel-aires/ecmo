# 001. Run interactive management from the operator's workstation

**Accepted for ECMO Desktop.** The server experiments remain separate. This decision changes how we deliver the interactive workflow.

## Problem

A developer with two long-lived VPSs wants to repair configuration drift, check capacity and run occasional maintenance. Both machines already accept SSH. A dashboard on each machine would also need its own authentication, patching, recovery and authorization for privileged work. A compromised management surface could change the machine it is supposed to protect.

## Decision

Run a native Glimmer LibUI client on the operator's machine. Use Itamae over a fresh direct SSH connection per action. Select one alias and one entry point at a time. Leave the host with its application and normal SSH service. Install no ECMO listener, polling daemon or runtime there.

| Security objective | Control | Residual risk |
| --- | --- | --- |
| Minimize exposed services | Use the existing SSH endpoint | SSH still needs patching and access control |
| Limit remote authority | Public keys, a nonzero UID and no automatic sudo or forwarded agent | The account may have other rights. Give it only the permissions its recipes need. |
| Identify the target | Verify known host keys, bind the inspected destination and fingerprint to the operation | First contact requires an independent fingerprint check |
| Keep review meaningful | Review a committed tree and repeat the preview before applying | Trusted Ruby can access workstation files, credentials and the network |
| Keep operational data local | Store bounded summaries under the workstation account | Local account compromise defeats local approvals |

## Alternatives

A host daemon makes unattended convergence and durable monitoring possible. A central controller can coordinate many hosts. Both introduce another long-lived authority to provision, secure and recover. Plain Itamae over SSH already solves execution. The desktop adds target visibility, review, plan invalidation and local history while keeping ordinary Git and Ruby files usable independently.

## What we give up

No offline schedule, push-triggered repair, continuous monitoring or central audit trail. An existing configuration remains in force when the app closes, but future drift persists until another run. A non-root role cannot generally provision the OS or change firewall rules. A dry run may execute arbitrary local code and remote guards. The operator must trust the entire checkout's provenance before granting an approval.

Revisit this decision if operators repeatedly need repair while disconnected. First evaluate a narrowly scoped native timer with a separately reviewed execution identity. Do not silently turn the workstation's approval into perpetual permission.

## Evidence to reproduce

On two disposable Ubuntu hosts, share a role and vary its parameters. Inspect each destination. Change a directory mode between preview and apply. Expect a refusal, then a successful fresh preview and repair. Verify a final preview reports no work. Close the app and confirm a later manual change persists.
