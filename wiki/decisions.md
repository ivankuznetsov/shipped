# Decisions

## Pull Git Imports

- Git commits are attributed by author date. The timestamp from `%aI` decides
  both the target `YYYY-MM-DD.md` file and the `HH:MM` prefix.
- Deduplication uses the first seven characters of `%H`, not git's `%h`, so
  the stored token stays stable across `core.abbrev` settings and repo growth.
- `pull-git` reads `[git] repos` only when the config file exists. If no config
  exists, or the list is absent or empty, it falls back to the current working
  directory.
- `git log` is called with `--since="<start-date - 1 day> 00:00:00"` instead
  of a bare date. The one-day midnight margin makes git's date bound a
  superset, and Ruby applies the authoritative author-date filter.
- The command currently uses plain `--since`, not `--since-as-filter`, to avoid
  introducing a newer git version floor. Non-monotonic commit dates can still
  make git stop traversal before an in-window author date is seen; the Ruby
  filter handles normal commit-date and author-date divergence after git emits
  the record.
