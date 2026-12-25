# DS4 Dimmer

A macOS menu bar app that dims, recolours or turns off the PS4 controller's light bar, over USB or Bluetooth.
Needs macOS 13 or later.

Build with `./build.sh` (needs Xcode or its command line tools), then move `build/DS4 Dimmer.app` to Applications.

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

## License

[MIT](LICENSE)
