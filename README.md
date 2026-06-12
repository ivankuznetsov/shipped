# shipped

A tiny CLI that tracks what you shipped today and produces a one-line summary
you can paste into Slack, standups, or weekly reviews.

## Why

End-of-day "what did I actually do today" is a question every engineer asks.
`shipped` answers it by collecting your local git commits across configured
repos and your manually-logged items, then printing a markdown report.

## Install

```
gem install shipped
```

## Usage

```
shipped add "shipped the new digest feature"
shipped report --since=today
shipped report --format=telegram
shipped pull-git [--since=today|week|month] [--dry-run]
```

`pull-git` imports your own non-merge commits from local repos into the same
daily markdown files used by `add`. It uses the commit author date, skips
duplicates by short SHA, and defaults to today's commits. Preview without
writing by passing `--dry-run`.

By default, `pull-git` scans the current git repo. To scan several local repos,
add a `[git]` section to `~/.config/shipped/config.toml`:

```toml
[git]
repos = ["~/Dev/app", "~/Dev/library"]
```

## Storage

Flat markdown files under `~/.local/share/shipped/YYYY-MM-DD.md`. No DB,
human-readable, hackable. Git imports are appended as lines like
`- 09:15  Commit subject (repo abc1234)`.

## Status

Pre-1.0. The CLI surface is intentionally small. See `bin/shipped` for the
full command list.
