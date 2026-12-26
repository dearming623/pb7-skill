# 编译错误处理

## 错误在 JSON 的哪里

| 命令 | 位置 |
|---|---|
| `import` | `import.files[]` 中 `ok: false` 的文件的 `compileMessages` |
| `build` / `run` | 顶层 `compileMessages`（全量重建的全部错误） |

每条 `compileMessages`：

| 字段 | 含义 |
|---|---|
| `library` | PBL（整批导入时可能为 null；build 时是 `.pb7-run` 副本的路径，对应同名的原 PBL） |
| `object` | 对象名 |
| `script` | 出错位置，如 `Event: w_xxx::ue_scroll`、`Function Source`、`Forward Declarations`、`Instance Variables` |
| `level` | `error` / `warning` |
| `line` / `column` | **相对于该脚本**的行号；列号目前总是 0 |
| `code` | PB 错误码，如 C0015 |
| `message` | 错误内容（英文） |

## 把行号对应到源码文件

行号不是文件行号。事件/函数的实现头行（`event xxx;` / `function … xxx(…);`）为第 1 行：

1. 在源码文件中找到实现头行（行首 `event <名称>` / `function` / `subroutine`，不是文件开头 `forward prototypes` 段里的原型）。
   用 Grep 搜 `^event ue_scroll` 这类模式最快。
2. **文件行号 = 头行的文件行号 + line − 1**

例：`Event: w_xxx::ue_scroll` 第 6 行；`event ue_scroll(...)` 在文件第 222 行 → 错误在第 227 行（已实测验证）。

TODO：`Forward Declarations`、`Instance Variables`、`Function Source`（全局函数 .srf）的行号起点尚未验证。

## 常见错误码

| 错误码 | 含义 | 常见原因 / 处理 |
|---|---|---|
| C0001 | Illegal data type: xxx | 类型 xxx 找不到。**大量出现时几乎总是库列表缺 PBL**（常见是漏了祖先对象 / 基类所在的 PBL，一漏就是几十上百个错）。先用 `& $cli list xxx` 看它在不在库列表中；不在时检查工程目录中没列进库列表的 PBL，告诉用户补进 `pblbridge.json` 的 `libraries` |
| C0015 | Undefined variable: xxx | 变量拼错或未声明；xxx 是窗口/对象名时，同上，可能是该对象自身编译失败或库列表缺 PBL |
| C0031 | Syntax error | 语法错误；常常是前面的 C0015 引起的连锁错误，先修第一个错误 |
| C0020 | Function with no return value used in expression | 调用了无返回值的函数/事件作为表达式，多为连锁错误 |
| C0003 | Condition for if statement must be a boolean | 条件表达式类型不对，多为连锁错误 |
| C0114 | 缺少结束语句 | 缺 `end function` / `end event` 等（含中文的源码曾因 ORCA 截断出现，工具已处理） |

**先修每个对象的第一个错误**，后面的常常是连锁错误，修好第一个后重新导入再看。

## 引用顺序问题

整批导入时 ORCA 会处理对象间（含循环）引用。逐个导入时找不到被引用对象的错误，可能只是顺序问题：
工具会多轮重试（最多 5 轮），只看最后一轮仍失败的对象。
