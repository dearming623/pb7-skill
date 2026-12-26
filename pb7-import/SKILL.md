---
name: pb7-import
description: 把 PowerBuilder 7 源码文件（.srw .srd .sru .srm .srf .srs 等）导入并编译到 PBL，并根据编译错误修改源码后重新导入。用于"导入 PBL""把改动编译进 PBL""修编译错误""新增窗口/数据窗口到 PBL"。会覆盖 PBL 中的同名对象（默认先备份）。不负责导出（用 pb7-export）、生成或运行 EXE（用 pb7-build / pb7-run）。编辑源码前先读 pb7-source-format。
---

# PB7 导入（源码 → PBL）

导入会**覆盖 PBL 中的同名对象**。严格按下面的顺序执行，不要跳过 plan。

## 前提

- 在工程目录（含 `pblbridge.json` 的目录）中执行；库列表包含应用的全部 PBL（ORCA 编译需要完整库列表和当前应用）。
- 工程目录中有 `PB7-NOTES.md` 时先读它：本工程的库列表、编码、版本库约定和已知问题写在那里。
- 同一时间只运行一个 PblBridge 命令，不要并行调用。
- 修改 `.sr*` 文件前先读 **pb7-source-format**（含中文的文件要用 `view` / `edit`，保持 ANSI 编码）。
- PowerShell 每次调用都先取 CLI 路径：

  ```powershell
  $cli = @($env:PBLBRIDGE_CLI, [Environment]::GetEnvironmentVariable('PBLBRIDGE_CLI', 'User')) + @(Get-ChildItem "$env:USERPROFILE\.pblbridge\cli\*\pblbridge-cli.exe" -ErrorAction SilentlyContinue | Sort-Object { try { [version]$_.Directory.Name } catch { [version]'0.0' } } -Descending | ForEach-Object FullName) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
  ```
