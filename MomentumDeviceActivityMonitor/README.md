# MomentumDeviceActivityMonitor

A **Device Activity Monitor** extension, embedded in the Momentum app. iOS runs it at set times, even while Momentum is closed.

## What it does

- **Wind-down starts:** shields the "Apps that rest" chosen in Me → Wind down. The app registers the nightly schedule (`WindDownManager.scheduleMonitoring`).
- **Wake time:** lifts that shield.
- **Earned minutes run out:** locks the paired apps again (`BountyStore.spend` registers the stretch).

Device Activity doesn't run in the simulator, so test it on a real iPhone. Shipping it needs Apple's Family Controls (Distribution) approval for this bundle ID as well as the app's.

## Later

- A **Shield Action** extension adds the "Start reading" and "5 more minutes" buttons on the shield. Shield actions can't open the app, so it posts a notification instead.
- Paired apps re-lock after a pause even while the app is suspended. To do that, register a short `DeviceActivitySchedule` when a pause starts, and re-shield in `intervalDidEnd`.
