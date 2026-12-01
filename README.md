# PadToKeys

A tiny macOS menu bar app that makes a **PS5 DualSense controller usable over Bluetooth** in games where it is detected but does nothing, by turning controller input into keyboard presses.

Built for **DELTARUNE** on Mac, but the approach works for any game that can be played with a keyboard.

> This is a temporary workaround for what looks like a macOS bug. If a macOS update fixes Bluetooth DualSense input, you no longer need it.

## Does this match your problem?

- You updated macOS, and your DualSense stopped working in some games over Bluetooth.
- macOS shows the controller as connected, and the game may even show its name, but buttons and sticks do nothing.
- **The same controller works when connected with a USB cable.**

If a USB cable fixes it, you can simply play wired. PadToKeys is for when you want to play wirelessly.

## What is going on

Over Bluetooth, the DualSense is now only sending its *extended* input report (`0x31`, 78 bytes). The standard report (`0x01`), which is what the controller's HID descriptor actually maps to buttons and axes, never arrives. As a result:

| Layer | Over Bluetooth |
|---|---|
| Bluetooth connection, raw HID reports | ✅ working (report `0x31` keeps updating) |
| HID element values (what many game engines read) | ❌ frozen, zero button changes |
| Apple's GameController framework | ✅ working (sees D-pad, sticks, buttons) |

Games that read controllers through plain HID elements (for example GameMaker games like DELTARUNE, or GLFW-based games) therefore see a controller that never moves. Over USB, the controller sends the standard report `0x01`, so those games work again.

Others have reported the same symptom with other games:

- [Project Zomboid: DualSense detected but no input over Bluetooth](https://github.com/brunoantunesc/pz-dualsense-macos-fix) (includes a game-specific GLFW patch)
- [macVC: DualSense over Bluetooth detected but buttons and axes frozen](https://github.com/gtamac/macVC/issues/7)
- [OpenEmu: PS5 controller not working on macOS 26](https://github.com/OpenEmu/OpenEmu/issues/5100)

## How PadToKeys works

PadToKeys reads the controller through Apple's GameController framework, which still works, and presses the keys the game already understands. It only does this while the target game is the frontmost app, so it never types into other apps.

Default mapping (DELTARUNE's keyboard controls):

| Controller | Key | In DELTARUNE |
|---|---|---|
| D-pad / left stick | Arrow keys | Move |
| Cross | Z | Confirm |
| Circle, Square | X | Cancel / hold to run |
| Triangle, Options | C | Menu |

It also:

- **pauses itself when the DualSense is plugged in by USB**, because then the game reads the controller directly and you would get double input;
- **never sends anything to the controller**: no lightbar, rumble or mode changes;
- **makes no network connections.**

## Requirements

- macOS 12 or later. Tested on macOS 27.2.1, Apple Silicon (M1 Pro), DualSense over Bluetooth, DELTARUNE (Mac build).
- Xcode Command Line Tools to build: `xcode-select --install`

## Build and run

```bash
./build.sh
open PadToKeys.app
```

On first launch macOS asks for **Accessibility** access. PadToKeys needs it to press keys for the game. Enable it in **System Settings → Privacy & Security → Accessibility → PadToKeys**.

A 🎮 icon appears in the menu bar. Click it to see the status and to turn it off or quit. The menu is in English, or in Russian if your Mac is set to Russian. A dot after the icon (🎮·) means it is waiting: the game is not in front, the controller is on USB, or access has not been granted yet.

To start it automatically, add `PadToKeys.app` in **System Settings → General → Login Items**.

Note: the build is signed ad hoc, so after every rebuild macOS treats it as a new app and you need to grant Accessibility access again.

## Using it with another game

The target game and the keys are set at the top of [`main.m`](main.m):

```objc
static NSString *const kTargetBundleID = @"com.tobyfox.deltarune";
static const CGKeyCode kKeyZ = 6;      // confirm
...
```

1. Find the game's bundle ID: `osascript -e 'id of app "Game Name"'`
2. Put it in `kTargetBundleID`, change the key codes and the mapping in `tick` if needed.
3. Run `./build.sh` again.

## Limitations

- The stick is digital (arrow keys are either pressed or not). There is no analog movement, camera stick or trigger pressure.
- Only works for games that can be played with a keyboard.
- If a game *does* read the controller correctly, it gets both controller and keyboard input. Only use PadToKeys for games where the controller is broken.
- The PS button still opens Apple's Games app (a macOS feature, not related to this tool).

## Why not a "real" fix?

A proper fix would be a virtual gamepad that all games see as a normal controller. macOS only allows that for apps with a special entitlement that Apple grants to approved developers. Creating one without it is refused by the kernel ("not entitled"). The real fix has to come from Apple or from the game engines, so consider filing a report with **Feedback Assistant**.

## License

MIT, see [LICENSE](LICENSE). Not affiliated with Sony, Apple or the developers of DELTARUNE.