- 本次会话第一次用 CLI 时先检查（不要自己改环境变量）。`$cli` 依次取进程和用户级的 `PBLBRIDGE_CLI`，
  再取已下载到 `%USERPROFILE%\.pblbridge\cli\<版本>\` 的发布版（版本最高的）：
  - `$cli` 为空：没有设置 `PBLBRIDGE_CLI`，也还没下载过发布版。先查询最新发布版：
    `powershell -ExecutionPolicy Bypass -File <skills 目录>\pb7-source-format\scripts\install-cli.ps1 -Info`
    （`<skills 目录>` 是本 skill 目录的上一级）。把版本、文件名、大小、来源（GitHub dearming623/PblBridge 的发布页）
    和安装目录告诉用户，**用户同意后**去掉 `-Info` 再运行一次完成安装（下载、核对 SHA256、解压），然后重新取 `$cli`。
    用户不同意时停下来，请用户自己把 `PBLBRIDGE_CLI` 设为 `pblbridge-cli.exe` 的完整路径。
  - `$cli` 不为空：检查版本 `& $cli version --json --quiet`，要求 `version` ≥ 1.0.2（报“未知命令：version”、退出码 2 说明是 0.1.x）。
    版本不够时停下来：`$cli` 来自 `PBLBRIDGE_CLI` 的，告诉用户这个环境变量指向旧版本，请用户更新或删除它；
    来自 `.pblbridge\cli` 的，按上一条征得同意后安装最新版。
    （版本要求的原因：0.1.x 整批导入可能让 ORCA 直接崩溃；1.0.1 及以前导入含 OLE 的对象，每往返一次 OLE 数据就会多一段。）

## 流程

1. **确认范围**：只导入改过的文件，不要默认导入整个源码目录。
   源码目录在 git 中跟踪时，用 `git status --short -- <源码目录>` 找改过的 `.sr*` 文件，其中有不是本次会话改的文件时，
   问用户要不要一起导入；不在版本库中时，只导入本次会话改过的文件，其他文件问用户。
   - **检查对象结构是否完整**：本次会话改过或新建的文件，导入前对照 pb7-source-format 的“必须遵守”再看一遍：
     文件头、`type … end type` 声明、`forward prototypes` 与实现、各种 `end …` 结束语句都在。
     结构残缺的源码（例如 `.sru` 只有事件、没有 `type` 声明）会让 ORCA 直接崩溃，工具目前拦不住。
2. **预览**：`& $cli plan --json --quiet <文件...>`
   - `files`：每个文件的 `object`、`library`（目标 PBL）、`action`（overwrite / 新建）、`duplicateElsewhere`、`encoding`、`hasBinary`
   - 汇总：`count`、`overwrite`、`duplicateElsewhere`、`librariesToCreate`、`librariesToAdd`、`updatePbt`
   - `noTarget`：找不到目标 PBL 的文件（需要 `--default-lib` 或移到 `xxx_pbl\` 目录）
3. **确认**：出现下列任一情况时，把 plan 结果告诉用户，等用户确认后再导入：
   - 会新建 PBL（`librariesToCreate` 非空）或改写 PBT（`updatePbt`）
   - 与另一个 PBL 中的对象重名（`duplicateElsewhere` > 0）
   - 一次导入超过 10 个文件
   - 目标 PBL 和用户预期不一致

   只覆盖用户让你改的那几个对象时，可以直接继续，但要说明覆盖了哪些对象。
4. **检查 PB IDE**：每次导入前都查 PB 7 IDE 是否在运行：
   `Get-Process -Name pb70, pb070 -ErrorAction SilentlyContinue`（`PB7-NOTES.md` 写了 IDE 进程名时以它为准）。
   - 有进程：**停下来，不要导入**。告诉用户 PB IDE 正在运行，请在 IDE 中关闭目标 PBL 所在的工作区（或退出 IDE），
     等用户回复已关闭后再查一次，没有进程了再导入；用户说 IDE 里没打开这些 PBL、坚持继续时，可以导入。
   - 没有进程：直接继续，不需要再提醒用户。
   - 不要在导入之后才提醒，也不要自己结束 PB IDE 进程。
5. **导入**：`& $cli import --json --quiet <文件...>`
   - 默认整批导入并备份 PBL（`xxx.pbl.bak_时间`，同一秒内多次导入时加 `_2`、`_3` 后缀；路径在 `import.messages` 里）。不要加 `--no-backup`，除非用户明确要求。
   - 整批导入只要返回错误，工具就把整批对象全部改为逐个重新导入（有编译错误时会慢一些，但每个文件都有准确的编译信息），
     不需要再手动加 `--one-by-one`。带 `ProxyName` 的对象不参与整批，在整批之后逐个导入。
   - 含 OLE 二进制段的文件：消息里出现“OLE 数据段有 N 行是旧版本导出时重复写出的，导入前已去掉”是正常的，
     说明这个文件是 1.0.1 及以前导出的，工具已经自动修正；不需要改文件，见 pb7-source-format 的
     [references/binary-section.md](../pb7-source-format/references/binary-section.md)。
   - **ORCA 崩溃**：stdout 为空、退出码是 139 或 -1073741819 时，是 pborc70.dll 内部崩溃，不是普通的编译错误。
     先检查这批文件的结构是否完整（见第 1 步）；再去掉 `--quiet`、加 `--verbose --one-by-one` 重跑，
     stderr 中最后处理的对象就是出问题的那个。把它告诉用户，并说明导入前的备份在哪里（崩溃前已经生成；没有 JSON 时在目标 PBL 旁边找最新的 `xxx.pbl.bak_时间`）。
6. **处理编译错误**：退出码 1 时读 `import.files[]` 中 `ok` 为 false 的文件的 `compileMessages`
   （导入的编译错误不在顶层），见 [references/compile-errors.md](references/compile-errors.md)。
   修改源码后回到第 2 步。同一个错误修改 3 次仍未解决时停下来，把错误和尝试过的修改告诉用户。
   - **导入失败不会回滚**：编译不通过的源码仍然会写进 PBL，这个对象在 PBL 里处于编译不过的状态。
     必须修好后重新导入；放弃修改时，告诉用户可以用备份 `xxx.pbl.bak_时间` 恢复，或重新导入修改前的源码。
7. **汇报**：导入了哪些对象、到哪些 PBL、备份文件在哪里、是否新建了 PBL / 写回了 PBT。
   有对象仍处于编译失败状态时必须明确告诉用户。

## 规则

- **不要自己 `git commit`**（也不要 `git add` 暂存）：改过的源码和 PBL 留在工作区，由用户检查后提交；用户明确要求提交时才提交。
  PBL 也在版本库中跟踪时，导入后 `git status` 会显示 PBL 已修改：提醒用户源码和 PBL 要一起提交。
- 退出码：0 成功；1 有对象失败；2 用法或配置错误（未修改任何文件）；3 环境错误；130 已取消。
- 同一目标 PBL 的同一对象有多个源码文件时会拒绝导入：找出重复的文件，问用户保留哪个。
- 导入完成后不要自动 build / run；用户要求时再用 pb7-build / pb7-run。
- 每次导入都会生成整个目标 PBL 的备份（`*.pbl.bak_*`，应加入 .gitignore）。备份多了提醒用户清理，不要自己删除。
- 导入会在源码目录写 `_pblbridge_import.log`（应加入 .gitignore）。
- 速度：导入少量对象通常几秒内完成，不需要为速度跳过 plan。
- `--rebuild`（导入后全量重建原 PBL）耗时长且修改原 PBL，只在用户要求时使用；只想检查能否编译通过时用 pb7-build（在副本中重建）。

## TODO

- [ ] 补充"导入后校验不通过"的常见原因
