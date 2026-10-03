# RoomLight

A 💡 menu bar button for my bedroom light. Click it and the light toggles.

The light is a Wipro tube light linked to Google Home. Google has no public API
for controlling Google Home devices from a Mac, so RoomLight keeps
[home.google.com](https://home.google.com) signed in inside a hidden web view
and taps the light's tile for you.

- **Click:** toggle the light (about 1–2 s)
- **Right-click:** Toggle, Show Google Home…, Reconnect, Open at Login, Quit
- **Icon:** filled yellow bulb = on, outline bulb = off, slashed bulb = offline,
  signed out, or tile not found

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
