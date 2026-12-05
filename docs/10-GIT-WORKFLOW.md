# Git and first GitHub publication

The initial publication used a reviewed 365-file allowlist and commit `aa8fc15c12f78e57f7d87acd99b2c7433a2053e0`. `origin` points to `https://github.com/EY-J/K-OKE.git`. The owner explicitly authorized the active Platinum catalog and K-OKE branding for distribution; historical screenshots remain subject to the two-image allowlist. No license has been selected, so do not describe this repository as open source. See [the publication report](110-PHASE-11F3-GITHUB-PUBLICATION.md).

## Prepare your workstation

Install [Git for Windows](https://git-scm.com/install/win) and optionally [VS Code](https://code.visualstudio.com/docs/setup/windows). Open the K-OKE root, run `git status`, and read [developer setup](09-DEVELOPER-SETUP.md). The intended remote is `https://github.com/EY-J/K-OKE.git`; inspect its actual branch and commit history again before pushing.

## Make a small, reviewable change

```powershell
git status --short
git switch -c <FEATURE_BRANCH>            # after the initial baseline exists
git add -- <REVIEWED_FILE_1> <REVIEWED_FILE_2>
git diff --cached --name-only
git diff --cached --check
git diff --cached
git commit -m "Describe the change"
```

`git add` stages selected files; `git commit` records that reviewed snapshot locally. Use `git diff` before staging and `git diff --cached` after. Do **not** use a blanket `git add .`: the screenshot inventory excludes 228 historical captures, and the old v1 catalog and source PDF are omitted. If a file should be removed from staging without deleting it, use `git restore --staged -- <PATH>`.

Configure a **local** author identity only when the repository owner supplies it:

```powershell
git config --local user.name "<YOUR NAME>"
git config --local user.email "<YOUR EMAIL>"
```

## Protect secrets before the first commit

Check `.gitignore`, `git status --short --ignored`, and the staged file names. Keep JKS/keystores, DPAPI password files, `.env` keys, `local.properties`, APK/AAB outputs, Gradle/Flutter caches, owner PINs and live QR payloads out of Git. The production keystores and encrypted passwords live outside this repository. Review every screenshot for QR/PIN, participant identity and obsolete UI before staging. A clean filename is not proof that a binary image is safe.

## Publish only after review

The owner explicitly authorized catalog and K-OKE branding distribution for this project. Review an explicit candidate baseline and the existing remote URL **before** pushing. Do not assume this grants rights to unrelated third-party music, lyrics, imagery or a general source-code license. Example commands after all checks pass:

```powershell
git remote -v
git push -u origin main
```

For later work, `git pull --ff-only` updates a clean branch when possible; if it cannot fast-forward, inspect the divergent commits instead of forcing. Resolve a conflict by editing the marked files, reviewing the result, staging only resolved paths, and committing. Never use `git clean`, `git reset --hard`, force-push, or overwrite local credential files as a routine fix. K-OKE updates are maintained by the project owner.
