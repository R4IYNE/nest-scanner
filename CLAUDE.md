# Nest Planner for iPhone (repo: nest-scanner)

The iPhone app of Nest Planner: the website, and a room scanner inside it. What it does and how it is laid out:
README.md.

- **One app, not two (the owner, 2026-12-22):** the scanner is a part of Nest Planner. Nothing here gets its own icon,
  sign-in or home on the phone apart from it.
- **Provenance:** written from scratch in this workspace, December 2026. No third-party code. The website, the PC's side
  and the design live in another, private repository.
- **This repository is meant to be public** (Macs that build it are free only for public ones). It must never hold an
  address, a floor plan, sizes or names of real rooms, photos, scans, or anyone's name or email. The website's own
  address comes from the PC at pairing too, and a build's files are public as well. Tests use made-up rooms.
- **Never start the `app` workflow without the owner's yes for that one run**, and never start it again to see whether a
  failure goes away: read `build.log`, fix it here, then ask.
- **Before asking for a Mac build:** `.\swift.cmd test` and `.\check.cmd` both pass. `check.cmd` stops at the first file
  with a mistake, so run it until it says the app type-checks. When the app uses something new of Apple's, add it to
  `Check/` with the signature in Apple's documentation, not from memory.
- `App/` holds what only a phone can run. Anything that can be decided without Apple's libraries goes in `ScanCore`, with
  a test. The files of both are listed by hand in `check.cmd`.
- WebKit's callbacks are optional: one written slightly wrong still compiles and is never called. In `Check/` they are
  required for that reason, and `build.log` says "nearly matches" when it happens on the Mac.
- Rooms share one coordinate frame because one `ARSession` runs through the whole visit: stop RoomPlan with
  `pauseARSession: false`, and never reset the session between rooms. Going back to the planner pauses it.
- RoomPlan's answers can come late. `Scanner` tells them apart by `scan` and `unwanted`; keep that when changing it.

## Now

Two scans of one room on a phone, the second saved and sent whole over Wi-Fi; they measure the same to about 2 cm. ARKit
slips by centimetres on quick turns and the PC mends it. RoomPlan's own raw result never encodes, so it is set aside.
Not yet on a phone: a third as many photos, pairing that lasts, and deleting sent copies later. Still to be seen there:
whether a saved map is recognised, the ruler on known pieces, and the 3D walk in the app.

- Only the frames, marks and surfaces may stop a room being saved. Anything else goes through `RoomWriter.aside`.
