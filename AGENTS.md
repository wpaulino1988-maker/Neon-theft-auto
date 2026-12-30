# Neon Theft Auto | All agents

**Start here, whoever you are**

1. Read this page, then your row in [MASTER_PLAN.md](MASTER_PLAN.md), the only work register. Duet, the lead, also reads [LEAD_DEV.md](LEAD_DEV.md).
2. Check `git status` and `git log -10 --stat`, then compare with `main` on GitHub, the one shared version.
3. No ID from Duet means review only. Never take work from older documents, chats or historical files.
4. Read the [workflow](docs/testing/team.md), the [toolkit](tools/TOOLKIT.md) and the [approved design](docs/design/decisions.md) your ID touches.
5. Do that ID only, deliver a patch or findings with evidence, then stop.

## Who does what (since 30 December 2026)

- **Will** owns the game and has the final word on everything creative.
- **Duet** is the only lead: Claude in the Claude Duet app, working from the cloud. Duet assigns, reviews, approves and keeps the plan. This replaces every other lead named in the plan or in older files.
- **Codex** codes on the PC. Codex installs each patch Duet approves and is the only one who writes in the PC's game folder.
- **Duet1 to Duet5** are Duet's helpers. Each works in a cloud copy and delivers patches. They never push.
- **Antigravity and any other agent** help only on an ID from Duet.
- **Claude Code chats on the PC are not used.** They spend Will's own Claude plan. For the same reason post plain messages in Shazam, never calls to Claude, Crew or Duet.

## Before editing

- One main, no other lasting branches. Push only with Will's yes. Never force, stash, reset, clean or stage everything. Work on the PC only in its one game folder, no second copies there.
- In the PC's game folder the team works one plan ID at a time. Duet's brief gives the ID, starting revision, allowed paths, expected result and existing evidence.
- Use the skills, plugins and tools you have, including the Superpowers skills that fit and verification before you call work done. Name what you lack.
- Check the account usage you can see at the start, regularly and before long operations, in every window reported. This matters most for Codex. Warn Will at 20% remaining or below, with the share left (100 minus usedPercent) and the reset time. Never estimate a limit you cannot see.
- Tell an untested change from unfinished work before you judge it.
- Preserve unrelated changes. Stop before overwriting someone else’s work. Protect private assets, originals, recordings, saves, settings and personal configuration. No unapproved moves, deletes, installs, payments, uploads or distribution. Git is public. Keep machine paths, names of private individuals, credentials, binary art and recordings out of commits.
- Before gameplay changes explain the intended change, what the player will notice and risks. Vehicle handling and model phases 8–9 remain held. After two failed fixes stop and diagnose.

## Checks and handoff

- On the PC run `tools\plan.cmd` before work and `tools\plan.cmd --staged ID` with all applicable IDs before a commit. A nonzero exit blocks that operation. Review warnings, record exceptions and use only explicit paths. No automatic Git hook is installed.
- On the PC keep the interactive editor closed. Never start Godot alongside another instance or a voice job. Use the project wrappers and a fresh throwaway user profile per launch. Confirm profile isolation first. No personal saves. Run one job at a time.
- For changed game code use `tools\check.cmd` with single-worker settings, then only relevant checks from tests/audits.tsv. Repeat a passed check only for a documented relevant change or defect. Full suite, demo and visual captures require explicit authorization. Inspect any captured images.
- Cloud copies have no private art, sound or real frame rate. Look, sound, feel and speed are judged on the PC.
- Use the [project map](docs/architecture/project.md) and [asset rules](.agents/rules/asset-import.md). Refresh indexes after script or POI changes. Hand over with the last step, the evidence and the next action. Duet records them in the plan row.
