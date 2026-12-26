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
  $cli = @($env:PBLBRIDGE_CLI, [Environment]::GetEnvironmentVariable('PBLBRIDGE_CLI', 'User')) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
  ```
- 本次会话第一次用 CLI 时先确认 `$cli` 不为空：为空说明 `PBLBRIDGE_CLI` 没设置，或指向的文件不存在（例如还是改名前的 `PblBridge.Cli.exe`），
  停下来请用户把它设为 `pblbridge-cli.exe` 的完整路径，不要自己改环境变量。不为空时再检查版本：`& $cli version --json --quiet`，要求 `version` ≥ 1.0.2。
  报“未知命令：version”（退出码 2）说明是 0.1.x。版本不够时停下来，请用户更新并重新编译 pblbridge-cli。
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
