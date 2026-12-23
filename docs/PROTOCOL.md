# RETRO NANO HID protocol notes

Verified on a FiiO SnowSky RETRO NANO on firmware 6.7 (USB ID `0A12:4007`,
a generic CSR id), December 2026. Frames and command ids follow the shared
FiiO HID command set documented in `ethanbarclay/fiioctl` (docs/PROTOCOL.md);
this file records only what this unit confirmed or refused.

## Transport

- The device exposes two HID interfaces. Control traffic goes over the
  vendor-defined one, usage page `0xFF00` (the other is Consumer Control
  `0x000C` and answers nothing).
- Report id **7**, 65 bytes on the wire (report id + 64 payload bytes).
- Frame layout, per the fiioctl documentation:
  `[hdr0, hdr1, 0x00, 0x00, cmd, len, *data, 0x00, 0xEE]`, header `AA 0A` for
  SET and `BB 0B` for GET. Replies start with the report id, then `BB 0B`,
  a rolling sequence byte, then `cmd, len, *data, 0xEE`.
- SET commands get **no reply** on this model. Every write is therefore
  confirmed by a GET readback, which is what the CLI does.

## Behaviour observed on this unit

| cmd | name | over USB |
|---:|---|---|
| 1, 2 | volume-max, volume | no reply |
| 4 | filter | no reply |
| 7 | balance | no reply |
| 11 | firmware | no reply |
| 21 | PEQ band | works, read and write |
| 22 | eq-preset | works, read and write |
| 23 | eq-gain (preamp) | works, read and write |
| 24 | eq-count | answers 10 |
| 26 | eq-switch | no reply |
| 48 | preset name | no reply |

So EQ is the whole USB surface; the device settings (volume, balance, DRE,
multipoint) are reachable only from the FiiO Control app over Bluetooth,
which matches what Contour (contoureq.app) measured on this model.

## EQ details

- Ten bands, factory spacing 32 / 64 / 125 / 250 / 500 / 1000 / 2000 / 4000 /
  8000 / 16000 Hz, all PEAK, Q 0.71, gain 0.
- Band payload (cmd 21): `[index, gain*10 (s16 BE), freq Hz (u16 BE),
  q*100 (u16 BE), filterType]`, filter types 0-6 = PEAK, LOW_SHELF,
  HIGH_SHELF, BAND_PASS, LOW_PASS, HIGH_PASS, ALL_PASS. Q is refused outside
  0.25-8 (falls back to 0.71); BAND_PASS plays flat, so neither is offered.
- Preamp (cmd 23) keeps whole dB only. Round AutoEQ preamps **down** (floor
  toward -inf) so a -6.6 dB profile stores as -7, never -6.
- Presets read `0xA0`-`0xA2` for USER1-3 (per Contour's record). Values for
  the stock voicings are not mapped here.
- Slot names (cmd 48) do not answer over USB, so display names live in the
  plugin settings.

## Re-enumeration

Writing the preamp (cmd 23) is followed by a brief interface reset: the next
read or write can fail with EPIPE or PermissionError as the hidraw nodes
re-number. The CLI handles this by rescanning `/sys/class/hidraw`, opening
any accessible RETRO NANO node, and retrying the command once. Slot names
and commands pace 100 ms apart; bursts faster than that drop writes.

## Not in scope

Firmware flashing: intentionally not implemented; a dropped chunk there is
not recoverable from software.
