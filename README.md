# PB7 Skills（Claude Code）

基于 `pblbridge-cli.exe` 的一组 Claude Code skills，让 Claude 能导出、修改、导入、生成和运行 PowerBuilder 7 工程。

本项目只有 skill 说明文件和一个 CLI 安装脚本。CLI 本身从 [PblBridge 发布页](https://github.com/dearming623/PblBridge/releases) 获取：
skill 第一次使用时找不到 CLI，会在征得你同意后自动下载安装。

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
- skill 按顺序找 CLI：环境变量 `PBLBRIDGE_CLI`（进程级、用户级），再找已下载到 `%USERPROFILE%\.pblbridge\cli\<版本>\` 的发布版（取最高版本）。
- skill 里只写通用规则。各工程特有的情况（库列表、源码目录、代码页、运行目录、已知问题）写在工程目录的 `PB7-NOTES.md`，
  skill 每次开始前会先读它。模板见 [project-template/](project-template/)。

## 安装

1. **安装 CLI（`pblbridge-cli.exe`，要求 ≥ 1.0.2）**：在本仓库目录执行安装脚本（`-Info` 只查询不下载，`-Version 1.0.2` 指定版本）：

   ```powershell
   powershell -ExecutionPolicy Bypass -File pb7-source-format\scripts\install-cli.ps1
   ```

   脚本从发布页下载最新版 zip，核对 `.sha256`，解压到 `%USERPROFILE%\.pblbridge\cli\<版本>\`，输出的 `path` 就是 CLI 的完整路径。
   不改环境变量，各工程共用这一份。
   - 跳过这一步也可以：skill 第一次使用时找不到 CLI，会告诉你要下载的版本、大小和来源，你同意后用同一个脚本安装。
     但第 2 步就要用到 CLI，所以建议先装。
   - **用自己编译的或其他位置的 CLI**：设置用户环境变量 `PBLBRIDGE_CLI`，它优先于下载的发布版：

     ```powershell
     [Environment]::SetEnvironmentVariable('PBLBRIDGE_CLI', '<目录>\pblbridge-cli.exe', 'User')
     ```

     CLI 改过名：现在是 `pblbridge-cli.exe`，原来叫 `PblBridge.Cli.exe`。`PBLBRIDGE_CLI` 指向的版本低于 1.0.2 时，
     skill 会停下来，请你更新或删除这个变量。

   skill 每次会话第一次调用 CLI 时会执行 `version --json` 检查版本。
2. 在 PB 业务工程目录生成 `pblbridge.json`。PB7 没有 PBT，用 `--libraries` 按 PB 的库搜索顺序列出**全部** PBL：

   ```powershell
   $cli = '<第 1 步输出的 path，或 PBLBRIDGE_CLI 的值>'
   & $cli init --libraries <a.pbl>,<b.pbl>,... --source <源码目录> --workdir <运行目录>
   ```

   - 应用 PBL 和**祖先对象 / 基类所在的 PBL** 都要列出。工程里现成的库列表文件不一定完整，漏了基类所在的 PBL 时
     build 会报大量 C0001 `Illegal data type`。
   - 编码保持默认的 `ansi`，与源码目录中已有文件一致。
   - 再执行 `& $cli check` 确认环境。`pblbridge.json` 里有本机的 ORCA 路径，是否提交由团队决定。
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
