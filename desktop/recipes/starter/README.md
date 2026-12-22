# Manage these hosts

Each hosts/<alias>/ folder matches one SSH alias. Edit its node.json.
Use roles to choose the order, settings for role parameters and tasks
for host-only parameters. Keep secrets out of this repository.

- default.rb applies the listed roles in order. Set roles to [] for none.
- backups.rb runs one role independently. It prepares a private folder.
  It does not create backups.
- staging.rb creates a staging folder only when explicitly selected.
- Each roles/<name>/default.rb is a shared Itamae recipe. A role may
  own templates, files and nested recipes. Add its name to the hosts
  that need it. Add your own host-only .rb files under hosts/<alias>/.

The supplied roles use base commands on Ubuntu, OpenBSD and FreeBSD.
Check custom commands and package or service names on each OS. You can
assign different roles per host in the same repository.

Starter resources are relative to the SSH user's home. Names must start
with ecmo- and use simple filenames. Directory modes are 0700 or 0750.
File modes are 0600 or 0640. The identity role manages the entire text
file including its contents. Changing a name leaves the old path in place.
Removing a role stops enforcing it and does not undo prior changes.

Commit your changes, reload ECMO, review the source and preview the target.
Ruby runs on the workstation even during preview. Verify the results and
check a second preview for convergence. Use a disposable account first.
