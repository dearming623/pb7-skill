---
name: pb7-run
description: 用 PowerBuilder 7 的现有 PBL 生成 EXE 并直接启动程序（相当于 PB IDE 的 F5 运行）。用于"运行""跑起来看看""启动程序""F5"。不导入源码：源码改过时先用 pb7-import。只想编译检查、不启动时用 pb7-build。
---

# PB7 运行（PBL → EXE → 启动）

`run --no-import`：与 pb7-build 相同（在 `.pb7-run\时间\` 副本中全量重建、生成 EXE），
成功后在运行目录中启动程序，不等待其退出。生成失败时不会启动。

## 前提

- 有 `pblbridge.json`，并配置了运行目录 `run.workingDir`（程序配置文件及外部 DLL 所在目录），或用 `--workdir` 指定。
- 在工程目录（含 `pblbridge.json` 的目录）中执行。
- 工程目录中有 `PB7-NOTES.md` 时先读它：本工程的运行目录、程序依赖的配置文件 / DLL、启动后会连接什么，都写在那里。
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
- 同一时间只运行一个 PblBridge 命令。

## 流程

1. **检查源码是否已导入**：本次会话改过 `.sr*` 文件但还没导入时，先问用户是否先用 pb7-import 导入。
2. **检查是否已在运行**：用 `Get-Process` 按 EXE 名查一下，有的话告诉用户进程号，不要自己结束它。
3. **启动前确认**：本次会话第一次运行，或运行目录、参数和上次不同时，**先停下来**告诉用户下面几点，等用户回复同意后再运行：
   - 会在本机启动哪个程序（EXE 名）、运行目录、命令行参数
   - 程序会读运行目录中的哪些配置文件（如 `.ini`），以及可能连接什么（数据库、打印机、钱箱等外设）：
     `PB7-NOTES.md` 里写了就照它说；没写就列出运行目录中的 `.ini` 文件，并说明不确定会连接什么
   - 是否已有同名程序在运行（第 2 步的结果）

   用户说"运行""跑起来看看"只表示想运行，**不能代替这一步**；这一步的说明也不能放到启动之后再补。
   同一会话中再次运行、运行目录和参数都没变时，可以直接运行。
4. **运行**：`& $cli run --no-import --json --quiet [--workdir <目录>] [--args <参数>] [--keep <n>]`
   - 生成后启动程序就返回，不等程序退出（耗时与 pb7-build 相同）；程序在调用结束后继续运行。
   - 退出码只反映导入、生成和启动是否成功，不反映程序之后运行得怎样。
   - 如果调用一直不返回、要等程序关闭后才结束，说明 CLI 低于 0.2.0（`version` 的 `features` 里没有 `run-detached`），让用户更新 pblbridge-cli。
5. **结果**：
   - 成功：告诉用户已启动，给出 EXE 路径（`executable`）、进程号（`processId`）和运行目录（`workingDirectory`）。程序是图形界面，Claude 无法操作，请用户自己测试。
   - 失败：与 pb7-build 相同，读 `compileMessages`，修改源码后先 pb7-import 再重新运行。

## 规则

- 必须带 `--no-import`。
- 不要为了"验证能否编译"而用 run：那是 pb7-build 的事，run 会真的启动程序。
- 不要自己结束已启动的程序；用户要求时再按 PID 结束。
- 程序会使用运行目录中的配置文件，可能连接真实的数据库或外设：启动前按第 3 步说明并等用户同意，不要先启动再说明。
- 退出码：0 已启动；1 编译或生成失败（未启动）；2 用法或配置错误；3 环境错误。

## TODO

- [ ] 确认运行目录缺少配置文件 / DLL 时的报错，补充处理方法