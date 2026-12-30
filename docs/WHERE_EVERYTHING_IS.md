> **Historical draft at a0e3741.** Use [MASTER_PLAN.md](../MASTER_PLAN.md) for current scope, sequence and assignments. Instructions below are superseded.

# Where everything is

25 December 2026. Made on the 24th so that nothing gets lost between teams, brought up to date the day after. What is left to do: [LATER.md](LATER.md).

**Nothing on this page may be deleted, moved, cleaned or "tidied" without Will's yes.** The last section lists what could go one day.

## In short

- **All finished code is on `main`.** On 24 December every saved patch (about 80) and every working copy in the cloud was compared with `main` line by line: no approved work was missing. Everything after that was pushed by Antigravity, up to `b018ccd`.
- GitHub has one branch, `main`. No pull requests, no stashes and no unpushed commits on Claude's side.
- **The finished art is not in Git.** The set of 24 December is in his Drive (`Neon-theft-auto-backups\art-2026-12-24`, 4,930 files by the notes). **The art of model steps 2 to 4 was not found there on 25 December:** it may be on his laptop only. [PC_JOBS.md](PC_JOBS.md), P1.

## The table

| What | Where | State | Who needs it |
|---|---|---|---|
| Code, tests, settings, plans | `main` | Complete | Everybody |
| Patches of all batches | Removed from working tree (2026-12-25); still in Git history | On `main` already. **Don't apply them** | Nobody |
| Pieces of art: sharper signs, streets, districts, animals, Will's props, trash truck | Removed from working tree (2026-12-25); still in Git history (and in Drive `art-2026-12-25`) | In his game folder since F2 | Only to repair a folder |
| Prompts | Removed from working tree (2026-12-25); still in Git history | Used up, both jobs are done | Nobody |
| Voice picks and casts, voice program, line list | `tools/voice_lab/` (`picks.json`, `cast*.json`, `voice_lab.py`), `data/voice/spoken_lines.json` | Used, 44 voices | The walkers' voices later |
| Recorder program | `tools/voice_lab/record_lines.py` | Done, 24 December | The walkers' voices later |
| The 296 recordings | `assets\audio\voices` in his game folder; Drive, `Neon-theft-auto-reviews\voice\voices.zip` | Done. Checked on 25 December: all 296 are there, 22 minutes | The game |
| Voice takes | His laptop, `..\nta-look\V1` and `V2`; copies in Drive, `Neon-theft-auto-reviews\V1`. The later takes, by `picks.json`, in `V3`, `V3_redo`, `V3_hosts`, `V3_rex_final`, `V3_shop4` and `kept`: no copy known | Done, 44 picked | To record a line again |
| Two clips for the hosts, recorder description | Drive, `Neon-theft-auto-reviews\voice` | Used | Nobody |
| Practice save for Steve's boats | `docs/superpowers/patches/practice/`, `..\nta-look\practice` | Done | Will |
| Burnouts | `main`, `6d72e53` | In his game folder, they stay (Will) | The game |
| Art of model steps 2 to 4 | `assets\props_world\veg_*`, `props_world\step4`, `buildings\step3`, `textures\...` in his game folder; sources in `..\nta-look\Inputs\Textures\step4` | Used. **Second copy in Drive:** `Neon-theft-auto-backups\art-2026-12-25`, 25 December | The game |
| Art of model steps 5, 6, 7 and 10, and the 11 shrunk models | `assets\...` in his game folder. Source pictures of steps 5 to 10: `..\nta-look\Inputs\Textures\step{5,6,7,10}` and Drive, `banana3-steps5-10`. The 11 original models are in `review-rollback-01.zip` on mounted Drive. Use `apply_staged_optimizations.py --verify-rollback` to check them without applying changes. | Used. **Second copy in Drive:** `Neon-theft-auto-backups\art-2026-12-26`, 26 December | The game |
| Claude's notes, helper scripts, small patches (723 files) | The zip `shared-folder-notes-and-code-2026-12-24.zip`, meant for his Drive (search for its name) | For looking things up | No open step |
| A test for hiding from the police on land | In that zip, `handoff/demo_hide_audit.gd.txt` | Never finished, not approved, left out on purpose | Perhaps the fresh start |
| Five big patches (`batch10`, `wip-all`, `B7-water-and-beach`, `SWIM1-committed-part`, `unpushed-D8`) | Claude's shared folder only | On `main`; left out of the zip for their size | Nobody |
| Working files of the art: people, cars, beach, sound recordings, pictures (about 1.3 GB) | Claude's shared folder only | The finished results are in the game folder. The sources are only here | Only to rework a model |
| Sound recordings the game's sounds were cut from | `..\nta-look\sounds`, part in Drive `Neon-theft-auto-reviews\audio` | Used | Only to cut again |
| Art for F1, in pieces | Drive, `Neon-theft-auto-art-D9` | In his game folder | Only to repair a folder |
| Art made by Codex | Made by Codex for Will, place not known here | Not to be overwritten, moved or cleaned | Will |
| Will's first voice, radio and weather bundles (five zips, 20 December) | Claude's shared folder | Put on `main` long ago. **Never unpack them over the game** | Nobody |

