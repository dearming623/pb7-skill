---
name: pb7-source-format
description: PowerBuilder 7 源码文件（.sra .srw .srd .sru .srm .srf .srs .srq .srp .srj .srx）的格式规则，以及在保持原有 ANSI 编码的前提下查看和修改这些文件的方法。阅读、编写或修改任何 PB7 源码文件之前使用，包括新建窗口、数据窗口、用户对象、函数，修改事件脚本，以及解释 PB 源码结构，避免改坏文件、改变编码导致无法导入或 OLE 控件丢失。
---

# PB7 源码格式与编辑方法

改完的文件要保证以后能用 pb7-import 导回 PBL，并且**保持文件原来的编码（ANSI，系统代码页）**。
下面的规则违反任何一条，都可能导致导入失败、乱码或数据丢失。

## 只改源码，不自动导入、不提交

这个 skill 只负责修改 `.sr*` 文件。用户只让你改源码（如“把 xx 改成 yy”）时，改完就停下，
**不要**接着执行 plan / import，也不要转去用 pb7-import：导入会覆盖 PBL 中的对象，必须由用户要求。
汇报时说明修改还在源码里、还没进 PBL，需要时可以让你导入。
用户在同一个请求里明确要求导入（如“改完导入 PBL”“改好编译进去”）时，再按 pb7-import 的流程导入。

同样，**不要自己 `git commit`**（也不要 `git add` 暂存）：改过的文件留在工作区，由用户检查后提交；用户明确要求提交时才提交。

## 调用 CLI

PowerShell 每次调用都要先取 CLI 路径（Shell 状态不保留；桌面应用重启前进程里可能还没有这个环境变量）：

```powershell
$cli = @($env:PBLBRIDGE_CLI, [Environment]::GetEnvironmentVariable('PBLBRIDGE_CLI', 'User')) + @(Get-ChildItem "$env:USERPROFILE\.pblbridge\cli\*\pblbridge-cli.exe" -ErrorAction SilentlyContinue | Sort-Object { try { [version]$_.Directory.Name } catch { [version]'0.0' } } -Descending | ForEach-Object FullName) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
```

