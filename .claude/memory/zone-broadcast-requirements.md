---
name: zone-broadcast-requirements
description: "Target PA panel (2026-12-04): 64 devices x 16 speaker zones over RS-422 daisy chain, 8 multi-source broadcasts; send-only for now"
metadata:
  type: project
---

Target screen (user's reference image, a PA/broadcast control panel): bottom area shows speaker ZONE buttons.

- 1 device = 16 zones; up to 64 devices, each addressed by device ID on an **RS-422 daisy chain**.
- **The app never talks RS-422/UART itself** (stated 2026-12-04): it connects over the network to one **main device**, which controls the peripherals. So one `devices` entry (`main`, tcp, host/port placeholders) and `$dev`/`$zone` in the command; protocol (TCP or UDP, port, message format) still unknown.
- 1 page shows 2 devices (1 x 2, 8 zones per line, zone buttons 4 cells wide for Korean names; changed 2026-12-04 from 4 devices/page); 64 devices -> 32 bank pages. Zone names via the repeat's `names` ($zoneName).
- "BROADCAST PAGES 1-8" = **다원화 방송** (multi-source broadcast): up to 8 simultaneous broadcasts, each a different source routed to its own set of outputs/zones (e.g. broadcast 1 = source 1 music -> output 1; broadcast 2 = input 2 mic -> outputs 2,3).
- 2026-12-04: implement **send only**; receive/feedback later.

Built for it on 2026-12-04: `repeat` widget (template stored once, copies generated; see docs/Package-format.md "반복 영역").

**Why:** Shapes how zone/broadcast widgets and scripts are designed.
**How to apply:** Next pieces are the broadcast-program selector (one-of-8) and START TRANSMISSION; the main device's network command format is still unknown, so the `ZONE $dev $zone $value` text in test.guipkg.json is a placeholder. See [[gui-builder-design-decisions]].
