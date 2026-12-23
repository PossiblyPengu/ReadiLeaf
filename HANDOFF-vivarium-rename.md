# Handoff: the Vivarium Reader rename (personal app)

Written 2026-12-21 for the model taking over. The user is Andrew's account (PossiblyPengu on GitHub). Talk to them
plainly and briefly; they're on a phone in the Claude app and read the end of each message.

**This file is committed on the work branch only so it isn't lost. `git rm HANDOFF-vivarium-rename.md` before the app branch goes to `main`.**

## STATUS 2026-12-23: read this first (it supersedes "State right now", "Next steps" and "Cutover plan" below)

The user pushed everything to `main` themselves on 21-22 Dec; I (the assistant) never pushed `main`. Verified on that date:
- **On main in all four repos.** App `main` = `1b29850` (contains `1fca269`, the rename); BookMaster `0706d27`, Kindred
  `99dc193` and Quest Log `02d5587` contain my commits. The work branch was deleted on the remote after merging
  (BookMaster, Kindred and Quest Log still have theirs). The handoff is not on `main`; keep it that way.
- **App is live:** iOS IPA build green on `1b29850`, release `v2.20.608`, and `vivarium-personal.pages.dev` serves
  `update.json` and `flarestore.json` (both redirect to GitHub release assets). The site's bridge to BookMaster works
  (an invalid link code returned 400 "Invalid code", not 401/503), so `VIVARIUM_SECRET` is set and matches.
