---
name: distribution-plan
description: "GUI_Project distribution plan (2026-12-05): Builder and Player installers, shared project files, per-site data; recommended order accepted, not started"
metadata:
  node_type: memory
  type: project
  originSessionId: f2e0dd17-876f-4425-96aa-41c563478657
  modified: 2026-12-05T13:31:43.176Z
---

The user's plan, stated 2026-12-05:
1. Ship the GUI Builder as an installer.
2. Ship the Player as an installer.
3. The user or customers make projects in the Builder.
4. Projects are shared to end users.
5. Setup and usage data are created while a project is used.

The user accepted my recommended order but said "not at this moment":
1. Keep site data apart from the project, in a per-user folder (APPDATA / Application Support), seeded from the package defaults on first run. This needs a stable project id. Today data is written beside the project file (GuiSiteData.folder()).
2. Add `.guipkg` zip export and open (see [[file-extensions-decision]]).
3. Add export presets (none exist yet) and installers: Mac dmg plus signing and notarization, Windows Inno Setup. Use non-mono Godot 4.7 templates.

Also still to do: the Player refuses a newer `formatVersion`, and a kiosk/fixed-project mode is to be decided.

**Why:** installed locations are read-only, project updates must not wipe site data, and shared folders leak data (accounts.json). The repo is public, so accounts.json is never committed.

**How to apply:** start with step 1 when the user resumes this work. See [[gui-builder-project-overview]].
