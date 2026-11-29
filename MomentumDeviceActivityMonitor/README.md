# MomentumDeviceActivityMonitor

This is the source for a **Device Activity Monitor** extension. It enforces wind-down while Momentum is closed. It isn't wired into the Xcode project yet, because adding a target is safest done in Xcode.

## Add the target (about 2 minutes)

1. In Xcode, choose File → New → Target → **Device Activity Monitor Extension**.
   - Name it `MomentumDeviceActivityMonitor`.
   - Embed it in **Momentum**.
2. Delete the template's Swift file. Then drag `DeviceActivityMonitorExtension.swift` from this folder into the new target. You can also turn the folder into a synchronized folder for the target.
3. In the target's **Info.plist**, `NSExtension` → `NSExtensionPrincipalClass` must be `$(PRODUCT_MODULE_NAME).MomentumDeviceActivityMonitor`.
4. Under **Signing & Capabilities**, add these to the extension:
   - **Family Controls**
   - **App Groups** → `group.com.moosa.momentum.ios`

## What it does

- **Window start:** shields the "Apps that rest" chosen in Me → Wind down.
- **Wake time:** lifts the shield.
- **The app's role:** it registers the nightly schedule (`WindDownManager.scheduleMonitoring`). It also applies or lifts the shield whenever it becomes active, so wind-down works without the extension as long as the app gets opened.

## Later

- A **Shield Action** extension adds the "Start reading" and "5 more minutes" buttons on the shield. Shield actions can't open the app, so it posts a notification instead.
- Paired apps re-lock after a pause even while the app is suspended. To do that, register a short `DeviceActivitySchedule` when a pause starts, and re-shield in `intervalDidEnd`.
