# Post-mortem (blameless): UI rolling update stuck

**Date:** 12 December 2026 - **Environment:** resilience tests on the lab cluster

## Summary
A rolling update of `ui` with 5 replicas did not finish within 300 seconds. The shop stayed available.

## Timeline
1. A load test scaled `ui` to 5 replicas.
2. A rolling update started and stopped progressing.
3. `kubectl rollout status` timed out.
4. The update was rolled back with `kubectl rollout undo`; the shop stayed online.
5. Reproducing it showed a `Pending` pod: one node had insufficient memory, the other too many pods.
6. The strategy was changed and the test repeated successfully.

## Root cause
The update needed one extra pod, but two t3.medium nodes had no room for it and no node autoscaler exists.

## What went well / what went badly
Rollback worked and there was no outage. Capacity had not been checked at maximum replicas, and no alert
reported the stuck update.

## Actions
| Action | Status |
|---|---|
| Set `maxSurge: 0` and `maxUnavailable: 1` | Done |
| Add an alert for stuck rollouts | To do |
| Evaluate a node autoscaler | To do |
