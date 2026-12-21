<img src="Resources/Preview.png" width="96" alt="">

# TrackpadThumbstick

Turn a Mac trackpad into a floating left thumbstick or eight-way arrow keys. Touch anywhere to set the center, slide to move, and lift to stop. Keep a separate mouse for pointing and dragging.

The joystick in the menu bar is outlined when off and filled when on. The switch applies across apps. TrackpadThumbstick always launches off and remembers the last output you chose.

## Build and run

Use macOS 13 or newer and a recent Swift compiler from Xcode or the Command Line Tools.

```sh
git clone https://github.com/M4R5W0N6/TrackpadThumbstick.git
cd TrackpadThumbstick
make test
make install
open -a TrackpadThumbstick
```

To install only for your account, use `make install INSTALL_DIR="$HOME/Applications"`. Quit an existing copy before updating it. The build uses local ad hoc signing. After rebuilding, macOS may ask you to grant access again.

## Getting started

1. Connect a mouse and click the joystick in the menu bar.
2. Allow TrackpadThumbstick in **System Settings → Privacy & Security → Device Control and Data Access** (called **Accessibility** on earlier macOS versions). The app uses this access to filter trackpad motion and post arrow keys.
3. Choose an output and switch on TrackpadThumbstick. Use **Launch at Login** if you'd like the menu available after signing in.

| Output | Behavior |
| --- | --- |
| **Controller** (default) | Publishes a virtual Xbox left stick through [OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver/-/releases). Install it in the system or user Applications folder, grant its requested permissions, and use a version with `ojd virtual feed` support. Tested with 0.6.2. |
| **Arrow Keys** | Holds one or two arrow keys, including normal key repeat while your finger stays still. No additional driver is needed. |

The central 0.15 inches are neutral. Controller output scales smoothly up to full deflection at 1.5 inches and stays clamped beyond that. Returning to center, lifting, changing output, switching off, or quitting releases the output. Switching applications leaves the stick enabled.

## Compatibility

- A conventional USB or wireless mouse is recommended. macOS can classify other touch-sensitive pointing devices as trackpads.
- Some games require selecting the virtual controller or enabling gamepad input. Quitting disconnects the stick's virtual controller. OpenJoystickDriver manages its own service separately.
- TrackpadThumbstick runs locally. Its event tap listens for touch and pointer motion. It does not subscribe to keyboard input or store touch positions on disk.

## Development

`make` builds the app in `build/`. `make test` checks the radial mapping, direction boundaries, and key repeat lifecycle. `make icon` regenerates the app icon from Swift source.
