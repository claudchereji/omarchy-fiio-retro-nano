# FiiO Retro Nano (Omarchy plugin)

Control a FiiO SnowSky RETRO NANO Bluetooth DAC/amp from the Omarchy bar over
USB. It shows up as a small equalizer icon in the top bar; click it and you
get:

- **EQ slots** — the RETRO NANO holds three of your own EQs (USER1-3). Pick
  which one is active from the dropdown, give the slots names you recognize,
  and the same EQ follows the dongle to every device and every app, even
  unplugged.
- **A ten-band parametric EQ editor** — each band gets a frequency, a gain
  of ±12 dB, a sharpness (Q), and a shape (peak, low/high shelf, low/high
  pass, all pass). You drag bars on a response graph or use the sliders, and
  every change is stored on the RETRO NANO itself and confirmed by reading it
  back, so what the panel shows is what the device plays.
- **Preamp** — a global gain for the active slot, so a boost-heavy EQ can
  keep its headroom.
- **AutoEQ import** — load a `ParametricEQ.txt` from autoeq.app (measured
  corrections for thousands of headphones) into the active slot in one click.
- **Reset** — flatten the active slot with a double-click-to-confirm button.

No root, no dependencies; the helper is a single Python 3 script that speaks
the FiiO shared HID command set over the device's vendor hidraw interface
(report id 7), verified on a unit on firmware 6.7.

![Panel](docs/panel.png)
![EQ editor](docs/eq-editor.png)

Derived from the FiiO K17 plugin by homelabsealinsideout (MIT); the transport
and protocol handling are new. See `docs/PROTOCOL.md` for the wire details
measured on this model.

## What it does

- **EQ slots**: select USER1, USER2 or USER3. The slot keeps its EQ on every
  device and every app, and survives unplugging. Display names for the slots
  are set in the plugin settings.
- **Parametric EQ**: ten bands, gain ±12 dB, Q 0.25-8, 20 Hz-20 kHz, filter
  types peak, low shelf, high shelf, low pass, high pass, all pass (band pass
  plays flat on this hardware and is hidden). Graph with click-to-select and
  drag-to-set gain.
- **Preamp**: the global EQ gain, whole dB, rounded down so AutoEQ headroom
  is never lost.
- **Import AutoEQ**: loads a `ParametricEQ.txt` from autoeq.app into the
  active slot. Notch and band-pass filters are skipped and counted.
- **Reset**: flatten the active slot.

## What it cannot do

Volume, balance, DRE and the other device settings answer nothing over USB on
the RETRO NANO; use the FiiO Control app on a phone over Bluetooth for those.
The EQ itself is the full USB surface of this model.

## Install

1. Put the plugin folder in `~/.config/omarchy/plugins/` (or install it from
   the plugin marketplace when listed) and add the widget to the bar:
   `omarchy bar put io.github.claudchereji.retro-nano --section right`
2. Grant hidraw access so the plugin can talk to the device without root:

   ```
   sudo cp ~/.config/omarchy/plugins/io.github.claudchereji.retro-nano/udev/70-retro-nano.rules /etc/udev/rules.d/
   sudo udevadm control --reload
   ```

   then unplug and replug the RETRO NANO.
3. Plug the RETRO NANO into USB (in Bluetooth mode it leaves the USB bus, and
   the widget dims). The panel tells you when the udev rule is missing.

## CLI

`bin/retro-nano` works standalone as well:

```
retro-nano status               JSON status: connected, hidraw, preset, error
retro-nano bands                JSON bands of the active slot
retro-nano setband INDEX JSON   write one band, verify by readback
retro-nano setbands JSON        write all bands, verify by readback
retro-nano preamp DB            write the EQ global gain (whole dB, rounds down)
retro-nano preset [CODE]        get or select a slot (0xA0 USER1, 0xA1 USER2, 0xA2 USER3)
retro-nano reset                flatten the active slot
retro-nano autoeq FILE          apply an AutoEQ ParametricEQ.txt to the active slot
```

Writes are confirmed by readback; a command exits 0 only when the device
reports the new state.

## Removal

```
omarchy bar remove io.github.claudchereji.retro-nano
rm -rf ~/.config/omarchy/plugins/io.github.claudchereji.retro-nano
```

and optionally delete `/etc/udev/rules.d/70-retro-nano.rules`. Removing the
plugin does not change anything stored on the device: EQ slots keep their
bands on the RETRO NANO itself.

## Key bindings (optional)

```
hyprctl bind = , F9, global, io.github.claudchereji.retro-nano:toggle
```

or in `~/.config/hypr/hyprland.conf`. IPC targets: `open`, `close`, `toggle`,
`settings`, `editEq`, `refresh`, and `set KEY VALUE` for settings keys.
