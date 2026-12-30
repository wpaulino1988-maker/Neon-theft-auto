import os

def mounted_backup_path(value):
    """Require a path inside the mounted private Drive backup directory."""
    from pathlib import Path
    root = Path("G:/My Drive/Neon-theft-auto-backups")
    path = Path(value)
    if not path.is_absolute() or ".." in path.parts or not path.is_relative_to(root):
        raise SystemExit("Backup must be an absolute path under " + str(root))
    if os.name != "nt" or not root.is_dir():
        raise SystemExit("Mount the private Drive backup folder first")
    for part in (path, *path.parents):
        if os.path.lexists(part):
            stat = part.lstat()
            if part.is_symlink() or getattr(stat, "st_reparse_tag", 0) in (0xA0000003, 0xA000000C):
                raise SystemExit("Backup path contains a link: " + str(part))
    resolved = path.resolve()
    if not resolved.is_relative_to(root.resolve(strict=True)):
        raise SystemExit("Backup path escapes the mounted Drive")
    return str(resolved)
