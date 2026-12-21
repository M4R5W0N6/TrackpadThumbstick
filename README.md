<img src="Resources/Preview.png" width="96" alt="">

# TrackpadThumbstick

Turn a Mac trackpad into a floating left thumbstick or eight-way arrow keys. Touch anywhere to set the center, slide to move, and lift to stop. Keep a separate mouse for pointing and dragging.

The joystick in the menu bar is outlined when off and filled when on. The setting applies across apps. TrackpadThumbstick starts off by default and remembers the last output you chose.

## Before you grant access

Choose an output before enabling the stick. The app listens for trackpad gestures while enabled. It does not subscribe to keyboard events, read your photo library, record your screen, or send input data over the network.

- **Controller** uses [Input Monitoring](https://support.apple.com/guide/mac-help/mchl4cedafb6/mac) to receive touch gestures in the background. OpenJoystickDriver handles the virtual controller and has its own setup.
- **Arrow Keys** sends keys to the active app. macOS 27.3 may show a [System & App Protection Override warning](https://support.apple.com/en-us/149699). This permission can grant much broader control than the app uses. Review the scope before granting it. A limited grant may prevent global key output.

## Build and run

Use macOS 13 or newer and a recent Swift compiler from Xcode or the Command Line Tools.

```sh
git clone https://github.com/M4R5W0N6/TrackpadThumbstick.git
cd TrackpadThumbstick
make test
make install
open -a TrackpadThumbstick
```

To install only for your account, use `make install INSTALL_DIR="$HOME/Applications"`. Quit an existing copy before updating it. The build uses local ad hoc signing. After rebuilding, macOS may ask you to grant access again. If the entry looks enabled but the new build still waits for permission, remove the old entry with **−**, add the installed copy with **+**, then reopen the app.

## Getting started

1. Connect a mouse, click the menu bar joystick, and choose **Arrow Keys** or **Controller**.
2. Select **Enable Thumbstick**. If macOS needs permission, the app opens **System Settings → Privacy & Security**. For Controller, look for **Input Monitoring**. For Arrow Keys, look for **System & App Protection Override** on macOS 27.3, **Device Control and Data Access** on 27.0–27.2, or **Accessibility** on older versions.
3. If TrackpadThumbstick is missing, click **+** and select it under **Recently Requested** or from Applications.
4. The app waits up to two minutes for the grant. **Cancel Activation** stops waiting. If nothing changes after approval, quit and reopen the app, then select **Enable Thumbstick** again. **Open Permission Settings…** opens the pane even if macOS suppresses a repeated prompt.

Choose **Launch at Login** to make the menu available after signing in. To request activation explicitly when the app is closed, run `open -a TrackpadThumbstick --args --enable`.

| Output | Behavior |
| --- | --- |
| **Controller** (default) | Publishes a virtual Xbox left stick through [OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver/-/releases). Install it in the system or user Applications folder, grant its requested permissions, and use a version with `ojd virtual feed` support. Tested with 0.6.2. |
| **Arrow Keys** | Holds one or two arrow keys, including normal key repeat while your finger stays still. No additional driver is needed. |

The central 0.15 inches are neutral. Controller output scales smoothly up to full deflection at 1.5 inches and stays clamped beyond that. Returning to center, lifting, changing output, switching off, or quitting releases the output. Switching applications leaves the stick enabled.

## Compatibility

- Use a separate USB or wireless mouse. While enabled, the app temporarily reduces pointer motion on Apple trackpads at the device level. It leaves mouse movement and acceleration to macOS and utilities such as LinearMouse. Only pointer movement is suppressed. Clicks and multi-finger gestures can still reach macOS.
- This uses an undocumented macOS HID interface. The app checks that the trackpad accepted the change and declines to replace a custom trackpad curve from another utility. If macOS changes the interface, activation may fail.
- A second process waits for the menu app to disable the stick or exit, then clears the temporary curve. This also works if the menu app crashes. If both processes are forcibly terminated together, enable and disable the stick again or restart the Mac to restore pointing.
- Some games require selecting the virtual controller or enabling gamepad input. Quitting disconnects the stick's virtual controller. OpenJoystickDriver manages its own service separately.

## Development

`make` builds the app in `build/`. `make test` checks radial mapping, direction boundaries, trackpad selection, cleanup decisions, and key repeat without changing device settings. `make icon` regenerates the app icon from Swift source.
