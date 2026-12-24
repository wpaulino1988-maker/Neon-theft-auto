# Where everything is

24 December 2026, made so that nothing gets lost when another team takes over. What is left to do: [LATER.md](LATER.md).

**Nothing on this page may be deleted, moved, cleaned or "tidied" without Will's yes.** The last section lists what could go one day.

## In short

- **All finished code is on `main`.** On 24 December every saved patch (about 80) and every working copy in the cloud was compared with `main` line by line. No approved work is missing. The few lines that differ are older forms of things rebuilt later.
- GitHub has one branch, `main`. No pull requests, no stashes and no unpushed commits on Claude's side.
- **The finished art is not in Git.** The complete set is on Will's laptop only, twice, on the same disk. Parts of it are in his Drive.

## The table

| What | Where | State | Who needs it |
|---|---|---|---|
| Code, tests, settings, plans | `main` | Complete | Everybody |
| Patches of all batches | `docs/superpowers/patches/`, the rest in the zip below | On `main` already. **Don't apply them** | Nobody |
| Pieces of art: sharper signs, streets, districts, animals, Will's props, trash truck | `docs/superpowers/patches/art/` (`b2`, `b3`, `b4`, `b9`, `b10`) | In his game folder since F2 | Only to repair a folder |
| Prompts | `docs/prompts/` | Current | The takeover agent |
| Voice picks and casts, voice program, line list | `tools/voice_lab/` (`picks.json`, `cast*.json`, `voice_lab.py`), `data/voice/spoken_lines.json` | Ready | LATER.md, steps 4 to 6 |
| Recorder program | Nowhere yet | **Not begun**, unless Will has `voice_recorder.patch` | Step 4 |
| Voice takes | His laptop, `C:\Dev\nta-look\V1` and `V2`; copies in Drive, `Neon-theft-auto-reviews\V1` | Done, 44 picked | Step 6 |
| Two clips for the hosts, recorder description | Drive, `Neon-theft-auto-reviews\voice` | Ready | Steps 4 and 6 |
| Practice save for Steve's boats | `docs/superpowers/patches/practice/`, `C:\Dev\nta-look\practice` | Done | Will |
| Burnouts | `main`, `6d72e53` | Not in his game folder yet; Will drives one first | Step 3 |
| Claude's notes, helper scripts, small patches (723 files) | The zip `shared-folder-notes-and-code-2026-12-24.zip`, meant for his Drive (search for its name) | For looking things up | No open step |
| A test for hiding from the police on land | In that zip, `handoff/demo_hide_audit.gd.txt` | Never finished, not approved, left out on purpose | Perhaps the fresh start |
| Five big patches (`batch10`, `wip-all`, `B7-water-and-beach`, `SWIM1-committed-part`, `unpushed-D8`) | Claude's shared folder only | On `main`; left out of the zip for their size | Nobody |
| Working files of the art: people, cars, beach, sound recordings, pictures (about 1.3 GB) | Claude's shared folder only | The finished results are in the game folder. The sources are only here | Only to rework a model |
| Sound recordings the game's sounds were cut from | `C:\Dev\nta-look\sounds`, part in Drive `Neon-theft-auto-reviews\audio` | Used | Only to cut again |
| Art for F1, in pieces | Drive, `Neon-theft-auto-art-D9` | In his game folder | Only to repair a folder |
| Art made by Codex | Made by Codex for Will, place not known here | **Not to be overwritten, moved or cleaned** | Will |
| Will's first voice, radio and weather bundles (five zips, 20 December) | Claude's shared folder | Put on `main` long ago. **Never unpack them over the game** | Nobody |

## Will's laptop: from records, not checked

Claude can't see these folders. The check below shows how they really are.

| Folder | What is in it | Only there? |
|---|---|---|
| `C:\Dev\Neon-theft-auto` | The game he plays, on `8b3eabf`: complete art, 19 vehicle recordings, `build\` | **Yes: the complete art**, and any edits of his own |
| `C:\Dev\nta-before-1cc1280` | The throwaway copy where jobs run, with the same art | Perhaps small local commits |
| `%APPDATA%\Godot\app_userdata\FreeRoam Base World` | His saves and settings | **Yes** (older copies in `nta-look\originals`) |
| `C:\Dev\nta-look` | Results of all jobs: voice takes, downloads, sounds, `originals`, `kept`, `patches`, `practice`, `HANDOVER.md` | **Partly**: `originals` and `kept` hold his files from before each change |
| `C:\Dev\nta-voice-lab` | The voice program with its own Python and voice model | Can be made again, a big download |
| `C:\Dev\nta-look-pass-20261222` | Speed notes, a patch for rain, trees and police | The patch is on `main`; the notes only there |
| `C:\Dev\Coastal-Models` | His own model maker's sources | **Yes**, as far as we know |
| `Desktop\Raw Game 3D models`, listed in `C:\Dev\nta-models.tsv` | His model library | **Yes**, as far as we know |
| `C:\Dev\nta-speedboat`, `nta-edge`, `nta-lighting-trials`, `nta-coastal-integration`, `nta-coastal-models` | Trials and build scripts of his PC sessions | **Perhaps** |
| `C:\Dev\nta-before-1cc1280_before_four_cars` | Four car bodies from before their repair | Yes |
| `C:\Dev\Neon-migration-backups` | Backups of 18 December | Yes |
| Neon-theft-auto on his Desktop | An old copy of the game. Not the one he plays | Not known: check it |

## First, once: the check that only reads

Before the first step the takeover agent runs this in PowerShell. It changes nothing and fetches nothing. The result goes to `C:\Dev\nta-look\inventory.txt`.

```powershell
$out = 'C:\Dev\nta-look\inventory.txt'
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
- The same in the game folder: stop before F7 and ask him.
- A folder that isn't in the table: add a line here.

## Will decides

1. **A copy of the complete art into his Drive.** It's on one disk only. A new folder with the date in `Neon-theft-auto-backups`, never over an older one. Until then: no `sync_assets.cmd Pull`, because the Drive folder `Neon-theft-auto-assets` is older than his game.
2. **What may go, later.** Nothing has to. After the baseline: the old copy on his Desktop, `nta-before-1cc1280_before_four_cars`, `nta-edge`, the pieces in `Neon-theft-auto-art-D9`, and the patches in `docs/superpowers/patches/`. Each only after the check shows that nothing in it exists only there.
