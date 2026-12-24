# Changelog

English | [日本語](CHANGELOG.ja.md)

## Unreleased

- Added: an unknown key in the config that is close to a known one now names it, as a mistyped subcommand does: `unknown key: clipbord (did you mean clipboard?)`, on stderr when copying and in `oops doctor`. When nothing is close, the warning is unchanged ([#145](https://github.com/ysb3996-blip/oops/issues/145)). Contributed by [@MentalOfCrow](https://github.com/MentalOfCrow) in [#178](https://github.com/ysb3996-blip/oops/pull/178).
- Fixed: when there is no clipboard tool, or OSC 52 cannot write to the terminal, the error now suggests `oops --print` ([#60](https://github.com/ysb3996-blip/oops/issues/60)). Contributed by [@victorhobdev](https://github.com/victorhobdev) in [#168](https://github.com/ysb3996-blip/oops/pull/168).
- Added: `github_collapse_lines` in the config changes when `--github` folds an output into a `<details>` block: `0` always folds, `false` never folds (default 30) ([#89](https://github.com/ysb3996-blip/oops/issues/89)).

## 0.10.0 - 2026-12-24
- Added: `oops pick` and `oops grep` with `--all-tabs` also find commands that are still running in another tab, such as a dev server, so you can copy an error without stopping it. They are marked `running` in place of the exit code. The last 256 KB of the output are saved about once a second; `oops`, `N`, `-n` and `err` skip running commands as before. Tabs that were already open need to be reopened after the update ([#175](https://github.com/ysb3996-blip/oops/issues/175)). Suggested by [@isizono](https://github.com/isizono) in [#158](https://github.com/ysb3996-blip/oops/discussions/158).
- Added: `oops --json`: each item has `running`, which is `true` for a command that has not finished; its `exit` and `ended_at` are `null` ([#175](https://github.com/ysb3996-blip/oops/issues/175)).
- Added: `oops doctor` says whether `oops --gist` can run: `gist: gh 2.103.3`, or `gist: gh not found (needed for --gist: https://cli.github.com)`. It does not check whether `gh` is logged in, which would contact GitHub ([#87](https://github.com/ysb3996-blip/oops/issues/87)). Contributed by [@MentalOfCrow](https://github.com/MentalOfCrow) in [#179](https://github.com/ysb3996-blip/oops/pull/179).
- Added: `oops <subcommand> -h` and `--help` now print that subcommand's usage on stdout and exit 0 for `init`, `doctor`, `pause`, `resume`, `status` and `clear` ([#143](https://github.com/ysb3996-blip/oops/issues/143)). Contributed by [@lejeprince](https://github.com/lejeprince) in [#177](https://github.com/ysb3996-blip/oops/pull/177).
- Fixed: an empty key under `replace:` in the config, such as `"": laptop` or `~: laptop`, is now skipped with a warning (`oops: warning: blank replace key ignored`, also shown by `oops doctor`). It used to be dropped silently, so `oops doctor` reported the config as ok ([#155](https://github.com/ysb3996-blip/oops/issues/155)). Contributed by [@MentalOfCrow](https://github.com/MentalOfCrow) in [#160](https://github.com/ysb3996-blip/oops/pull/160).

## 0.9.2 - 2026-12-20

- Added: `oops --json`: Each item's `secrets_masked` counts secrets masked in its command and output. It is zero with `--show-secrets` ([#91](https://github.com/ysb3996-blip/oops/issues/91)). Contributed by [@victorhobdev](https://github.com/victorhobdev) in [#167](https://github.com/ysb3996-blip/oops/pull/167).
- Fixed: `oops init` now quotes unsupported shell names and escapes control characters so the terminal displays them literally ([#156](https://github.com/ysb3996-blip/oops/issues/156)). Contributed by [@victorhobdev](https://github.com/victorhobdev) in [#163](https://github.com/ysb3996-blip/oops/pull/163).
- Fixed: the messages for an unknown command, an unexpected argument, an option error (such as an invalid option) and a `grep` text with no match now show what was typed in quotes with control characters escaped, as `oops init` does. An escape sequence in an argument no longer reaches the terminal (`oops: unknown command: "\e[31mclera"`) ([#164](https://github.com/ysb3996-blip/oops/issues/164)). Contributed by [@Moaz-Khur](https://github.com/Moaz-Khur) in [#166](https://github.com/ysb3996-blip/oops/pull/166).
- Fixed: `oops doctor` now shows control characters in what it reports (the `.status` file, the config and its warnings, environment values) escaped, as `\e[31m`, so an escape sequence there no longer reaches the terminal. A `.status` file that is not valid UTF-8 no longer stops it with an error.
- Fixed: a `secrets:` pattern in the config that matches empty text, such as `x*`, is now skipped with a warning (`oops: warning: secret pattern "x*" matches empty text; ignored`, also shown by `oops doctor`). It used to mask the empty spot between every two characters of the copied text ([#144](https://github.com/ysb3996-blip/oops/issues/144)). Contributed by [@MentalOfCrow](https://github.com/MentalOfCrow) in [#151](https://github.com/ysb3996-blip/oops/pull/151).
- Fixed: a `secrets:` pattern that matches only a zero-width position, such as `(?=a)` or `\b`, no longer puts `[secret]` between the characters of the copied text or counts those spots as secrets ([#154](https://github.com/ysb3996-blip/oops/issues/154)).
- Fixed: an argument that is not valid UTF-8, such as `oops $'\xff\xfe'`, now gives a usage error (`oops: argument is not valid UTF-8: "\xFF\xFE"`, exit 2) instead of a Ruby backtrace ([#142](https://github.com/ysb3996-blip/oops/issues/142)). Contributed by [@MentalOfCrow](https://github.com/MentalOfCrow) in [#152](https://github.com/ysb3996-blip/oops/pull/152).
- Fixed: a mistyped subcommand followed by an option of the intended one, such as `oops clera --dry-run`, now reports the command (`oops: unknown command: "clera" (did you mean clear?)`) instead of `oops: invalid option: --dry-run`. After a known word or a count, as in `oops err --head 20`, the invalid option is still reported ([#147](https://github.com/ysb3996-blip/oops/issues/147)).

## 0.9.1 - 2026-12-12

- Added: a mistyped subcommand now gets the closest name, as in `oops: unknown command: stauts (did you mean status?)` ([#90](https://github.com/ysb3996-blip/oops/issues/90)). When no name is close, the message is unchanged. Contributed by [@isizono](https://github.com/isizono) in [#141](https://github.com/ysb3996-blip/oops/pull/141).
- Fixed: legacy Notion integration tokens (`secret_` followed by 43 letters and digits) are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@NginxL](https://github.com/NginxL) in [#135](https://github.com/ysb3996-blip/oops/pull/135).

## 0.9.0 - 2026-12-07

- Added: `--all-tabs` searches the commands of every tab, open or closed, not only this one. It works with `oops`, `N`, `-n`, `err`, `pick` and `grep`, in a shell that oops does not record, and while this tab is paused. With `pick`, each line also shows the directory and, for another day, the date.
- Added: `oops clear --dry-run` prints what would be removed (closed-tab logs; with `--all`, also this tab's log) and deletes nothing ([#88](https://github.com/ysb3996-blip/oops/issues/88)). Contributed by [@Beehtrix](https://github.com/Beehtrix) in [#133](https://github.com/ysb3996-blip/oops/pull/133).

## 0.8.2 - 2026-11-28

- Added: with `--print`, oops writes `oops: N secrets masked` to stderr when at least one secret was masked, so the notice is kept when stdout is redirected or piped ([#61](https://github.com/ysb3996-blip/oops/issues/61)). stdout is unchanged. Contributed by [@jay23606](https://github.com/jay23606) in [#128](https://github.com/ysb3996-blip/oops/pull/128).

## 0.8.1 - 2026-11-23

- Fixed: Discord bot tokens in the legacy three-segment format are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#121](https://github.com/ysb3996-blip/oops/pull/121).
- Fixed: Supabase server-only API keys (`sb_secret_`) are masked in captured commands and output, while publishable keys (`sb_publishable_`) stay visible ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#125](https://github.com/ysb3996-blip/oops/pull/125).
- Fixed: a token split by shell quotes or a backslash, such as `ghp_"..."`, is masked in the captured command line. The word becomes `[secret]`, keeping a leading `NAME=` or `--flag=` and trailing `;`, `&`, `|` or `)` ([#123](https://github.com/ysb3996-blip/oops/issues/123)).
- Fixed: Notion integration tokens (`ntn_`) are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#117](https://github.com/ysb3996-blip/oops/pull/117).
- Fixed: Linear personal API keys (`lin_api_`) are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#118](https://github.com/ysb3996-blip/oops/pull/118).
- Fixed: the report line after `oops` and `oops --gist` says "1 line" and "1 secret masked" for a count of one, not "1 lines" and "1 secrets masked" ([#86](https://github.com/ysb3996-blip/oops/issues/86)). Contributed by [@isizono](https://github.com/isizono) in [#119](https://github.com/ysb3996-blip/oops/pull/119).

## 0.8.0 - 2026-11-15

- Added: `oops grep TEXT` copies the last command whose command line or output contains `TEXT` (fixed text, case-insensitive, colors ignored), so a command older than `oops pick`'s 10 can be found. `-n N` copies the last N matches, `--pick` lists the matches to choose from, and the other options work as with `oops N` ([#112](https://github.com/ysb3996-blip/oops/issues/112)).
- Fixed: Sentry organization authentication tokens (`sntrys_`) are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#115](https://github.com/ysb3996-blip/oops/pull/115).
- Fixed: Shopify access tokens (`shpat_`, `shpca_`, `shppa_`) are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#114](https://github.com/ysb3996-blip/oops/pull/114).
- Fixed: Hugging Face `hf_` access tokens are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#101](https://github.com/ysb3996-blip/oops/pull/101).
- Fixed: SendGrid API keys are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#102](https://github.com/ysb3996-blip/oops/pull/102).

## 0.7.0 - 2026-11-13

- Added: `oops pick` lists the last 10 commands of the tab with numbers (command masked, exit code, lines, start time) and copies the ones you type: one number, several (`1 3`) or a range (`2-4`). `-n N` lists N, and the formatting options, `--print`, `--json` and `--gist` work as with `oops N`. The list and the prompt go to stderr ([#41](https://github.com/ysb3996-blip/oops/issues/41)).
- Added: fish users can install oops's hooks with fisher (`fisher install ysb3996-blip/oops`). The plugin file in `conf.d/` waits for the first prompt, when `config.fish` has put oops's Ruby on `PATH`, and does nothing (with a message) when `oops` is not installed ([#49](https://github.com/ysb3996-blip/oops/issues/49)).
- Fixed: `oops doctor` shows the shell's version again (`shell: zsh 5.9`). The version came from `ZSH_VERSION` / `BASH_VERSION`, which a shell never exports, so it was always missing; the init snippet now exports it ([#96](https://github.com/ysb3996-blip/oops/issues/96)). Reported by [@wolf4032](https://github.com/wolf4032) in [#93](https://github.com/ysb3996-blip/oops/pull/93). Open tabs pick it up after `exec $SHELL` or in a new tab.
- Fixed: DigitalOcean API tokens are masked in captured commands and output ([#15](https://github.com/ysb3996-blip/oops/issues/15)). Contributed by [@jdotc1](https://github.com/jdotc1) in [#103](https://github.com/ysb3996-blip/oops/pull/103).

## 0.6.0 - 2026-11-10

- Added: `--gist` uploads the formatted text as a secret gist through the GitHub CLI (`gh gist create`) and copies the gist's URL. Secrets are always masked; `--show-secrets`, `--print` and `--json` are a usage error with it ([#44](https://github.com/ysb3996-blip/oops/issues/44)).
- Docs: the README has a Troubleshooting section that explains the common `oops doctor` lines and what to do about each ([#92](https://github.com/ysb3996-blip/oops/issues/92)). Contributed by [@wolf4032](https://github.com/wolf4032) in [#93](https://github.com/ysb3996-blip/oops/pull/93).
- Docs: the README shows how to use oops from Codex CLI, with an `AGENTS.md` snippet so Codex reads the failed command without being told.

## 0.5.0 - 2026-11-07

- Added: `--json` writes the selected commands to stdout as a JSON array (command, directory, exit code, start and end times, output), cleaned and masked as on the clipboard, for scripts and agents ([#43](https://github.com/ysb3996-blip/oops/issues/43)).
- Removed: the `--tail N` and `--head N` options. Nobody asked to keep them in [#30](https://github.com/ysb3996-blip/oops/issues/30). To shorten a long output, pipe it instead, e.g. `oops -p | tail -n 50 | pbcopy` on macOS.
- Added: a Claude Code plugin in this repository. `/plugin install oops --marketplace ysb3996-blip/oops` adds `/oops:err`, which puts the tab's last failed command into the conversation; Claude Code also uses it when you ask about a command that just failed. See "With AI coding agents" in the README.

## 0.4.1 - 2026-11-04

- Fixed: a closed tab's log is no longer kept forever when its process id is reused by another process. A process that started after the log was last written is not the tab that wrote it ([#58](https://github.com/ysb3996-blip/oops/issues/58)).
- Changed: a tab that stays open now drops commands older than `retention_days` from its own log when a command finishes, at most once an hour ([#59](https://github.com/ysb3996-blip/oops/issues/59)).
- bash in Ghostty: when Ghostty injected its shell integration into the outer shell, the recorded shell now loads it again, as zsh and fish already did. The line the README asked bash users to add is no longer needed there ([#50](https://github.com/ysb3996-blip/oops/issues/50)).
- Changed: the line that stands in for a full-screen app's output names the command when the line holds one command, e.g. `[git: full-screen output omitted]` for `git log` through a pager ([#45](https://github.com/ysb3996-blip/oops/issues/45)).

## 0.4.0 - 2026-11-03

- `--print` / `-p`: write the formatted text to stdout instead of the clipboard, so SSH sessions, containers and scripts can pipe it ([#40](https://github.com/ysb3996-blip/oops/issues/40)). Contributed by [@ShahadatTest](https://github.com/ShahadatTest) in [#52](https://github.com/ysb3996-blip/oops/pull/52).

## 0.3.0 - 2026-11-02

- `oops clear` deletes the logs of closed tabs, and `oops clear --all` also empties the current tab's log ([#42](https://github.com/ysb3996-blip/oops/issues/42)).
- Changed: logs of closed tabs are now deleted 7 days after their last command, when a tab starts recording. Set `retention_days` in the config to change the number of days, or `retention_days: false` to keep them until the 50 MB limit ([#42](https://github.com/ysb3996-blip/oops/issues/42)).
- fish support: add `oops init fish | source` to `~/.config/fish/config.fish` ([#9](https://github.com/ysb3996-blip/oops/issues/9)).
- `oops.plugin.zsh` for zsh plugin managers (antidote, zinit, Oh My Zsh, ...). It runs oops from the cloned repository, so no gem install is needed.
- Homebrew tap: `brew install ysb3996-blip/oops/oops`. The formula runs oops with Homebrew's Ruby.

## 0.2.0 - 2026-11-01

- `oops status` prints `recording`, `paused` or `off` on one line and exits 0 only when recording, so a prompt or script can show whether this shell is recorded.
- `--time` option: adds the local time each command started as a `# 2026-10-31 19:30:09 +09:00` line before `$ command`, and to the `--github` summary.
- `--output-only` option: leaves out the `$ command` line and copies only the output and `(exit N)`.
- `-n N` option for `oops` and `oops err`: `oops -n 3` is the same as `oops 3`, and `oops err -n 2` copies the last 2 failed commands (oldest first), skipping over successful ones. Contributed by [@ricky9408](https://github.com/ricky9408) in [#22](https://github.com/ysb3996-blip/oops/pull/22).
- Email masking no longer hides versioned names such as `/opt/homebrew/opt/mysql@8.4` or `go@1.27`: the last part of the domain must now be letters, like a real top-level domain ([#24](https://github.com/ysb3996-blip/oops/issues/24)).

## 0.1.0 - 2026-10-30

First version.

- `oops`, `oops N` and `oops err` copy the last command(s) and their output to the clipboard as a Markdown code block.
- `--github`, `--tail`, `--head` and `--show-secrets` options.
- Secrets (tokens, keys, emails, URL credentials, public IPv4 addresses, passwords given as command-line options) are masked by default, in the command line as well as the output.
- Config file with a replace table, extra secret patterns and a clipboard override.
- zsh and bash support through `oops init zsh|bash`, recorded by a small pty relay (`oops record`).
- `oops pause`, `oops resume` and `oops doctor`.
