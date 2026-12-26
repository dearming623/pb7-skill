---
name: pb7-build
description: 用 PowerBuilder 7 的现有 PBL 在副本中全量重建并生成 EXE / PBD，用于编译检查或打包，不启动程序。用于"生成 EXE""打包""编译检查""全量重建能不能通过"。不导入源码：源码改过时先用 pb7-import。要生成后直接运行程序时用 pb7-run。
---

# PB7 生成（PBL → EXE，不启动）

`build --no-import`：把库列表中的 PBL 复制到应用 PBL 目录下的 `.pb7-run\时间\`，
在副本中全量重建并生成 PBD / EXE。**不修改原 PBL**，不启动程序。

## 前提

- 在工程目录（含 `pblbridge.json` 的目录）中执行。
- 工程目录中有 `PB7-NOTES.md` 时先读它：本工程的库列表、已知问题和参考耗时写在那里。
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
   不要省略 `--no-import` 让 build 顺带导入：那样会导入整个源码目录且跳过 plan 确认。
2. **生成**：`& $cli build --no-import --json --quiet [--keep <n>]`（全量重建，通常几秒到几十秒，视 PBL 数量和大小而定）
3. **结果**：
   - 成功：告诉用户 EXE 路径（`executable`）和运行文件目录（`buildDirectory`）
   - 失败：读顶层 `compileMessages`，按 pb7-import 的 [compile-errors.md](../pb7-import/references/compile-errors.md) 对应到源码；
     修改源码后要先走 pb7-import，再重新 build
   - 失败时 `error` 字段是全部错误的原文，可能很长；按 `object` 分组汇总给用户，不要整段贴出
   - **大量 C0001 `Illegal data type`**：几乎总是库列表缺了 PBL（基类所在的库），先查库列表，不要去改源码

## 规则

- 必须带 `--no-import`。
- `--keep <n>` 只保留最近 n 份运行文件，默认取配置 `run.keepBuilds`；正在运行的程序锁住的目录会跳过。
- `.pb7-run\` 建在应用 PBL 所在目录下，每份包含全部 PBL 副本和 PBD（比全部 PBL 加起来还大），失败的生成也会留下目录。
  它不能提交到版本库。
- 库列表中有同名 PBL 时无法生成，告诉用户调整库名。
- 退出码：0 成功；1 编译或生成失败；2 用法或配置错误；3 环境错误。
