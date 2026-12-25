# DS4 Dimmer

<img src="Icon/icon.png" width="128" alt="DS4 Dimmer icon">

A macOS menu bar app that dims, recolours or turns off the PS4 controller's light bar, over USB or Bluetooth.
Needs macOS 13 or later.

<img src="docs/screenshot.png" width="280" alt="The DS4 Dimmer panel, with a brightness slider, color choices and settings">

- Drag the slider to dim the light, or all the way left to turn it off.
- Pick one of seven colors, or click the rainbow circle to choose any color from a color wheel or RGB sliders.
- Turn on **Flashy** to fade to a new random color every 5 seconds.
- Turn on **Sync with music** to pulse the light with whatever your Mac is playing (macOS 14.2 or later).
- See the controller's battery level at the top of the panel.
- When the battery is low, the light blinks red at full brightness and the menu bar icon flashes red, whatever
  brightness, color or icon you picked. A slider sets the level, from below 10% to below 90% (20% to start with).
  Your own settings come back when you plug the controller in, and you can turn the warning off.
- The menu bar icon matches the light bar color, slightly lightened or darkened if needed to stand out. You can
  also set it to Automatic (follows a light or dark menu bar), Black or White.

## Install

1. Download `DS4-Dimmer.zip` from the [latest release](https://github.com/egomaster33/DS4Dimmer/releases/latest) and unzip it.
2. Move **DS4 Dimmer** to Applications and open it. macOS will block it the first time.
3. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.
4. Click the gamecontroller icon in the menu bar.

macOS blocks it because the app isn't notarized: Apple hasn't checked it or verified who made it. If you'd rather
not trust the download, build it yourself with `./build.sh` (needs Xcode or its command line tools).

To check the download, put `DS4-Dimmer.zip.sha256` in the same folder and run
`shasum -a 256 -c DS4-Dimmer.zip.sha256`.

## How it works

The DualShock 4 has no brightness setting, only a red, green and blue value from 0 to 255 in the HID output
report. DS4Windows and Steam dim it by sending smaller values, and so does this app.

| | USB | Bluetooth |
|---|---|---|
| Report ID / size | `0x05` / 32 bytes | `0x11` / 78 bytes |
| Feature flags | byte 1 | byte 3 |
| R, G, B | bytes 6, 7, 8 | bytes 8, 9, 10 |
| Checksum | none | CRC-32 of `0xA2` + bytes 0-73, in bytes 74-77 |

Games and macOS can set the colour too, so the app sends its own again every 2 seconds.
The rumble flag is left clear so that doesn't interrupt vibration.

## Privacy and security

- It has no networking code and collects nothing.
- The controller sends its battery level in the same message as its buttons. The app looks at one such message
  about every 30 seconds, uses only the battery level and discards the rest.
- It runs in the macOS sandbox with no access to the network or your files.
- **Sync with music** is off until you turn it on, and macOS asks for your permission first. The app then measures how
  loud the Mac's sound is, in memory. It never saves or sends any sound, and it doesn't use the microphone.
- It stores only its own settings on your Mac: on/off, brightness, colours, Flashy, music sync, the battery warning and the menu bar icon style.
- The About window links to this page, which opens in your browser only if you click it.

## License

[MIT](LICENSE)
