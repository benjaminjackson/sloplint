# Moving feature flags to the config service

## Background

Feature flags live in a YAML file in each service's repository today. A change to a flag needs a pull request, a review and a deploy, so turning a flag off during an incident takes about forty minutes. The config service already serves database settings to every service, with a cache on each host and a five-second refresh. This document proposes moving flags into it.

## Ownership decides the rollout, not tooling

The platform group owns the config service and will run the migration. Each product team keeps the right to approve changes to its own flags. The migration does not change who approves a release. No dashboard tracks the flag count today, so the first step is an inventory.

Search runs on a hosted index, not on one we built. The flag inventory will use the same index, with one document per flag and its owner as a field.

## Results by team

### Billing went from a two-week flag cleanup to a same-day one

Billing removed 140 stale flags in one afternoon after the inventory listed each flag with its last change date. The same cleanup took two engineers two weeks last year.

### Checkout found three flags nobody could explain

Checkout traced three flags to a team that no longer exists. Two were deleted and one was kept, because it still guards a payment provider in one region.

## Next

## To be written
