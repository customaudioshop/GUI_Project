---
name: feedback-git-push-main
description: "GUI_Project — commit and push straight to main (no feature branch), and include gui-builder/test.guipkg.json"
metadata:
  node_type: memory
  type: feedback
  originSessionId: f2e0dd17-876f-4425-96aa-41c563478657
  modified: 2026-12-04T13:54:08.126Z
---

When asked to commit/push in GUI_Project, commit on **main** and push main directly; do not create a feature branch. Include the test project `gui-builder/test.guipkg.json` in commits when it has changed.

**Why:** 2026-12-04 the user asked for a re-push to main after I pushed to a branch, and asked that the test project be included. It is a solo project; history is linear on main.

**How to apply:** `git add` the changed files plus `gui-builder/test.guipkg.json`, commit on main, `git push origin main`. Also stage `gui-builder/images/` per [[git-sync-include-images]]. See [[gui-builder-project-overview]].
