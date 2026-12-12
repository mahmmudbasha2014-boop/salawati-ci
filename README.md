# salawati-ci

Test harness for the Salawati (صلواتي) Android app. No app source, no keys, no tokens here.

- `test.sh` - the emulator test. Downloads the build under test from a public link, checks its
  sha256, installs it on an Android 13 emulator, and records what the protection screen and the
  diagnostics screen report (permissions state, the alarm the system holds, the copied report).
- `.github/workflows/1-emu5.yml` - manual run (workflow_dispatch). Runs `test.sh`, then commits
  `result.txt` and the screenshots to `out5/` (git-ignored, kept as run artifacts).

Run it: Actions -> emu5 -> Run workflow.
