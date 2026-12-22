# Nest Scanner

iPhone app that scans rooms for a PC to measure. What it does and how it is laid out: README.md.

- **Provenance:** written from scratch in this workspace, December 2026. No third-party code. The PC's side and the
  design live in another, private repository.
- **This repository is meant to be public** (Macs that build it are free only for public ones). It must never hold an
  address, a floor plan, sizes or names of real rooms, photos, scans, or anyone's name or email. Tests use made-up rooms.
- **Never start the `app` workflow without the owner's yes for that one run**, and never start it again to see whether a
  failure goes away: read `build.log`, fix it here, then ask.
- **Before asking for a Mac build:** `.\swift.cmd test` and `.\check.cmd` both pass. `check.cmd` stops at the first file
  with a mistake, so run it until it says the app type-checks. When the app uses something new of Apple's, add it to
  `Check/` with the signature in Apple's documentation, not from memory.
- `App/` holds what only a phone can run. Anything that can be decided without Apple's libraries goes in `ScanCore`, with
  a test. `ScanCore`'s files are listed by hand in `check.cmd`.
- Rooms share one coordinate frame because one `ARSession` runs through the whole visit: stop RoomPlan with
  `pauseARSession: false`, and never reset the session between rooms.
- RoomPlan's answers can come late. `Scanner` tells them apart by `scan` and `unwanted`; keep that when changing it.

## Now

Written and type-checked, never built on a Mac or run on a phone. Not published. Only a phone can show: whether depth
stays on under RoomPlan, whether a saved map is recognised, the mesh's look, and whether photos and depth line up.
