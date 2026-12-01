# PadToKeys

A tiny macOS menu bar app that makes a **PS5 DualSense controller usable over Bluetooth** in games where it is detected but does nothing, by turning controller input into keyboard presses.

Works with any game that can be played with a keyboard. You pick the games from the menu.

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

Games whose engines read controllers through plain HID elements (for example GameMaker or GLFW-based games) therefore see a controller that never moves. Over USB, the controller sends the standard report `0x01`, so those games work again.

## How PadToKeys works

PadToKeys reads the controller through Apple's GameController framework, which still works, and presses keyboard keys instead. It only does this while one of the games you picked is the frontmost app, so it never types into other apps.

Default mapping (arrows + Z/X/C, a layout many indie games use):

| Controller | Key | Usually |
|---|---|---|
| D-pad / left stick | Arrow keys | Move |
| Cross | Z | Confirm |
| Circle, Square | X | Cancel |
| Triangle, Options | C | Menu |

It also:

- **pauses itself when the DualSense is plugged in by USB**, because then the game reads the controller directly and you would get double input;
- **never sends anything to the controller**: no lightbar, rumble or mode changes;
- **makes no network connections.**

## Requirements

- macOS 12 or later. Tested on macOS 27.2.1, Apple Silicon (M1 Pro), DualSense over Bluetooth, with a GameMaker game.
- Xcode Command Line Tools to build: `xcode-select --install`

## Build and run

```bash
./build.sh
open PadToKeys.app
```

On first launch macOS asks for **Accessibility** access. PadToKeys needs it to press keys for the game. Enable it in **System Settings → Privacy & Security → Accessibility → PadToKeys**.

A 🎮 icon appears in the menu bar. The menu is in English, or in Russian if your Mac is set to Russian.

## Choosing games

1. Open your game so it is the frontmost window.
2. Click 🎮 in the menu bar and choose **Use with “Game Name”**. A checkmark means it is on.

Do the same again to turn a game off. You can add as many games as you like.

The menu also shows the status and lets you turn PadToKeys off or quit. A dot after the icon (🎮·) means it is waiting: no selected game is in front, the controller is on USB, or access has not been granted yet.

To start it automatically, add `PadToKeys.app` in **System Settings → General → Login Items**.

Note: the build is signed ad hoc, so after every rebuild macOS treats it as a new app and you need to grant Accessibility access again.

## Changing the keys

The keys are set at the top of [`main.m`](main.m), and the button mapping is in `tick`. Key codes are macOS virtual key codes. Run `./build.sh` again after changing them.

## Limitations

- The stick is digital (arrow keys are either pressed or not). There is no analog movement, camera stick or trigger pressure.
- Only works for games that can be played with a keyboard.
- If a game *does* read the controller correctly, it gets both controller and keyboard input. Only pick games where the controller is broken.
- The PS button still opens Apple's Games app (a macOS feature, not related to this tool).

## Why not a "real" fix?

A proper fix would be a virtual gamepad that all games see as a normal controller. macOS only allows that for apps with a special entitlement that Apple grants to approved developers. Creating one without it is refused by the kernel ("not entitled"). The real fix has to come from Apple or from the game engines, so consider filing a report with **Feedback Assistant**.

## License

MIT, see [LICENSE](LICENSE). Not affiliated with Sony or Apple.
