# MacBook Saturation control

## ⬇️ Install MacBook Saturation control — version 1.1.0

```bash
omarchy plugin add https://github.com/RobbieUK1/macbook-saturation-control.git --enable
```

![The panel, with an on/off switch and the saturation and brightness sliders](preview.png)

Richer colour for a laptop's built-in screen on Omarchy, with saturation and brightness sliders in the bar. Made for MacBooks, whose screens can look dull next to macOS or a vivid external monitor.

## Use

- **Click** the drop icon for the panel: an on/off switch, **Saturation** and **Brightness**.
- **Right-click** the icon to switch the colour boost on or off.
- **Scroll** on the icon to change the saturation.
- In the panel, the arrow keys (or h/j/k/l) move between rows and change them, and Esc closes it.

Saturation runs from +25% to +100%. Shadows deepen along with it up to +65%, and stay there above that. Greys stay grey. Around +60% suits a MacBook Pro; go higher if your screen looks duller. Brightness is the screen's real backlight, the same one the brightness keys change.

## Good to know

- Only the built-in screen changes. External monitors are left alone.
- Screenshots and recordings do not show the effect.
- It does not work while the built-in screen is in HDR mode.
- Hyprland has one screen shader slot. If you already use a screen shader, this replaces it while switched on and puts it back when switched off.
- The effect is drawn on the GPU for every frame. Its effect on battery life has not been measured.
- Your Hyprland config is not edited. The setting is kept in `~/.local/state/macbook-saturation-control/` and applied again at login and after a theme switch.

## Requirements

- Omarchy 4 with the Lua Hyprland config (`hyprctl eval`)
- `jq` and `brightnessctl`, which Omarchy includes

It needs no administrator rights and makes no network connections.

**Tested on one machine only:** a MacBook Pro 16-inch (M1 Max) with two external monitors, Omarchy 4.6.3 and Hyprland 0.57.2. It looks for the built-in screen and its backlight by itself, so other MacBooks and laptops should work, but nobody has checked yet. Reports are welcome in the issues.

## Update

```bash
omarchy plugin update io.github.robbieuk1.macbook-saturation-control
```

## Remove

```bash
~/.config/omarchy/plugins/io.github.robbieuk1.macbook-saturation-control/saturation.sh off
omarchy plugin remove io.github.robbieuk1.macbook-saturation-control
rm -rf ~/.local/state/macbook-saturation-control
```

The first command puts the screen's normal colours back, and the last deletes the saved setting. Brightness stays where you left it.

## Licence

[MIT](LICENSE)
