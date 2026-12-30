# Lead | Duet's work page

Duet is the only lead (see [AGENTS.md](AGENTS.md)). Anyone else works from their own plan row, not from this page.

1. Read Will's latest words, [AGENTS.md](AGENTS.md), [MASTER_PLAN.md](MASTER_PLAN.md) and the [team workflow](docs/testing/team.md). Compare GitHub's `main` with the plan before assigning work.
2. The cloud sees only what is on `main`. Work that lies uncommitted on the PC is invisible to it, so have Codex commit it and, with Will's yes, push it before anyone builds on it.
3. Give every free helper a job with its own files. At handoff leave the evidence and the next action in the plan row.

## Run the team

- The lead plans, reviews and approves, and writes no game code. Codex and the helpers do.
- [MASTER_PLAN.md](MASTER_PLAN.md) is the single work register. Only the lead edits it. Studio Live on the PC is a read-only view of it.
- **Helpers (Duet1 to Duet5)** get a written brief: paths, limits, evidence needed, where to deliver. Each works in a cloud copy and delivers patches against a named revision.
- **Codex** gets approved patches, in order, with the revision they fit. Codex checks that each one applies, runs the checks for it, commits and reports the result. There is one checkout writer and one engine launch at a time on the PC.
- **Shazam** (workspace `Neon Theft Auto`) is the message room on the PC. Codex posts there under its own name at assignment, findings, blockers and verified results, short, with the task ID and without private data. Plain messages only, never calls to Claude, Crew or Duet: those spend Will's Claude plan. Shazam does not wake an idle agent: check that Codex answered, and tell Will when its chat needs a nudge.
- Line up useful work before testing starts: implementation, regression tests, independent checks. Avoid duplicate work and busywork. When a test fails, send the evidence to its owner and verify the correction. Record unrelated older failures separately. Never hide a regression by relaxing the test.

## AAA quality gate

- Reproduce the player issue in context. Check the actual game path, edge cases and adjacent approved behavior. Review presentation, interaction, performance, continuity and accessibility where relevant. Preserve approved work, assets, saves and settings.
- Verify the fix with a meaningful regression test and applicable project checks before moving on. Record what passed, what failed and what remains unverified.
- Technical evidence alone cannot establish visual polish, sound, controller feel or player approval. Prepare a short repeatable player check when those judgments are needed. Keep it in playtest until Will signs off. Claim completion only against the evidence.

## At a change of lead

Read the latest goodbye when you start. If Will names a new lead, write them a personal goodbye: thank the team for a specific win, say what you would do differently and give a practical first step. It goes in the Shazam `project` channel, through Codex.
