@echo off
rem Type-checks App/ on Windows against the stand-ins in Check/. A pass is not proof that it builds on a Mac.
setlocal
cd /d "%~dp0"
set "O=.build\check"
if not exist %O% mkdir %O%
set "FLAGS=-swift-version 5 -parse-as-library -I %O% -suppress-warnings"
call .\swiftc.cmd %FLAGS% -emit-module -module-name ScanCore -emit-module-path %O%\ScanCore.swiftmodule Sources\ScanCore\Bundle.swift Sources\ScanCore\Coverage.swift Sources\ScanCore\FrameGate.swift Sources\ScanCore\Geometry.swift Sources\ScanCore\Guide.swift Sources\ScanCore\Mesh.swift Sources\ScanCore\SHA256.swift Sources\ScanCore\Sender.swift || exit /b 1
call .\swiftc.cmd %FLAGS% -emit-module -module-name CryptoKit -emit-module-path %O%\CryptoKit.swiftmodule Check\CryptoKit.swift || exit /b 1
call .\swiftc.cmd %FLAGS% -emit-module -module-name Apple -emit-module-path %O%\Apple.swiftmodule Check\Apple.swift || exit /b 1
call .\swiftc.cmd %FLAGS% -emit-module -module-name Combine -emit-module-path %O%\Combine.swiftmodule Check\Combine.swift || exit /b 1
call .\swiftc.cmd %FLAGS% -emit-module -module-name SwiftUI -emit-module-path %O%\SwiftUI.swiftmodule Check\SwiftUI.swift || exit /b 1
for %%m in (ARKit AVFoundation CoreImage RoomPlan SceneKit UIKit WebKit) do call .\swiftc.cmd %FLAGS% -emit-module -module-name %%m -emit-module-path %O%\%%m.swiftmodule Check\Reexport.swift || exit /b 1
call .\swiftc.cmd -swift-version 5 -parse-as-library -I %O% -typecheck App\Bridge.swift App\Drawing.swift App\Hologram.swift App\Home.swift App\NestScannerApp.swift App\Planner.swift App\Recorder.swift App\RoomsScreen.swift App\ScanScreen.swift App\Scanner.swift || exit /b 1
echo App type-checks against the stand-ins
