---
name: file-extensions-decision
description: "GUI_Project file extensions decided 2026-12-05: .guiproj = JSON project file, .guipkg = zip package with folders"
metadata:
  node_type: memory
  type: project
  originSessionId: f2e0dd17-876f-4425-96aa-41c563478657
  modified: 2026-12-05T13:31:43.073Z
---

Decided 2026-12-05 by the user:
- **`.guiproj`**: the project file itself (JSON). Replaces `.guipkg.json` (e.g. `test.guipkg.json` → `test.guiproj`).
- **`.guipkg`**: the zipped package (project + images/ + data/ folders) for distribution.

**Why:** the user wanted a non-.json extension. I advised against `.proj` because MSBuild/Visual Studio uses it on Windows, so double-click file associations would clash.

**How to apply:** done 2026-12-05. The builder (PROJECT_EXT, FILE_FILTER) and the player open `*.guiproj` and old `*.guipkg.json` files; saving writes `.guiproj`. The test project is now `gui-builder/test.guiproj`. Use the new extension for new files. The loader reads by content, not extension. This is part of the distribution plan; see [[distribution-plan]] and [[gui-builder-project-overview]].
