<p align="center">
  <img src="docs/CellBar.png" alt="CellBar icon" width="128" height="128">
</p>

<h1 align="center">CellBar</h1>

CellBar is a planned macOS menu bar utility for iPhone Personal Hotspot users. It shows the cellular bars and network type that macOS receives while the hotspot is in use. It disappears on ordinary Wi-Fi, Ethernet and disconnection.

**v0.1.0 · Build 1 · Feasibility testing**  
This repository currently contains the development plan. No app build is available yet.

## Behaviour

- Start hidden. On network changes and wake, verify that the active connection is a Personal Hotspot. An expensive path alone is insufficient.
- Show four rounded, monochrome bars using confirmed cellular data. Show 4G or 5G only when reported. Keep missing values hidden. Reserve empty bars for confirmed zero reception.
- Discard stale readings on disconnect or network change. Never convert Wi-Fi reception to cellular bars.
- Use only data already available on the Mac. No phone companion, Bluetooth scans, external requests or analytics.

## Feasibility results

| Check | Result |
| --- | --- |
| SwiftUI and AppKit test | Compiled and ran with Xcode 27.3, Swift 6.4.4 and macOS SDK 27.3 |
| Active path | Network.framework reported Wi-Fi and an expensive connection |
| Hotspot identity | System Settings confirmed Personal Hotspot. Automatic detection still needs testing |
| Cellular bars | Unverified. The 3/3 reading in Wi-Fi settings describes the Wi-Fi link |
| Network type and battery | Unverified |
| Menu bar visibility | AppKit supports visibility changes. End-to-end switching still needs testing |

The private classes CWTetherDevice and SFRemoteHotspotDevice have signalStrength, networkType and batteryLife properties. The command-line probe could not obtain live readings. A lastTetherDeviceJoined result could be stale. Private interfaces may change and limit distribution.

## Next milestone

1. Build a locally signed native diagnostic for Apple silicon. Verify the active hotspot without opening the Wi-Fi menu.
2. Compare cellular bars and network type against macOS. Close the menu and observe a real signal change. Record refresh delay and any unavailable values.
3. Switch to ordinary Wi-Fi, disconnect, reconnect and wake from sleep. Confirm the icon disappears and stale readings never return.
4. Proceed to the app once live cellular bars and reliable hotspot detection are proven.

## Planned app

Use SwiftUI and AppKit with a network monitor, hotspot detector, replaceable data provider and status item controller. Target macOS 14 or later subject to testing. Use native materials and Liquid Glass where available.

The compact popover will show connection status, device name and verified readings, with Wi-Fi Settings, CellBar Settings and Quit. Preferences will include optional launch at login, network label, battery display and animations. No Dock icon.

Performance targets are below 0.5% idle CPU and 50 MB memory, detection within three seconds, hiding within two seconds and refreshing within five seconds of a macOS update. These remain unmeasured.
