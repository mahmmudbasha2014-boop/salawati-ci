#!/bin/bash
set +e
if [ "$0" != "/tmp/cleanup.sh" ]; then cp "$0" /tmp/cleanup.sh; exec bash /tmp/cleanup.sh; fi
cd "$GITHUB_WORKSPACE" 2>/dev/null || cd /home/runner/work/salawati-ci/salawati-ci
git config user.email ci@example.com
git config user.name ci
for f in 1-9-test27.sh 1-test27.sh 6-test27.sh 1-test28.sh 2-9-test28.sh 4-0-test25p.sh 5-test25p.sh 10-test25r.sh 2-test26.sh 7-test25q.sh 6-0-test25q.sh 0-test25q.sh 2-0-test25q.sh 1-0-test25q.sh 3-0-test25q.sh 1-0-test25p.sh 1-salawati-2.6.apk 4-salawati-2.5-ci.apk 9-salawati-2.5b.apk 2-12-emu12.yml 4-13-emu13.yml; do
  git rm -q --ignore-unmatch "$f"
done
for d in out out3 out4 out5 out6 out7 out8 out9 out10 out11 out13 out15; do
  git rm -rq --ignore-unmatch "$d"
done
printf 'out*/\n' > .gitignore
cat > README.md <<'RD'
# salawati-ci

Test harness for the Salawati (صلواتي) Android app. No app source, no keys, no tokens here.

- `test.sh` - the emulator test. Downloads the build under test from a public link, checks its
  sha256, installs it on an Android 13 emulator, and records what the protection screen and the
  diagnostics screen report (permissions state, the alarm the system holds, the copied report).
- `.github/workflows/1-emu5.yml` - manual run (workflow_dispatch). Runs `test.sh`, then commits
  `result.txt` and the screenshots to `out5/` (git-ignored, kept as run artifacts).

Run it: Actions -> emu5 -> Run workflow.
RD
git add README.md .gitignore test.sh
git add -A
git commit -q -m "tidy: one test script, README, gitignore; drop old builds, old runs and one-off scripts"
git push -q
echo "== TIDY_RESULT"
git log --oneline -1
echo "-- tracked files now:"
git ls-files | head -30
echo "-- still present in the working tree that should be gone:"
ls 1-9-test27.sh 1-salawati-2.6.apk 2-12-emu12.yml 2>&1 | head -5
