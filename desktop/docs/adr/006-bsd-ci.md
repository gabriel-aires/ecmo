# 006 · How do we test BSD hosts on free runners?

ECMO runs on the workstation. We need a real SSH server, userland and kernel on
each managed OS. A Linux container cannot tell us whether OpenBSD stat works.

## Cost boundary

Run one QEMU guest per job on standard `ubuntu-24.04`. Require the event to
identify a **public** repository before scheduling any desktop job. Missing
visibility skips the job. Keep the runner label fixed and omit artifact uploads,
Actions caches and external VM services. These checks do not require a paid plan.

[GitHub's runner table](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
and [billing rules](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
cover free standard runners in public repositories. Recheck before changing
visibility, runner class or storage. Workflow conditions cannot enforce account
budgets or stop another workflow from spending money.

## Dependency review

We inspected the action metadata, JavaScript entry points and image references
of [openbsd-vm](https://github.com/vmactions/openbsd-vm/blob/dde07f79f10647a06a42acad722413eb0f6476e7/index.js#L1018-L1036)
and [freebsd-vm](https://github.com/vmactions/freebsd-vm/blob/bd87c68b10c893d6d6374262a1434353804b0c3b/index.js#L1018-L1036).
Both fetch and execute a second program, anyvm.py 0.7.9, without verifying its
digest there. Pinning the action commit leaves that download and prebuilt
guest images outside the pin. Their workspace synchronization, token handling
and caching also exceed the needs of this test. We declined both actions.

Use the existing commit-pinned checkout and Ruby setup, frozen Bundler lock,
Ubuntu archive packages and digest-pinned upstream OS media. Keep checkout
credentials out of Git. Do not run a privileged pull_request_target workflow.
The remaining trust includes GitHub's runner image, upstream package and Ruby
publishers, the selected OS releases and QEMU. A checksum pins bytes after
review. It cannot establish who published the original checksum.

When refreshing media, confirm the upstream release and checksum independently,
update the URL and digest together in review, then repeat a fresh install and
the full SSH journey. Fail on a changed or unavailable download. Never fetch
a new expected checksum as part of the same job.
