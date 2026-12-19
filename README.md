[English](README_EN.md) | 中文

[**clifm-alternative.zsh**](https://github.com/Changes729/clifm-zsh-alternative) 是一个 zsh 拓展，以在纯命令行环境也运作 [CliFM](https://github.com/leo-arch/clifm) 工程背后的理念，方便程序员管理自己的文件。

用户可以通过 `pushc` 实现对路径的入栈操作，`popc` 实现对路径的出栈，而 `listc` 则可以查看栈内的所有路径。

脚本中还有一个空行回车时，自动调用 `ls` 以显示当前路径下所有文件内容的功能。



## 感谢 [CliFM](https://github.com/leo-arch/clifm) 项目

非常感谢 CliFM 项目在交互上做出的创新。

传统 Linux 仅支持 `pushd` 和 `popd`， 大多数用户会选择 `cd -` 来完成工作目录的切换。

但是当下时代，少有程序员会真的在一台电脑上仅使用一个终端（Terminal）。

CliFM 项目，在 Shell 界面最大的价值，在于常驻文件夹信息，并提供了文件选择和文件指代  `sel` ， 解决了命令行模式下路径输入的困难。



本工程旨在通过一个 `zsh` 拓展，将 CliFM 的交互创新，部分迁移到纯命令行的环境。

| Interaction  | CliFM                                               | cli                                                          |
| ------------ | --------------------------------------------------- | ------------------------------------------------------------ |
| 常驻目录视图 | 有一个常驻文件夹视图，带有 ELN 标号                 | 空行自动输入 ls 查看当前目录。<br />ELN 标号可以通过 ls \| nl 获取。 |
| 文件选择     | 使用 `s ELN` 实现文件选择                           | 使用 `pushc` 将路径压入栈                                    |
| 文件操作     | 通过命令行操作如 `cp`、`mv` 配上 `sel` 批量操作文件 | 使用 `popc [num]` 配合管道或者 `xargs` 完成操作              |
| 多工作区协同 | 内置多工作区                                        | 使用 ZSH 全局变量和继承传递变量，terminal 就是工作区         |



## 环境要求

- zsh（在 5.9 上开发测试；交互功能依赖 ZLE）
- GNU coreutils 的 `readlink -f`

*未测试内容*

> 此处为 AI 添加的内容。但我认为，多线程冲突并不是一个显著的问题，因为此项目解决的是 人的交互，而非机器自动化。

- 可选（加锁）：zsh 的 `zsh/system` 模块（`zsystem flock`）或 util-linux 的
  `flock(1)`；两者都缺失时工具仍可用（单行原子追加 + `mv` 原子替换），
  只是没有严格互斥。



## 安装

方式一（推荐）：直接下载单文件，无需克隆整个工程：

```zsh
mkdir -p ~/.zsh && curl -fsSL -o ~/.zsh/clifm-alternative.zsh \
  https://raw.githubusercontent.com/Changes729/clifm-zsh-alternative/main/clifm-alternative.zsh
```

（也可以把 `curl -fsSL -o` 换成 `wget -O`。）

方式二：克隆整个工程，然后使用仓库内路径：

```zsh
git clone https://github.com/Changes729/clifm-zsh-alternative.git
```

在 `~/.zshrc` 加一行（对应你选择的安装方式的文件路径），然后重启 shell 或 `exec zsh`：

```zsh
source ~/.zsh/clifm-alternative.zsh                            # 方式一
# 或
source /path/to/clifm-zsh-alternative/clifm-alternative.zsh   # 方式二
```

可选配置——写在 `source` 那一行**之前**：

```zsh
CLIFM_BUFFER="$HOME/.local/share/clifm/buffer"   # buffer 文件（默认即此）
CLIFM_EMPTY_LINE_CMD='ls'                        # 空行回车时执行的命令
```



## 用法

### pushc —— 把绝对路径压入共享 buffer

```zsh
pushc src README.md        # 多参数，相对/绝对路径均可
pushc .                    # 记住当前目录
find . -name '*.log' | pushc   # 管道输入：每行一个路径
```

- 所有路径经 `readlink -f` 规范化（符号链接会被解析成真实目标）。
- 目录在 push 时判断一次并补 `/`；buffer 只存纯字符串。
- 无法解析的路径跳过并报警到 stderr，整体退出码 `1`；含换行的路径直接拒绝
  （会破坏按行存储的格式）。



### popc —— 从 buffer 弹出（LIFO）

```zsh
popc        # 弹出最近一条并打印
popc 3      # 弹出 3 条（不足 3 条时全部弹出）
popc -all   # 弹出全部条目并打印（buffer 清空）
```

- 弹出的条目按弹出顺序（最后 push 的最先）打印到 stdout，可以继续接管道：
  `popc | xargs -I{} du -sh {}`。
- buffer 为空时**无任何输出**（stdout 和 stderr 都静默），退出码 `0`。



### listc —— 查看 buffer

```zsh
listc       # 按存储顺序（旧 → 新）打印全部条目
```



### 空行回车执行 `ls`

在交互 shell 中 source 本文件后，空行（或纯空白行）回车会直接执行 `ls` 并重绘提示符。命令由 widget 直接执行——**不进 history**；非空行行为与原来完全一致。`^M`（Enter）和 `^J` 均已绑定——仅当其当前绑定为默认 `accept-line` 时才接管，绝不覆盖自定义键位（此时会打印提示）。

## 其他操作说明

**01 文件移动**

```sh
popc -all | xargs -d '\n' mv -t [to_dir]
```
