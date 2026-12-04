---
name: git-sync-include-images
description: "When syncing with git (commit/push/pull), always include the repo's images/ folder"
metadata:
  type: feedback
---

When the user asks to sync with git, include the `gui-builder/images/` folder (moved there from the repo root on 2026-12-04) in the commit, along with any new image files in it.

**Why:** The user works on several machines (see [[user-work-machines]]); packages use those images, so they must travel with the repo. Packages store image paths relative to the package file (e.g. `images/fader_knob.png` for gui-builder/test.guipkg.json), never machine paths like `/Volumes/...`.
**How to apply:** Before committing, run `git add -A images gui-builder/images` (stages the move). If a .guipkg.json holds an absolute image path, make it relative first.
