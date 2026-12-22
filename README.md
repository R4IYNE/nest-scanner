# Nest Planner for iPhone

Nest Planner is a private website for planning a home. This is the iPhone app around it, with the one thing a website
cannot do: scan the rooms with the phone's depth sensor. Scanning needs an iPhone Pro (12 or later); the app needs iOS 17.

The scanner draws a mesh of light over the room as the sensor reads it, with bars for the share of the walls, floor,
ceiling and corners really covered. For every room it keeps photos with their depth readings, where the camera stood,
and the walls, doors and windows Apple's RoomPlan recognised. The app measures nothing itself: a program on a PC does
that from the files. That program, the website, the plan of the home and the scans are not in this repository. The
website's address and the list of rooms come from the PC when the phone pairs with it.

Scans stay on the phone until they are sent to the PC over the home's Wi-Fi.

## Parts

- `App`: the iPhone app. `Planner.swift` is the website and what it needs from the app around it; the rest is the
  scanner, on ARKit, RoomPlan, SceneKit and SwiftUI.
- `Sources/ScanCore`: which frames to keep, coverage, the files and the sending. None of Apple's libraries, so it runs
  and is tested on any computer.
- `Sources/MadeUpScan`: writes, and sends, a scan of a made-up room, for testing the PC's side.
- `Check`: empty stand-ins for Apple's libraries, so the app can be type-checked on Windows.

## On Windows

With Swift and Visual Studio's C++ tools installed:

    .\swift.cmd test
    .\check.cmd

`check.cmd` passing does not prove that the app builds on a Mac: the stand-ins may differ from Apple's libraries.

## Building the app

The `app` workflow, started by hand, builds `NestScanner.ipa` unsigned. To put it on a phone, sign it with your own
Apple ID, for example with Sideloadly. With a free Apple ID it runs for 7 days before it has to be signed again. On a
Mac: `brew install xcodegen`, `mkdir -p DerivedData`, `xcodegen generate`, then open `NestScanner.xcodeproj`.
