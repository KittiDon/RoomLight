# RoomLight

A 💡 menu bar button for my bedroom light. Click it and the light toggles.

The light is a Wipro tube light linked to Google Home. Google has no public API
for controlling Google Home devices from a Mac, so RoomLight keeps
[home.google.com](https://home.google.com) signed in inside a hidden web view
and taps the light's tile for you.

- **Click:** toggle the light (about 1–2 s)
- **Right-click:** Toggle, Show Google Home…, Reconnect, Open at Login, Quit
- **Icon:** hand-drawn white bulb, sized to sit level with Wi-Fi and battery:
  outline = off, solid with glow rays = on, slashed = offline, signed out, or
  tile not found
- **Opens at login** (`RoomLight --enable-login` registers it; toggle it from the right-click menu)

![Icon states](bulb-preview.png)

## Build

```bash
./build.sh
open ~/Applications/RoomLight.app
```

On first launch a window opens for Google sign-in. After that it stays hidden.

To control a different light, change `deviceName` in `Sources/main.swift` to the
tile's name as Google Home shows it.

## Debugging

```bash
ROOMLIGHT_DEBUG=1 ~/Applications/RoomLight.app/Contents/MacOS/RoomLight
```

Then type `!state` or `!toggle`, or any JavaScript function body to run it in
the Google Home page. Use this when Google changes the page layout.
