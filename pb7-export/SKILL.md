---
name: pb7-export
description: 把 PowerBuilder 7 的 PBL 中的对象导出为源码文件（.srw .srd .sru .srm .srf .srs 等），或列出 PBL 中有哪些对象。用于"导出 PBL""同步源码""PBL 里有哪些对象""看看 PBL 里 w_xxx 现在的代码"，以及确认源码目录与 PBL 是否一致。也用于诊断导出结果和 PB IDE 导出不一致的问题。只读 PBL，不会修改 PBL。不负责导入（用 pb7-import）、生成 EXE（用 pb7-build）。只想看源码目录里某个文件时直接看文件（见 pb7-source-format），不需要导出。
---

# PB7 导出（PBL → 源码）

通过 pblbridge-cli 读取 PBL，写成源码文件。不修改任何 PBL。

## 前提

- 在工程目录（含 `pblbridge.json` 的目录）中执行；没有 `pblbridge.json` 时告诉用户先执行 `init`，不要自己猜库列表。
- 工程目录中有 `PB7-NOTES.md` 时先读它：本工程的源码目录、编码、版本库约定和已知问题写在那里。
- 同一时间只运行一个 PblBridge 命令（ORCA 是进程内单个 DLL），不要并行调用。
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

## 流程

1. 不确定对象名时先列出：`& $cli list --json --quiet [名称通配] [--lib <PBL>] [--type <类型>]`
2. **导出前检查源码目录**：源码目录是 `pblbridge.json` 的 `sourceDir`（`check --json` 的 `sourceDir` 也会给出），
   导出会覆盖其中的同名文件。
   - 在 git 中跟踪时：先 `git status --short -- <源码目录>`，要导出的文件有未提交的修改时，**停下来问用户**，不要覆盖。
   - 不在版本库中时：要覆盖已有文件就先问用户，或先导出到临时目录比较。
   只想看 PBL 里的版本、或和源码目录比较时，导出到临时目录：`--out <临时目录>`。
3. 导出：
   - 指定对象：`& $cli export --json --quiet w_main d_sales_*`
   - 全部：`& $cli export --json --quiet`（几百个对象通常几秒内完成）
4. 读 stdout 的 JSON：`ok`、`exitCode`、`succeeded` / `failed`、`withBinary`、`files`、`messages`
   （`messages` 里的提示转告用户）。
5. 告诉用户导出了哪些文件、写到了哪里；导出到 git 跟踪的源码目录时，用 `git status` / `git diff --stat` 说明哪些文件变了。
   含 OLE 的对象只在二进制段里有差异时，多半是 1.0.1 及以前导出的旧格式被修正了（去掉重复行），
   见 pb7-source-format 的 [references/binary-section.md](../pb7-source-format/references/binary-section.md)，把原因告诉用户。

## 规则

- 编码用配置的 `export.encoding`（默认 `ansi`，与源码目录中已有文件一致），不要临时加 `--encoding` 改成别的编码：
  `utf8` 只供阅读，换了编码整个目录都会显示为已修改。查看含中文的文件用 pb7-source-format 里的 `view`。
- 在 PowerShell 中调用时加 `--quiet`，否则 PowerShell 5.1 会把 stderr 的过程日志显示成 NativeCommandError；结果和错误都在 stdout 的 JSON 里。
- 默认按 PBL 分 `xxx_pbl\` 子目录，不要加 `--flat`：导入时靠子目录名确定目标 PBL。
- 退出码：0 成功；1 有对象失败；2 用法或配置错误；3 环境错误（ORCA、PBL 读取，常见是 PB IDE 独占打开了 PBL，返回 -7）。
- 导出会在输出目录写 `_pblbridge_export.log`（应加入 .gitignore）。
- **不要自己 `git commit`**（也不要 `git add` 暂存）：导出改变的文件留在工作区，由用户检查后提交；用户明确要求提交时才提交。

## 诊断导出

导出结果和 PB IDE 导出的不一致、或怀疑 OLE 二进制段丢失时，见 [references/diagnose.md](references/diagnose.md)。

## TODO

- [ ] 遇到 PB IDE 打开 PBL 时的实际报错后，补充处理方法