## Will's laptop: from records, not checked

Claude can't see these folders. The check below shows how they really are.

| Folder | What is in it | Only there? |
|---|---|---|
| `C:\Dev\Neon-theft-auto` | The game he plays, on `b018ccd` by the notes: complete art, voices, 19 vehicle recordings, `build\` | **Yes: the art of steps 2 to 4**, and any edits of his own |
| `C:\Dev\nta-before-1cc1280` | The throwaway copy where jobs run, with art of 24 December or newer | Perhaps small local commits |
| `%APPDATA%\Godot\app_userdata\FreeRoam Base World` | His saves and settings | **Yes** (older copies in `nta-look\originals`) |
| `C:\Dev\nta-look` | Results of all jobs: voice takes, downloads, sounds, `originals`, `kept`, `patches`, `practice`, `HANDOVER.md` | **Partly**: `originals` and `kept` hold his files from before each change |
| `C:\Dev\nta-voice-lab` | The voice program with its own Python and voice model | Can be made again, a big download |
| `C:\Dev\nta-look-pass-20261222` | Speed notes, a patch for rain, trees and police | The patch is on `main`; the notes only there |
| `C:\Dev\Coastal-Models` | His own model maker's sources | **Yes**, as far as we know |
| `Desktop\Raw Game 3D models`, listed in `C:\Dev\nta-models.tsv` | His model library | **Yes**, as far as we know |
| `C:\Dev\nta-speedboat`, `nta-edge`, `nta-lighting-trials`, `nta-coastal-integration`, `nta-coastal-models` | Trials and build scripts of his PC sessions | **Perhaps** |
| `C:\Dev\nta-before-1cc1280_before_four_cars` | Four car bodies from before their repair | Yes |
| `G:\My Drive\Neon-theft-auto-backups\workspace-rollbacks-2026-12-28` | Migration history, original assets and recovery sets. Read `RESTORE.md` before restoring. | Private Drive |
| Neon-theft-auto on his Desktop | An old copy of the game. Not the one he plays | Not known: check it |

## First, once: the check that only reads

Whoever takes over runs this in PowerShell first. It changes nothing and fetches nothing. The result goes to `..\nta-look\inventory.txt`.

```powershell
$out = '..\nta-look\inventory.txt'
$roots = 'C:\Dev', [Environment]::GetFolderPath('Desktop')
$repos = Get-ChildItem $roots -Directory -Depth 1 -ErrorAction SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\.git" }
$r = foreach ($d in $repos.FullName) {
  "== $d"
  git --no-optional-locks -C $d status -sb
  '-- stashes';                          git -C $d stash list
  '-- commits on no server';             git -C $d log --oneline --branches HEAD --not --remotes
}
$r += '== folders in C:\Dev'; $r += (Get-ChildItem C:\Dev -Directory).FullName
$r | Set-Content -Encoding utf8 $out; $r
```

- Changed files, a stash or commits on no server: write them in `HANDOVER.md` and tell Will. **Don't commit, stash, reset, clean or push them.** Go on with the steps that don't touch that folder.
- The same in the game folder: stop and ask him.
- A folder that isn't in the table: add a line here.

## What could go one day: Will decides

Nothing has to, and nobody deletes any of it before he says so, line by line. Each only after the check above shows that nothing in it exists only there.

| What | Where | Why it could go |
|---|---|---|
| Old copy of the game | His Desktop | Not the one he plays. Check it for edits first |
| 38 old test folders | `C:\Dev`, by the notes of his other project | Results of closed jobs |
| `nta-before-1cc1280_before_four_cars` | `C:\Dev` | Four car bodies from before their repair |
| `nta-edge` | `C:\Dev` | A first import that nothing uses |
| Art for F1 in 52 pieces | Drive, `Neon-theft-auto-art-D9` | It's in the game since 23 December |
| Old patches, 139 MB | `docs/superpowers/patches/` | **Removed 2026-12-25** (kept `practice/`; still in Git history: `git show a07b3fb:<path>`) |
| Used prompts | `docs/prompts/` | **Removed 2026-12-25** (still in Git history: `git show a07b3fb:<path>`) |
| Eight prepared models that stand nowhere | `assets\buildings\step3`, `assets\props_world\step4`: names in [LATER.md](LATER.md) | Only if he doesn't want them placed |

**No `sync_assets.cmd Pull`.** The Drive folder `Neon-theft-auto-assets` is older than his game, and P1 didn't change that: it went into a folder of its own.
