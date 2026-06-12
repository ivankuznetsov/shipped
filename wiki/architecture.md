# Architecture

## Pull Git

`shipped pull-git` imports local git commits into the same daily markdown store
used by `shipped add`.

- `Shipped::GitLog` owns all `git` shell-outs and parsing. It resolves repo
  roots, reads each repo's effective `user.email`, calls `git log --branches
  --no-merges`, and returns commit structs filtered by exact author email and
  author date.
- `Shipped::PullGitCommand` owns orchestration. It resolves configured repos
  from the optional `[git] repos` config key, falls back to the current
  directory, warns and skips unusable repos, dedupes by short SHA, and appends
  through `Store#append`.
- `Shipped::Store` remains the only writer for day files. Git entries use the
  existing line format: `- HH:MM  <subject> (<repo-name> <short-sha>)`.

Because pulled commits are written through the store, `shipped report` reads
them unchanged alongside manually added entries.