本次会话第一次用 CLI 时先检查（不要自己改环境变量）。`$cli` 依次取进程和用户级的 `PBLBRIDGE_CLI`，
再取已下载到 `%USERPROFILE%\.pblbridge\cli\<版本>\` 的发布版（版本最高的）：
- `$cli` 为空：没有设置 `PBLBRIDGE_CLI`，也还没下载过发布版。先查询最新发布版：
  `powershell -ExecutionPolicy Bypass -File <skills 目录>\pb7-source-format\scripts\install-cli.ps1 -Info`
  （`<skills 目录>` 是本 skill 目录的上一级）。把版本、文件名、大小、来源（GitHub dearming623/PblBridge 的发布页）
  和安装目录告诉用户，**用户同意后**去掉 `-Info` 再运行一次完成安装（下载、核对 SHA256、解压），然后重新取 `$cli`。
  用户不同意时停下来，请用户自己把 `PBLBRIDGE_CLI` 设为 `pblbridge-cli.exe` 的完整路径。
- `$cli` 不为空：检查版本 `& $cli version --json --quiet`，要求 `version` ≥ 1.0.2（报“未知命令：version”、退出码 2 说明是 0.1.x）。
  版本不够时停下来：`$cli` 来自 `PBLBRIDGE_CLI` 的，告诉用户这个环境变量指向旧版本，请用户更新或删除它；
  来自 `.pblbridge\cli` 的，按上一条征得同意后安装最新版。

工程目录（含 `pblbridge.json` 的目录）中有 `PB7-NOTES.md` 时先读它：本工程的代码页、含中文的文件、
是否混有其他代码页的字节，以及写入中文的规则都写在那里。

## 查看和修改源码文件

`.sr*` 文件通常大部分是纯 ASCII，少数含中文等非 ASCII 字符（ANSI 编码，同一文件里还可能混有另一种代码页的字节）。

| 操作 | 纯 ASCII 文件，且修改内容也只有 ASCII | 含中文的文件，或要写入中文 |
|---|---|---|
| 查看 | Read 工具 | `& $cli view <文件> [--offset <行>] [--limit <行数>]` |
| 修改 | Edit 工具 | `& $cli edit <文件> --edits <JSON 文件>` |
| 搜索 | Grep 工具（ASCII 关键字） | Grep 工具（ASCII 关键字）；中文关键字搜不到，用 view 看 |

- Read 工具提示 “not valid UTF-8” 或显示 �，就是含中文的 ANSI 文件：Edit / Write 会拒绝修改它，改用 view / edit。
- **绝不**用 Edit 工具往 ASCII 文件里写中文（文件会变成 UTF-8，改变了编码）；也不要用 PowerShell 的
  `Set-Content` / `Out-File` 写 `.sr*` 文件。

### 用 edit 修改

1. 用 `view` 看要改的地方，照抄原文（含缩进 Tab 和 `~{XX}` 标记）。
2. 用 Write 工具把修改内容写到临时目录（不要写进工程），UTF-8 JSON：

   ```json
   [
     {"old": "\t\tls_name = 'Price Cut'\n", "new": "\t\tls_name = 'Price Cut X'\n"},
     {"old": "ls_desc = '部門折扣'", "new": "ls_desc = '部門折讓'"}
   ]
   ```

   - `old` 必须在文件中只出现一次（加前后文使其唯一）；要全部替换时加 `"all": true`。
   - 换行写 `\n`，会自动换成文件的 CRLF。
   - 按顺序执行，任何一处失败（找不到、出现多次、字符无法用原编码表示）整个文件都不修改。
3. `& $cli edit <文件> --edits <JSON 文件> --json --quiet`，结果里 `changes[].line` 是修改所在的行号。
4. 用 `view --offset <行> --limit 10` 确认结果。

### ~{XX} 标记

`view` 把两类内容写成 `~{XX}`（XX 是原字节的十六进制）：当前代码页解不了的单个字节，以及造字区字符
（显示不出来的私用区字符）。`edit` 写回时把 `~{XX}` 还原为原字节，所以：

- 照抄 `~{XX}` 到 `old` / `new` 里，原字节就保持不变；不要删除或"修正"它们。
- `~{XX}` 只是 view / edit 的写法，不是 PB 语法；PB 字符串里的 `~hXX` 是 PB 自己的转义，两者不同。
- 文件里本来就写着的 `~hXX`（如 `DisplayData="~hC0"`、注释里的 `~hA9`）多半是导出时工具写的：当前代码页解不了的字节
  被写成 PB 转义，导入后字符串的值不变。这是文件的真实内容，**原样保留**，不要当成乱码去改或删除。

中文的细节（繁体 / 简体字符串、怎样写入简体字）见 [references/encoding.md](references/encoding.md)。

## 文件类型

| 扩展名 | 对象 | 扩展名 | 对象 |
|---|---|---|---|
| `.sra` | Application | `.srs` | Structure |
| `.srw` | Window | `.srq` | Query |
| `.srd` | DataWindow | `.srp` | Pipeline |
| `.sru` | UserObject | `.srj` | Project |
| `.srm` | Menu | `.srx` | Proxy |
| `.srf` | Function | | |

- 文件名（不含扩展名）= 对象名。新建对象时两者必须一致。
- 文件所在的 `xxx_pbl\` 子目录决定导入到哪个 PBL；新对象放到与它相关的对象所在的子目录。

## 必须遵守

1. **文件头**：第一行 `$PBExportHeader$对象名.扩展名`，可选第二行 `$PBExportComments$注释`。新建文件时照抄同类文件的格式。
2. **二进制数据段不能改**：`Start of PowerBuilder Binary Data Section : Do NOT Edit` 到文件末尾的内容
   一个字符都不要动，也不要删除。新建对象时不要编造二进制段。详见 [references/binary-section.md](references/binary-section.md)。
3. **函数/事件要有原型**：新增函数或事件时，`forward prototypes` 段里要加原型，实现段里要有对应的实现，签名一致。
4. **结束语句**：`end function` / `end event` / `end subroutine` / `end type` 等不能少。
5. **编码不变**：见上面"查看和修改源码文件"。
6. **换行**：CRLF。Edit 工具和 `edit` 命令修改已有文件时会保持 CRLF；**Write 工具新建的文件是 LF**，要按下面的方法转换。

## 新建源码文件

1. 用 Write 工具写**只含 ASCII** 的内容（中文字符串先写占位文字）。不要用 Write 写入中文：Write 生成的是 UTF-8 文件。
2. **马上把换行转成 CRLF**（Write 写出的是 LF）：

   ```powershell
   $p = '<新文件的完整路径>'
   $b = [IO.File]::ReadAllBytes($p)
   if (($b -gt 127).Count) { throw '文件含非 ASCII 字节，不能用这个方法转换' }
   $t = [Text.Encoding]::ASCII.GetString($b) -replace "`r?`n", "`r`n"
   [IO.File]::WriteAllBytes($p, [Text.Encoding]::ASCII.GetBytes($t))
   ```

   确认结果：`([IO.File]::ReadAllText($p) -replace "`r`n", '') -match "`n"` 应为 `False`（没有单独的 LF）。
3. 需要中文时，再用 `edit` 把占位文字换成中文。

## 修改建议

- 小范围替换，不要重写整个文件。
- 只改需要改的脚本，不要重排、重新缩进或"整理"其他部分：PB 导出有固定顺序，改动越小越容易核对。
- 实现顺序和 `forward prototypes` 顺序不同不算错误，导入后重新导出会恢复成 PB 的顺序。
- 不确定某种语法 PB7 是否支持时（PB7 是 2000 年左右的版本，没有后来版本的很多语法），用工程中已有代码的写法。

## TODO

- [ ] 补充 .srw / .srd / .sru 的最小结构示例（从实际导出文件中摘取）
- [ ] 补充 PB7 不支持、但后续版本支持的常见语法
- [ ] 补充 DataWindow（.srd）语法要点
