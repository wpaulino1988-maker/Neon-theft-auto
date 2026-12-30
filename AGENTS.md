# Neon Theft Auto | All agents

**LeadDev starts here.** Any agent named or assigned LeadDev, Lead Dev or lead developer must open [LEAD_DEV.md](LEAD_DEV.md) first and work from its Shazam instructions throughout the shift.

**Use [MASTER_PLAN.md](MASTER_PLAN.md) for task IDs and scope.** It is the only work register. Claude is the sole LeadDev. Codex, Antigravity, the former lead and all other agents are coders reporting to Claude. Only Claude assigns, reviews and approves work. Claude writes no game code. Codex installs each patch Claude approves, as the only checkout writer. Follow the mandatory [Lead Dev workflow](LEAD_DEV.md). Shazam is the inbox and outbox for all team messages. Studio Live is a read-only view of the master plan. The project owner retains creative and final approval. Other agents use the lead’s assigned ID and starting revision. Ignore old routing, task claims and rules in historical files.

## Before editing

- The lead shares the full available plugin, skill and tool catalog with every worker. Include the [toolkit](tools/TOOLKIT.md#shared-worker-setup), current engine pin, task scope and verification access in each brief. Lead and every worker use the applicable Superpowers skills on every assignment, including verification before completion. The whole team works one master-plan ID at a time. Workers check their live capabilities and report missing connections to the lead. Keep credentials and personal configuration private. Shared access does not change the single-writer or serial launch rules.

- Check Codex account usage at start, periodically and before long operations. Check every available window. Warn the owner at 20% remaining or below, reporting 100 minus usedPercent and reset time. Never estimate unavailable limits.
- Read the assigned row, [workflow](docs/testing/team.md), relevant [design decisions](docs/design/decisions.md) and applicable technical notes. Check git status, git log -10 --stat and existing results. Distinguish an untested change from unfinished implementation.
- One writer per checkout. Lead alone updates the queue, assigns, reviews and integrates. Keep main stable. Lead controls temporary branches and returns changes to main after checks. No independent worktrees, separate game copies or helper pushes. Push only when the owner explicitly requests it. Never force, stash, reset, clean or stage everything.
- Preserve unrelated changes. Stop before overwriting someone else’s work. Protect all private assets, originals, recordings, saves and settings. No unapproved moves, deletes, installs, payments, uploads or distribution. Git is public. Keep machine paths, names of private individuals, credentials, binary art and recordings out of commits.
- Before gameplay changes explain the intended change, what the player will notice and risks. Vehicle handling and model phases 8–9 remain held. After two failed fixes stop and diagnose.

## Checks and handoff

- Run `tools\plan.cmd` before assignment and `tools\plan.cmd --staged ID` with all applicable IDs before integration. A nonzero exit blocks that operation. Review warnings, record exceptions and use only explicit paths. No automatic Git hook is installed.
- Keep the interactive editor closed. Never start Godot alongside another instance or a voice job. Use the project wrappers and a fresh throwaway user profile per launch. Confirm profile isolation first. No personal saves. Run one job at a time.
- For changed game code use `tools\check.cmd` with single-worker settings, then only relevant checks from tests/audits.tsv. Repeat a passed check only for a documented relevant change or defect. Full suite, demo and visual captures require explicit authorization. Inspect any captured images.
- Use [project map](docs/architecture/project.md), [toolkit](tools/TOOLKIT.md) and [asset rules](.agents/rules/asset-import.md). Refresh indexes after script or POI changes. Read-only helpers return findings. The lead records the last step and next action in the same row before handoff.