- **The user changed my plan after merging:** commit `a16147f` put the bundle ID back to
  `io.github.possiblypengu.readileaf` (the re-signing certificate's App ID), and `088ee54` set the home-screen name to
  "Vivarium". So installs **update in place**; the backup/restore migration advice above no longer applies.
  The URL scheme is still `vivarium-personal://` and the Info.plist identifiers still use `...vivarium.personal.*`.
- **Deploys moved:** the user now ships from Cloudflare's own git build (commits `3d692e8`, `af9c6a9`, `0f55110`):
  CI checks run there, not in Actions; `deploy-cloudflare.yml` is kept only for a manual redeploy.

**Update, later on 2026-12-23 ("Fix all", then a correction from the user):**
- BookMaster `main` is now `9cb59c1` (formatting-only fix; the Cloudflare build of `0706d27` had failed `format:check`
  on two test files). Cloudflare deployed it ("Deployed successfully"); `/api/vivarium/chat-react`, `chat-typing` and
  the old `/api/readileaf/chat-react` now answer 401 instead of 404, and the app site's bridge answers 400 for an empty body.
- **Problem 1 below (orphaned Keychain items, `ReadiLeaf/Voices` and `ReadiLeaf/Fonts` folders, the "ReadiLeaf Backups"
  Drive folder and `readileaf-backup-` files) is deliberately NOT being fixed.** The user said: "We dont need to add
  ReadiLeaf to Vivarium migration to the app. It's personal use only and in testing." So no migration code goes into the
  app; after the in-place update the user signs in again where asked. Do not offer it again.
- **Problem 2 (migration 0038) is still unconfirmed, and checking it from here is blocked.** A one-off, branch-only
  workflow (run `51327736427`) never started: "The job was not started because an Actions budget is preventing further
  use" (BookMaster is private). I deleted that workflow again from the branch. The same block stops the weekly Backup
  workflow (last good backup 21 Dec 09:28 UTC; the next scheduled one is Mon 28 Dec). The user has to run, on their
  machine: `npx wrangler d1 migrations list bookmaster-db --remote`, and `npm run db:migrate:remote` if 0038 is pending
  (or raise the Actions budget and re-run Backup). D1 Time Travel covers the last 30 days meanwhile.
- The app work branch now has `main` merged in (merge `c3d1c72`); it holds no code changes beyond what is on main, plus
  this handoff, which must be removed before the branch goes to main.

**Open problems found (the user has been told):**
1. **Saved sign-ins are orphaned by the in-place update (accepted, see above).** All Keychain service names in the app are
   `io.github.possiblypengu.vivarium.personal.*` (`BMKeychain` in `BookMasterModels.swift`, `GoogleAuth.swift`,
   `HardcoverClient.swift`, `OPDSBrowser.swift`, `BMQuestLogChat.swift`), and nothing falls back to the old
   `io.github.possiblypengu.readileaf.*` entries the previous build wrote. After updating, Google Drive, the BookMaster
   device key (BookMaster requires it, so sync stops until re-link), the Hardcover token, OPDS logins and the Quest Log
   chat key will look signed out. The old items are still on the phone. Proposed fix: on first launch read each old
   service, write it under the new one, then delete the old (or simply point the constants back at the old names).
   Offer it on a branch; do not push `main` without the user's explicit yes.
2. **BookMaster migration 0038 is unconfirmed.** The one-off `vivarium-cutover` run (`50832134845`) failed at its first
   step because BookMaster's repo has no `CLOUDFLARE_API_TOKEN` secret, so the project, secret, deploy and migration
   steps never ran. The user then removed the workflow and `__migrate.js` (`96bf80e`). Whether 0038
   (`readileaf_keys` renamed to `vivarium_keys`, plus the app-name rows) was applied some other way is unknown. If not,
   linking a device and the device-key check will error. Check: `npx wrangler d1 migrations list bookmaster-db --remote`,
   then `npm run db:migrate:remote` if 0038 is pending.
3. GitHub Pages looked still on (a "pages build and deployment" run on 22 Dec); the user was told how to turn it off.

Everything below is the original 2026-12-21 plan, kept for the details (names, toolchain, what was left as-is).

## Standing rules (do not break)

- **Never push to `main` without an explicit "Yes" / "Push to main" from the user, every time.** Branch pushes are
  always fine. When asking, end the message with the question in its own paragraph, naming the action plainly.
- "Green" means the iOS IPA build plus the checks (`Checks/bookmaster/run.sh data`, lint, tests). Don't wait for the
  ios-sim photos before a main push, but read them when they land and report failures.
- Don't push to a ref while a run the user is waiting on is in progress: the workflows cancel older runs on the same ref.
- No model identifiers in commits, code or PRs. Commit footer (use exactly):
  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01S8WzwSFD5XxppKFtjmJhvw
  ```
  (A later system reminder names Sonnet 5.5 in the footer; follow whatever reminder is newest, but never name a model
  anywhere else.)
- Never put the user's email or personal details into external requests.
- Memory note `feedback_main_push_gate.md` holds the main-push rule above.
- "Personal version only": the user said "Let's focus only on the personal one now". Another chat owns the App Store
  copy (Vivarium Reader, repo PossiblyPengu/ReadiLeaf-Live, session `session_01S8WzwReR4JjW18jhsfGgQz`). Don't relay its
  updates unless asked.

## What the user asked

"We need to change the name of this app fully. Everything named needs to change. Vivarium Reader". Their answers:
- Bundle ID: "Change everything to Vivarium" (free text). I chose distinct personal IDs so it can't clash with the
  App Store copy: bundle `io.github.possiblypengu.vivarium.personal`, scheme `vivarium-personal://`, Pages project
  `vivarium-personal` (vivarium-personal.pages.dev). **Tell the user this and offer plain `.vivarium` if they prefer.**
- Repo and site: "Rename both" → repo becomes `PossiblyPengu/Vivarium-Reader`.
- Other sites: "Yes, all three" → BookMaster, Kindred, Quest Log wording and links change.

## State right now (all work committed AND pushed to branch `claude/sleepy-wright-cfnmji`; nothing is on main)

| Repo (local path) | Branch tip | What it holds |
|---|---|---|
| App (`/home/user/readileaf`, GitHub repo now PossiblyPengu/Vivarium-Reader) | `0daf78e` (rename `1fca269` + the user's own doc-only commit `c5d58e1` + this handoff `a560d0e`, merged) | Full rename: 354 files, `ReadiLeaf/`→`Vivarium/`, xcodeproj regenerated, bundle/scheme/IDs, site functions, docs, CI |
| BookMaster (`/home/user/BookMaster`) | `182241b` | Bridge/secret/route/link/embed names → vivarium, with legacy fallbacks; migration 0038; one-off `vivarium-cutover.yml` workflow; `functions/api/__migrate.js` door |
| Kindred (`/home/user/Kindred`) | `01eedd4` | 3 wording changes; `shared.json` hashes re-recorded (identical in BookMaster) |
| Quest Log (`/home/user/quest-log`) | `a8d4d6a` | Comment-only changes |

Gates passed locally: app `Checks/bookmaster/run.sh data` 3051/3051, `npm run lint`, `npm test` (39), `version:check`,
`swiftc -parse` on all 300 touched Swift files; BookMaster typecheck/lint/format/tests (1119 pass, 1 skipped) and
`npm run shared`; Kindred `npm run check` + format (232 pass); Quest Log tests (153) + lint.

**Build result (updated 2026-12-21 ~17:20 UTC): both finished green for `1fca269`; the later commits only add docstrings, a test comment and this file, and CI for `0daf78e` hasn't been checked.** Run `50824828979` (iOS IPA)
succeeded, so the full Swift compile is clean with no warnings, and run `50824829658` (iOS Simulator) succeeded; its
photos (54a reading, 54c player; 54b detail was fine on the earlier run) show the app working under the new name with
no crash. Step 1 below is therefore done. The `publish` job is skipped on branches, as normal. The IPA build is the only full Swift compile, and warnings fail it. A background watcher
(`by3ztv0w2`) writes completion lines to
`/tmp/claude-0/-home-user/f1b863f5-33b7-503a-abd5-13432270f9a8/tasks/by3ztv0w2.output`. No BookMaster/Kindred/Quest Log
branch CI runs were listed on their branches (their CI triggers on main pushes and PRs only).

Earlier fix, already on the branch (`dda9338`): the blank book-page photo. Confirmed fixed: run `50818333271`'s
`54b-detail.png` shows the Book Info screen.

## Next steps, in order

1. ~~Wait for run `50824828979` (iOS IPA).~~ Done, green. (If a later push fails, read the log (`gh api repos/PossiblyPengu/readileaf/actions/runs/<id>/jobs`, then the failed
   step's log). Likely suspects: a path or name the sed-style rename missed in a workflow, `-scheme Vivarium`,
   `Payload/Vivarium.app/Vivarium`, the cache key `ios-packages-v3-`, or a Swift warning. Fix on the branch, push
   (non-force: `git -c push.negotiate=true push -q origin HEAD:claude/sleepy-wright-cfnmji`, verify with `git ls-remote`).
   Then read the sim photos (download artifact `simulator-screens-voices`) and report any problems.)
2. **Report to the user** (short): the IDs chosen (offer plain `io.github.possiblypengu.vivarium`), what's left on
   the branches, and the manual steps below. Don't push to main on your own.
3. **Ask the user** (end of message, own paragraph) for approval to push **BookMaster main first**, then the app.
   Order matters, see "Cutover plan".
4. After they approve and it's live, tell them how to move their data (below).

## Cutover plan (order matters)

1. **BookMaster → main** (needs user "Yes"). Its CI runs. Pushing `.github/workflows/vivarium-cutover.yml` to main
   triggers that workflow (path filter), which: runs the checks; makes the `vivarium-personal` Pages project if missing;
   puts a fresh `VIVARIUM_SECRET` on `vivarium-personal` and `bookmaster` (only if vivarium-personal has none yet);
   sets a one-off `MIGRATE_KEY` on bookmaster; runs `npm run deploy`; polls `/api/__migrate` for 403; POSTs with the key
   to run migration 0038 (renames app/source values and the `readileaf_keys` table); removes the key. It uses the
   repo's `CLOUDFLARE_API_TOKEN` / `CLOUDFLARE_ACCOUNT_ID` secrets. BookMaster's normal Deploy is manual-only.
   Check the run log; if the Cloudflare PATCH is refused, report it.
2. **App repo → main** (needs user "Yes"). **The GitHub repo is already renamed to `PossiblyPengu/Vivarium-Reader`**
   (a branch push on 2026-12-21 printed "This repository moved"), which `_redirects`, the feed, the store source and
   release links need. This session's `gh api` access still works only under the OLD name (`repos/PossiblyPengu/readileaf/...`;
   the new name returns 403 "not enabled for this session"), and the `origin` remote still uses the old URL, which
   GitHub redirects. Don't "fix" the remote unless pushes stop working; if they do, `add_repo` for the new name. Main's CI
   builds the IPA, publishes the `ios-latest` release (IPA + `update.json` + `altstore.json`), and the Deploy workflow
   creates the Pages project if missing and deploys `docs/` + `functions/` to `vivarium-personal`.
3. **Legacy compatibility (deliberate, temporary):** BookMaster still answers the old `/api/readileaf/*` paths,
   accepts `READILEAF_SECRET` / `READILEAF_REQUIRE_KEY`, `/link/readileaf`, `?in=readileaf`, the `readileaf` message
   handler and the `readileaf.pages.dev` origin, so the old installed ReadiLeaf keeps working until the user deletes
   it. `SECRETS.md` in BookMaster lists exactly what to remove afterwards (`legacyPath`, `bridgeOk`, the
   `/readileaf/redeem` route, old names in `embedded.ts`, `Chat.tsx`, `presence.ts`, `App.tsx`, and the secret).
   Also delete `.github/workflows/vivarium-cutover.yml` and `functions/api/__migrate.js` from BookMaster once the
   migration has run (the precedent did this in its own follow-up commit).
4. **Open item:** the old `readileaf` Pages site isn't redeployed by this rename, so the old app's update feed there
   keeps serving the old name until that project is removed or redeployed. The old repo URL will redirect once renamed.
   Decide with the user whether to do a transitional deploy to `readileaf` (not built) or just tell them to switch to
   the new FlareStore source `https://vivarium-personal.pages.dev/flarestore.json`.
5. The app site functions (`functions/api/bookmaster/[path].js`, `story.js`) read only `env.VIVARIUM_SECRET`. A
   `READILEAF_SECRET` fallback was planned but **not added**; with vivarium-personal getting its own secret from the
   cutover, it isn't needed. Don't add it unless something shows otherwise.

## Manual steps only the user can do (the API is blocked from here)

- ~~Rename the repo to `Vivarium-Reader`~~ — done by the user.
- Turn off the old GitHub Pages: Settings → Pages → Branch: None. Optionally delete the draft release
  "Pageturner — build 38596771826".
- Google Cloud: update the OAuth consent screen (app name, homepage/privacy URLs on vivarium-personal.pages.dev,
  authorized domain). The iOS OAuth client is tied to the bundle ID; Drive sign-in uses the client ID in
  `Vivarium/Drive/DriveCore.swift` (`79088580141-…`). **If Google rejects sign-in under the new bundle ID, the client
  needs the new bundle ID added or a new iOS client made. This is untested and a likely first failure.**
- Install via FlareStore: add `https://vivarium-personal.pages.dev/flarestore.json` (the old ReadiLeaf source won't list it).
- Moving data (new bundle ID = fresh install, nothing carries over): in old ReadiLeaf, Settings → Backup with
  "Include book files" on, save to Files; install Vivarium Reader; Restore Backup; re-link BookMaster, Google Drive
  and Hardcover. Backups made under the old names restore (reader accepts `vivarium`, `readileaf`, `pageturner`).
- Delete the old ReadiLeaf app when happy.

## What the rename touched (so you don't redo it)

- Script `/tmp/claude-0/s/345453739006/scratchpad/rename/rename.py` did the mass substitution, then hand fixes (it
  skipped `tests/fixtures/`, `screens-baseline/`, `migrations/`). The golden fixture `tests/fixtures/backup-v1.zip` is untouched.
- Wire values the app now sends: `in=vivarium`, `close=vivarium`, message handler `vivarium`, bridge `/api/vivarium/...`,
  `VIVARIUM_SECRET`, wrangler name `vivarium-personal`, backup `"app": "vivarium"` and file prefix `vivarium-backup-`,
  Drive folder "Vivarium Reader Backups", Keychain services `io.github.possiblypengu.vivarium.personal.*`.
- Code name vs display name: folders/targets/scheme/paths use `Vivarium`; user-facing text uses `Vivarium Reader`.
  (The prose rule once broke paths like `-scheme Vivarium Reader`; those were fixed by hand. Watch for that class of bug.)
- CI cache prefix raised to `ios-packages-v3-`; checkout folder is `/Users/runner/work/Vivarium-Reader/Vivarium-Reader`.
- `Tools/make-altstore-source.py` / `make-update-feed.py` drop rows from older app names and rewrite notes' leading
  old name to "Vivarium Reader". Note in `Vivarium/AGENTS.md`: FlareStore matches listings by name, so if an App Store app
  called Vivarium Reader appears, this listing needs its own name.
- **Left as-is on purpose (mention to the user):** the `PT`/`pt` code prefixes (from PageTurner), the `X-TL-Key`
  header, and the `'pageturner'` value in BookMaster's ntfy/bark `link` columns (a DB CHECK only allows `web`/`pageturner`).

## Toolchains and commands

- Swift (Linux, for the pure checks): `export PATH=/tmp/claude-0/s/345453739006/scratchpad/swift/swift-6.2.1-RELEASE-ubuntu24.04/usr/bin:$PATH`
- XcodeGen 2.49.0 built on Linux reproduces the committed project byte for byte:
  `cd /home/user/readileaf && USER=root LOGNAME=root /tmp/claude-0/s/345453739006/scratchpad/xcodegen-src/.build/release/xcodegen generate`
- App gates: `Checks/bookmaster/run.sh data` (3051), `npm run lint`, `npm test` (39), `npm run version:check`.
- BookMaster gates: `npm run typecheck`, `lint`, `format:check`, `npm test`, `npm run shared`. BookMaster and Kindred share
  files by hash (`shared.json`); change both and run `node scripts/shared.mjs --write` in both.
- Main push pattern (only with approval): `git fetch -q origin main && git merge-base --is-ancestor FETCH_HEAD HEAD && git -c push.negotiate=true push origin HEAD:main`.
- Force-pushing was refused by the auto-mode classifier; use plain fast-forward pushes.
- `gh api` REST only. The Pages API and `actions/permissions` are blocked by the proxy (403).

## Other open threads

- **Push notifications** (question answered, nothing built): the installed app's entitlements (team `SYK8U83G4Y`, app
  ID `org.kale2205.dusk5561` re-signed by FlareStore, `aps-environment` production) mean sending needs an APNs key or
  push certificate from that team. Route A: ask the certificate seller for an APNs push certificate for that app ID.
  Route B: BookMaster web push with a tap that opens the app. The user hasn't chosen. Note the new bundle ID changes
  the app ID question; raise it if they come back to this.
- Releases so far: ReadiLeaf v2.20.599 (series-after-other-books sort) is the last release under the old name.
