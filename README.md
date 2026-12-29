<p align="center">
  <img src="docs/CellBar.png" alt="CellBar icon" width="128" height="128">
</p>

<h1 align="center">CellBar</h1>

<p align="center"><strong>Cellular signal bars for your Mac, only when you need them.</strong><br>
macOS 14+ · v0.1.0 (Build 8) · Development preview</p>

**CellBar stays hidden on regular Wi-Fi.** Connect your Mac to an iPhone or cellular iPad Personal Hotspot over Wi-Fi and the bars appear in the menu bar once macOS identifies the hotspot and supplies a signal reading. Switch back to ordinary Wi-Fi, use Ethernet alone or disconnect, and the bars disappear automatically.

<p align="center"><img src="docs/Visibility.gif" width="280" alt="The indicator is hidden on regular Wi-Fi and appears with cellular bars and a network label on Personal Hotspot."></p>

## Available now

- **Cellular reception** shows zero to four rounded bars. An unknown reading hides the indicator. CellBar never converts Wi-Fi strength into cellular bars.
- **Optional network label** shows the network type reported by macOS, including 4G, LTE and 5G. Turn it off for bars alone.
- **Quick controls** open when you click the bars. Refresh the reading, change display preferences, toggle animations or open CellBar Settings.
- **Automatic checks** run on connection changes and wake. While connected to a hotspot, CellBar checks again after two seconds, then every five seconds while readings stay steady.
- **Background operation** includes optional launch at login, no Dock icon and no ongoing cellular polling on ordinary Wi-Fi.
- **Local diagnostics** show the data source, permissions and latest check. CellBar needs no companion app, account or external service.

## Screenshots

<p align="center">
  <img src="docs/Popover.png" width="288" alt="CellBar popover with four bars, 5G, a reading age and four quick switches">
  &nbsp;
  <img src="docs/Settings.png" width="396" alt="CellBar Settings with display preferences, launch at login and expandable diagnostics">
</p>

### How readings change

<p align="center"><img src="docs/Signal.gif" width="320" alt="The popover changes between four bars on 5G and two bars on 4G."></p>

The screenshots and GIFs use the Build 8 interface with simulated hotspot readings. The connection labels in the first GIF illustrate when the menu bar item appears.

**What “first seen” means** — CellBar times how long it has observed the same cached signal and network values during this connection. macOS can return an older hotspot record, so the bars may lag behind your phone. The battery switch only shows a percentage when a verified reading is available.

## Planned improvements

- Verify how quickly signal and network changes reach the Mac during an active connection.
- Improve matching between cached readings and the connected iDevice, especially after switching hotspots.
- Validate iPhone battery accuracy before displaying cached percentages.
- Test disconnects, reconnections and sleep/wake transitions across more devices and macOS versions.

## Build and run

1. Open `CellBar.xcodeproj` in Xcode, select the CellBar scheme and choose **My Mac**.
2. Press **⌘R** to build and run. On ordinary Wi-Fi, the absence of a menu bar icon is expected.
3. Connect to your iDevice’s Personal Hotspot. Click the bars for quick controls or reopen CellBar from Finder to access Settings while the icon is hidden.

The preview uses private macOS hotspot interfaces that may change between releases. Accessibility access is optional for inspecting additional hotspot labels in Control Centre and Wi-Fi Settings. Development testing has focused on an iPhone hotspot and an Apple silicon Mac.

[Apache License 2.0](LICENSE)
