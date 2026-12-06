# Monetization Report — V0.1

**Nothing is integrated in V0.1.** There is no ad SDK, no billing library, no
network permission (`permissions/internet=false`) and no consent flow in the
build. The game is fully playable without ads, which is a hard requirement for
all later versions too.

## Plan for V0.5 (from the master brief, kept here as the contract)
- Google AdMob via a Godot Android plugin (requires the Gradle build, already
  configured for the release AAB). Test ad unit IDs in debug builds only;
  production IDs injected for release builds, never hard-coded in debug.
- Google UMP consent before any ad request; analytics consent respected.
- **Rewarded first.** Reward granted only in the SDK's reward callback,
  idempotent per callback (store a reward token, ignore duplicates), separate
  load/show state machines, graceful no-fill/offline behavior.
- Planned rewarded placements and their economic hooks in the code:
  - offline income x2 → `Game.claim_offline()` (comment marks the hook);
  - production x2 for 5 min → `FactorySim.prod_mult` (multiplicative, bounded);
  - sales/shipping boost → `FactorySim.sales_mult`;
  - others from the brief (raw package, research time, quest bonus, special
    order, free small upgrade, energy/storage temporary bonus) to be value-capped
    relative to current income and rate-limited per day.
- Interstitial rules (Profile B default): none in first 5 min, ≥180 s apart,
  ≤8/day, only on natural transitions, never during tutorial, never right after
  a rewarded ad, never while backgrounded; profiles A (240 s / 4) and C (150 s /
  10, experiment only).
- Banner off by default; menu screens only if enabled.
- IAP (Play Billing): remove forced ads (does **not** remove optional rewarded
  ads), starter pack, cosmetics. Entitlements verified via Play Billing
  purchase state, not via the local JSON save.

## Simulated value of the planned rewards
See ECONOMY_REPORT.md, section "Rewarded-ad advantage" — computed by bot
players on the real economy; it is a design projection, not revenue data.
