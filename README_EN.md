[中文](README.md) | English

[**clifm-alternative.zsh**](https://github.com/Changes729/clifm-zsh-alternative) is a zsh extension that brings the ideas behind the [CliFM](https://github.com/leo-arch/clifm) project into a plain command-line environment, making it easier for programmers to manage their files.

You can use `pushc` to push paths onto a stack, `popc` to pop them off, and `listc` to list all paths currently on the stack.

The script also provides a feature where pressing Enter on an empty line automatically runs `ls` to show the contents of the current directory.

## Thanks to the [CliFM](https://github.com/leo-arch/clifm) project

Many thanks to the CliFM project for its innovations in interaction.

Traditional Linux shells only provide `pushd` and `popd`, and most users fall back on `cd -` to switch working directories.

But nowadays, few programmers really use just one terminal on a single machine.

CliFM's greatest value in the shell interface lies in its persistent directory view, together with file selection and file referencing via `sel`, which solves the difficulty of entering paths in command-line mode.

This project aims to port part of CliFM's interaction innovations to a pure command-line environment through a `zsh` extension.

| Interaction | CliFM | cli |
| ------------ | --------------------------------------------------- | ------------------------------------------------------------ |
| Persistent directory view | A persistent folder view with ELN numbering | Pressing Enter on an empty line runs `ls` to show the current directory.<br />ELN numbering can be obtained via `ls \| nl`. |
| File selection | Select files with `s ELN` | Push paths onto the stack with `pushc` |
| File operations | Batch-operate on files with command-line tools like `cp` / `mv` plus `sel` | Use `popc [num]` together with pipes or `xargs` |
| Multi-workspace collaboration | Built-in workspaces | ZSH global variables and inherited environment variables — each terminal is a workspace |

## Requirements

- zsh (developed and tested on 5.9; interactive features rely on ZLE)
- `readlink -f` from GNU coreutils

*Untested areas*

> The following was added by AI. In my opinion, multi-threaded conflicts are not a significant issue, because this project targets human interaction rather than machine automation.

- Optional (locking): zsh's `zsh/system` module (`zsystem flock`) or util-linux's
  `flock(1)`. If both are missing, the tool still works (atomic single-line append +
  atomic `mv` replacement) — just without strict mutual exclusion.

## Installation

Option 1 (recommended): download the single file directly — no need to clone the whole repo:

```zsh
mkdir -p ~/.zsh && curl -fsSL -o ~/.zsh/clifm-alternative.zsh \
  https://raw.githubusercontent.com/Changes729/clifm-zsh-alternative/main/clifm-alternative.zsh
```

(`curl -fsSL -o` can be replaced with `wget -O`.)

Option 2: clone the whole repo and use the path inside it:

```zsh
git clone https://github.com/Changes729/clifm-zsh-alternative.git
```

Add one line to `~/.zshrc` (pointing to the file path from the option you chose), then restart the shell or run `exec zsh`:

```zsh
source ~/.zsh/clifm-alternative.zsh                            # Option 1
# or
source /path/to/clifm-zsh-alternative/clifm-alternative.zsh   # Option 2
```

Optional configuration — placed **before** the `source` line:

```zsh
CLIFM_BUFFER="$HOME/.local/share/clifm/buffer"   # buffer file (this is the default)
CLIFM_EMPTY_LINE_CMD='ls'                        # command run when Enter is pressed on an empty line
```

## Usage

### pushc — push absolute paths into the shared buffer

```zsh
pushc src README.md        # multiple args; relative/absolute paths both work
pushc .                    # remember the current directory
find . -name '*.log' | pushc   # pipe input: one path per line
```

- All paths are canonicalized via `readlink -f` (symlinks are resolved to their real targets).
- Directories are detected once at push time and get a trailing `/`; the buffer stores plain strings only.
- Unresolvable paths are skipped with a warning on stderr, and the overall exit code is `1`; paths containing newlines are rejected outright (they would break the line-based storage format).

### popc — pop from the buffer (LIFO)

```zsh
popc        # pop the most recent entry and print it
popc 3      # pop 3 entries (all of them if fewer than 3 remain)
popc -all   # pop every entry and print them (buffer emptied)
```

- Popped entries are printed to stdout in pop order (last pushed comes first) and can be piped onward:
  `popc | xargs -I{} du -sh {}`.
- When the buffer is empty there is **no output at all** (both stdout and stderr stay silent), and the exit code is `0`.

### listc — view the buffer

```zsh
listc       # print all entries in storage order (old → new)
```

### Running `ls` when Enter is pressed on an empty line

After sourcing this file in an interactive shell, pressing Enter on an empty (or whitespace-only) line runs `ls` directly and redraws the prompt. The command is executed by a widget — it **does not go into history**; non-empty lines behave exactly as before. Both `^M` (Enter) and `^J` are bound — and they take over only when their current binding is the default `accept-line`; custom keybindings are never overwritten (a notice is printed in that case).

## Other operation examples

**01 Moving files**

```sh
popc -all | xargs -d '\n' mv -t [to_dir]
```
