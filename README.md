# PadToKeys

A tiny macOS menu bar app that **turns game controller input into keyboard keys**. It was made for the **PS5 DualSense over Bluetooth**, which macOS still detects but many games can no longer read, and it works with Xbox and any other controller macOS supports.

Works with any game that can be played with a keyboard.

**[Download PadToKeys](https://github.com/mostovera/PadToKeys/releases/latest)** (.dmg, macOS 12 or later), then follow [Install](#install).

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

PadToKeys reads the controller through Apple's GameController framework, which still works, and presses keyboard keys instead. The keys go to whichever app is in front, so the controller presses keys outside games too. Quit PadToKeys from its menu when you don't want that.

You choose which key each button presses, to match the controls of your game (see [Customizing buttons](#customizing-buttons)).

It also:

- **pauses itself when the DualSense is plugged in by USB**, because then the game reads the controller directly and you would get double input;
- **never sends anything to the controller**: no lightbar, rumble or mode changes;
- **makes no network connections.**

## Requirements

- macOS 12 or later, on Apple Silicon or Intel. Tested on macOS 27.2.1, Apple Silicon (M1 Pro), DualSense over Bluetooth, with a GameMaker game. The Intel version is built from the same code but has not been tried on an Intel Mac.

## Install

1. Download **PadToKeys-1.0.dmg** from [Releases](https://github.com/mostovera/PadToKeys/releases/latest), open it and drag **PadToKeys** into **Applications**.
2. Open PadToKeys from Applications. It is not signed with a paid Apple developer account, so the first time macOS says it cannot verify the app. Close that message, open **System Settings → Privacy & Security** (on macOS 12–14: **System Preferences → Security & Privacy**), scroll down and click **Open Anyway** next to PadToKeys.
3. macOS asks for **Accessibility** access. PadToKeys needs it to press keys for the game. Enable it in **System Settings → Privacy & Security → Accessibility → PadToKeys** (**Open System Settings** in its menu opens that page). Every app that presses keys for other apps needs this, however it is installed.

A 🎮 icon appears in the menu bar. PadToKeys speaks English, Russian, German, French, Spanish, Japanese and Simplified Chinese: it uses your Mac's language if it is one of these, and English otherwise. To pick a different language just for PadToKeys, use **System Settings → General → Language & Region → Applications**.

To update, replace the app in Applications with the new version. macOS treats it as a new app, so remove PadToKeys from the Accessibility list with **−** and allow it again.

## Using it

Connect the controller over Bluetooth, open your game and play. There is nothing to pick: PadToKeys sends keys to the window that is in front.

The top of the menu shows the controller's name in bold. When PadToKeys is not working, **Not working** appears next to it and the line below says why: not connected, or connected by USB. Until access is granted, the menu only says **Permission required** and offers **Open System Settings** and **Quit**.

The 🎮 icon in the menu bar is faded while no controller is connected and at full strength once one is.

To start it automatically, add PadToKeys in **System Settings → General → Login Items**.

To uninstall, quit PadToKeys, move it from Applications to the Trash and remove it from the Accessibility list with **−**.

## Customizing buttons

Click 🎮 and choose **Settings…** (or open PadToKeys again while it's running). The window lists every DualSense control: D-pad, both sticks (each direction separately), Cross, Circle, Square, Triangle, L1/R1, L2/R2, L3/R3, Options, Create and the touchpad click.

- Press a button on the controller and its row lights up, so you can see which one is which.
- To assign a key, click the field next to a control, then press any key on the keyboard (modifiers like Shift work too). Click the field again to cancel.
- To remove a key from a control, right-click (or Control-click) its field and choose **Remove key**. **Reset to defaults** brings back the default layout.

Several controls can share a key. The mapping is saved automatically.

### Xbox and other controllers

PadToKeys reads any controller macOS supports, not only the DualSense. **Controller type** at the top of the window picks the button names:

- **Automatic** (default): follows the connected controller. An Xbox controller shows Xbox names, anything else shows PlayStation names.
- **PlayStation** or **Xbox**: set by hand.

With Xbox names the window shows A, B, X, Y, LB/RB, LT/RT, LS/RS, View and Menu, and hides the touchpad row. Keys are tied to the button's position, so switching keeps your mapping: A = Cross, B = Circle, X = Square, Y = Triangle.

## Limitations

- Sticks and triggers are digital (a key is either pressed or not). There is no analog movement, mouse-look or trigger pressure.
- One key layout for everything (no per-game profiles yet).
- Only works for games that can be played with a keyboard.
- Keys go to any app in front, not only games. Quit PadToKeys when you are not playing.
- If a game *does* read the controller correctly, it gets both controller and keyboard input. Quit PadToKeys while playing it. Xbox controllers are not affected by the DualSense Bluetooth problem, so most games already read them directly.
- The PS button still opens Apple's Games app (a macOS feature, not related to this tool).

## Why not a "real" fix?

A proper fix would be a virtual gamepad that all games see as a normal controller. macOS only allows that for apps with a special entitlement that Apple grants to approved developers. Creating one without it is refused by the kernel ("not entitled"). The real fix has to come from Apple or from the game engines, so consider filing a report with **Feedback Assistant**.

## Build from source

Needs Xcode Command Line Tools: `xcode-select --install`

```bash
bash build.sh
open PadToKeys.app
```

The build is signed ad hoc, so after every rebuild macOS treats it as a new app and you need to grant Accessibility access again.

## License

MIT, see [LICENSE](LICENSE). Not affiliated with Sony or Apple.
