# PB7 Skills（Claude Code）

基于 `pblbridge-cli.exe` 的一组 Claude Code skills，让 Claude 能导出、修改、导入、生成和运行 PowerBuilder 7 工程。

本项目只有 skill 说明文件。CLI 的源码在另一个项目 pb7-zone（`src\PblBridge.Cli`），需要先在那里编译。

| Skill | 方向 | 会修改什么 | 对应命令 |
|---|---|---|---|
| `pb7-export` | PBL → 源码 | 只写源码目录 | `list` / `export` / `diag` |
| `pb7-import` | 源码 → PBL | **覆盖 PBL 中的同名对象**（默认先备份） | `plan` / `import` |
| `pb7-build` | PBL → EXE | 只写 `.pb7-run\时间\` 副本，不动原 PBL | `build --no-import` |
| `pb7-run` | PBL → EXE → 启动 | 同 build，并启动程序 | `run --no-import` |
| `pb7-source-format` | 查看 / 修改源码 | 只改源码文件，保持原编码 | `view` / `edit` |

约定：

- 源码文件保持原来的 ANSI 编码。含中文的文件 Claude 的 Read / Edit 工具处理不了，用 CLI 的 `view` / `edit`（按原编码读写，未修改的字节保持不变）。
- build / run **不导入源码**。源码改过后，先走 `pb7-import`，再 build / run，导入的确认步骤不会被绕过。
- 公共逻辑（32 位、`pblbridge.json`、ORCA 单任务）都在 CLI 里，skill 只描述流程和规则。
- skill 用环境变量 `PBLBRIDGE_CLI` 找到 CLI（PowerShell：`& $cli ...`）。
- skill 里只写通用规则。各工程特有的情况（库列表、源码目录、代码页、运行目录、已知问题）写在工程目录的 `PB7-NOTES.md`，
  skill 每次开始前会先读它。模板见 [project-template/](project-template/)。

## 安装

1. 取得 `pblbridge-cli.exe`，任选一种：
   - **下载发布版**：从 [PblBridge Releases](https://github.com/dearming623/PblBridge/releases) 下载 `PblBridge-<版本>.zip`
     （同目录的 `.zip.sha256` 用来核对：`Get-FileHash <zip> -Algorithm SHA256`），解压到一个固定目录。
   - **自己编译**：编译 pb7-zone 项目中的 `PblBridge.sln`（Release），exe 在 `<pb7-zone>\src\PblBridge.Cli\bin\Release\net48\`。

   然后设置用户环境变量 `PBLBRIDGE_CLI` 为 `pblbridge-cli.exe` 的完整路径：

   ```powershell
   [Environment]::SetEnvironmentVariable('PBLBRIDGE_CLI', '<目录>\pblbridge-cli.exe', 'User')
   ```

   skill 依次取进程里的和用户级的 `PBLBRIDGE_CLI`，用第一个指向的文件确实存在的值，所以改了用户环境变量后不重启 Claude 也能用。
   CLI 改过名：现在是 `pblbridge-cli.exe`，原来叫 `PblBridge.Cli.exe`（已不再生成），指向旧文件名的路径要改掉。

   **要求 pblbridge-cli ≥ 1.0.2**。skill 每次会话第一次调用时会执行 `version --json` 检查，版本不够时会停下来。
   自己确认：`& $env:PBLBRIDGE_CLI version`（0.1.x 没有这个命令，会报“未知命令：version”）。
2. 在 PB 业务工程目录生成 `pblbridge.json`。PB7 没有 PBT，用 `--libraries` 按 PB 的库搜索顺序列出**全部** PBL：

   ```powershell
   & $env:PBLBRIDGE_CLI init --libraries <a.pbl>,<b.pbl>,... --source <源码目录> --workdir <运行目录>
   ```

   - 应用 PBL 和**祖先对象 / 基类所在的 PBL** 都要列出。工程里现成的库列表文件不一定完整，漏了基类所在的 PBL 时
     build 会报大量 C0001 `Illegal data type`。
   - 编码保持默认的 `ansi`，与源码目录中已有文件一致。
   - 再执行 `& $env:PBLBRIDGE_CLI check` 确认环境。`pblbridge.json` 里有本机的 ORCA 路径，是否提交由团队决定。
3. 把 [project-template/PB7-NOTES.template.md](project-template/PB7-NOTES.template.md) 复制到 `pblbridge.json` 所在目录，
   命名为 `PB7-NOTES.md`，按工程实际情况填写（模板里每一节都写了要填什么）。
   最要紧的是代码页、是否混有其他代码页的字节、运行时会连接什么。不填也能用，但 skill 只能按通用规则判断。
4. 在业务工程的 `.gitignore` 中加入（`.pb7-run` 建在应用 PBL 所在目录下）：

   ```
   .pb7-run/
   *.pbl.bak_*
   _pblbridge_*.log
   diag_*/
   *.pblbridge-edit.tmp
   ```
5. 把本目录下的五个 `pb7-*` skill 文件夹复制到 PB 业务工程的 `.claude\skills\`（随工程提交，团队共享），
   或 `%USERPROFILE%\.claude\skills\`（只给自己用）。`project-template\` 不是 skill，不用复制。
6. **在业务工程目录（`pblbridge.json` 所在目录）启动 Claude Code**。在仓库根目录启动时，子目录里的 skill 要等 Claude 读写了该目录的文件才加载，
   开着沙箱时不加载。

本项目只存放 skill 源文件，不放在本项目的 `.claude\skills\`：在这里修改 skill 时不需要触发它们。
