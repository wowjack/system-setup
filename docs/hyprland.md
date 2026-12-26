# Hyprland session

An optional session next to GNOME (`local.desktop.hyprland.enable`), chosen on the
login screen.

Keybindings follow GNOME's defaults where an equivalent exists:

| Keys | Action |
| --- | --- |
| Super (tap), Super+A | App launcher (fuzzel) |
| Ctrl+Alt+T / Super+E | Terminal (GNOME Console) / Files |
| Super+L | Lock screen |
| Ctrl+Alt+Delete, ⏻ in the top bar | Lock / log out / suspend / restart / power off |
| Print / Shift+Print | Screenshot of an area / of the screen, saved to ~/Pictures/Screenshots and copied |
| Alt+F4 | Close window |
| Super+Up / Super+Down / Alt+F10 | Maximize / restore / toggle maximize |
| Super+Left / Super+Right | Move window within the tiling layout |
| Super+F | Toggle floating for a window (Hyprland-specific) |
| Alt+Tab, Super+Tab (+Shift) | Switch windows |
| Super+Page Up/Down, Ctrl+Alt+Left/Right | Previous/next workspace |
| Super+Shift+Page Up/Down | Move window to previous/next workspace |
| Super+1…9 / Super+Shift+1…9 | Go to / move window to workspace N |
| Super+drag / Super+right-drag | Move / resize window |

The top bar's network, Bluetooth and volume items open the matching GNOME
Settings panel. The screen locks after 5 minutes idle and turns off 30 seconds
later. Customise it all in `modules/features/desktop/hyprland/home.nix`; Hyprland's Lua API is
documented at <https://wiki.hypr.land/>.

## Known problems

- Clicking Waybar's workspace buttons didn't work with Waybar 0.15, which didn't
  support Hyprland's Lua config. Waybar 0.16, now installed, has code for it,
  but it hasn't been tried yet.
- Having a dedicated gpu and iGPU sometimes confuses hyprland. If this happens, either
  disable the iGPU or point Hyprland at the right card
- Releasing Super after Super+scroll or Super+click sometimes opens the
  launcher as if Super had been tapped (Super+<key> doesn't). It happened in 1
  of 3 runs of a VM test that pressed real keys; the cause wasn't found, and
  the Hyprland session is unfinished for now.
