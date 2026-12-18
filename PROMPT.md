# Task Prompt

I need to extend zsh functionality with the following requirements:

1. Pressing Enter on an empty line should directly invoke `ls`.
2. Implement `pushc` and `popc`:
   - `pushc` accepts relative or absolute paths. Each input path must be converted
     to an absolute path with `readlink -f {}`, then stored in a global buffer
     (synchronized across all terminal instances). Supports multiple arguments and
     piping.
   - `popc` can be called without arguments, or with a number `n` meaning how many
     entries to pop. If there is nothing to pop, it must not produce any output.
     With argument `-all`, clear the buffer.
   - `listc` shows everything currently in the buffer.
3. All functions must be wrapped in a single shell file; `.zshrc` references it
   via `source`.
4. To make file vs. directory explicit, every directory entry must end with `/`.
   Implement this as a single check at push time; the buffer stores plain strings
   only.
5. Add an English version of this prompt.
6. Write a README, bilingual (Chinese and English), explaining what this tool is
   and how to use it. English comes first. The README must reference the
   corresponding prompt.
