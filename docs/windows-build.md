# tree v2.3.2 — Windows 构建与测试说明（windows 分支）

## 1. 适用范围与前提

本分支为上游 POSIX 源码提供一套**非侵入式** Windows 构建层。上游 13 个 `.c` 文件与 `tree.h`、`Makefile` 均未修改。

构建环境（默认,经环境变量配置）：

| 项目 | 值 |
|---|---|
| Shell | Git Bash |
| 工具链 | `D:\dvp\mingw64`（MinGW-Builds），经 PATH 中的 `gcc` 调用 |
| 版本 | `x86_64-w64-mingw32`，GCC 16.2.0，`x86_64-posix-seh-rev1` + UCRT |

备选验证环境（非默认）：MSYS2 ucrt64 的 `x86_64-w64-mingw32-gcc.exe` 15.2.0 亦可用。若改用该环境，须先将其 `ucrt64\bin` 加入 PATH。

前提：

- 使用 Git Bash 作为 shell（Makefile.win 依赖 `mkdir -p`、`rm -rf`、`bash`）。
- `gcc` 已在 `PATH` 中并指向 `D:\dvp\mingw64\bin\gcc.exe`。构建不设置任何自定义 PATH,直接读取环境变量中的 `gcc`;可用 `CC` 显式覆盖。
- 无需 MSYS/Cygwin 运行时;产物是原生 PE。

## 2. 为什么原样编译失败

`tree` 源码把以下 POSIX 元素当作无条件可用，而 MinGW-Builds 的 mingw-w64 CRT（`D:\dvp\mingw64`）不提供（MSYS2 ucrt64 的 `crt` 包同样不提供）：

| 类别 | 缺失项 | 源码位置 |
|---|---|---|
| 头文件 | `pwd.h`、`grp.h`、`langinfo.h` | `tree.h:34/35/55` |
| 类型 | `uid_t`、`gid_t`、`u_long` | `tree.h:115-116/199` |
| 宏 | `S_IFLNK`/`S_IFBLK`/`S_IFSOCK` 等，`S_IRUSR`/`S_IXUSR` 等，`S_ISDIR`/`S_ISREG` | `tree.c:59/63`、`color.c:270` |
| 函数 | `lstat`、`readlink`、`realpath`、`nl_langinfo`、`getpwuid`、`getgrgid`、`gethostname` | `tree.c:857/928/138/611`、`hash.c:96/123` |

`sys/xattr.h` 相关代码受 `__linux__` 保护（`tree.c:811-840`），不触发。`strverscmp.c` 随源码自带，非 Linux 下正好补位。

## 3. 兼容层工作原理

`compat/` 目录提供三层修补，不改变任何源码语义：

1. **编译期**：`pwd.h`/`grp.h`/`langinfo.h` 是仅含 `#include "unix_compat.h"` 的占位头，通过 `-I compat` 优先命中；`unix_compat.h` 通过 `-include` 预注入到每个翻译单元，补齐类型与宏。
2. **链接期**：`compat.c` 提供 7 个符号的实现，消除 undefined reference。
3. **运行期**：主遍历链路（`opendir/readdir/stat/qsort/setlocale/fopen`）依赖原生 API 全部可用；缺失符号均处于旁路或可选增强位置，故功能降级而不失效。

关键：`-include compat/unix_compat.h` 必须在所有翻译单元生效，`-I compat` 必须排在头文件搜索路径首位。

## 4. 兼容层实现状态矩阵

| 符号/设施 | 状态 | 实现 | 运行期行为 |
|---|---|---|---|
| `lstat` | 已实现（等价） | 转发 `stat` | 普通文件/目录正确；符号链接失去身份 |
| `realpath` | 已实现（等价） | `_fullpath` | 路径规范化正确 |
| `nl_langinfo(CODESET)` | 已实现 | 返回 `"UTF-8"` | 管道/重定向输出保持 UTF-8 字节流 |
| 控制台字符集 | 已实现 | constructor 在 `main()` 前按 `GetConsoleOutputCP()` 设 `TREE_CHARSET` | CP936→GB2312、932→SHIFT_JIS、949→EUC-KR、950→Big5、65001→UTF-8；cmd/PowerShell 中框线正确显示 |
| `strverscmp` | 已实现（自带） | 源码 `strverscmp.c` | `-v` 版本排序正常 |
| `getpwuid`/`getgrgid` | 降级（桩） | 返回 `NULL` | `-u -g` 显示数字 uid/gid |
| `readlink` | 降级（桩） | `errno=ENOSYS`, 返回 -1 | 真符号链接被当作普通目录,不显示 `->` |
| `gethostname` | 已实现（等价） | `GetComputerNameA` | `--hyperlink` 主机名可用 |
| `S_IFLNK`/`S_IFBLK` 等 | 降级（常量） | 自定义值 | 文件系统不产生这些类型 |
| `--acl`/`--selinux` | 未实现 | `__linux__` 保护 | 选项被拒绝（Invalid argument） |
| `file_pathsep` | 未适配 | 硬编码 `/` | 反斜杠 `-P`/`-I` 模式失配 |

## 5. 构建、运行与测试

```bash
# 在仓库根目录（windows 分支）；gcc 取自 PATH，无需额外设置
make -f Makefile.win                       # 构建到 build/tree.exe
make -f Makefile.win test                  # 构建 + 两轨测试 + 归档结果
make -f Makefile.win deps                  # 运行时 DLL 依赖
make -f Makefile.win clean                 # 清理 build/
```

如需显式指定编译器（默认已指向 `D:\dvp\mingw64\bin\gcc.exe`，通常不必）：

```bash
make -f Makefile.win CC=/d/dvp/mingw64/bin/gcc.exe
```

产物全部落在 `build/`，源码根不会被 `.o` 污染。

## 6. 运行时依赖与分发

`build/tree.exe` 依赖（见 `test/results/dependencies.txt`）：

- `KERNEL32.dll`
- 12 个 `api-ms-win-crt-*-l1-1-0.dll`（UCRT API Set）

全部为 Windows 系统组件，**零第三方 DLL 依赖**。`compat.c` 已静态编入 exe，无需携带兼容层文件。`gcc -static` 无法消除上述依赖，因为它们是系统 API Set 而非用户态 DLL。单文件 exe 可直接分发运行；唯一前提是目标机具备 UCRT（Windows 10/11 内置，Windows 7/8 需 KB2999226）。

## 7. 已知限制

- 符号链接/junction 被当作普通目录遍历（`lstat→stat` + `readlink→ENOSYS`），`-l` 也无法恢复链接语义或显示 `->` 目标。
- `-u -g` 显示数字而非用户名/组名。
- `--acl`、`--selinux` 不可用。
- `-P`/`-I` 模式中的反斜杠路径分隔符不生效。
- 文件名编码来自 mingw `readdir`（`tree.c:984`），底层按系统 ANSI 代码页（`CP_ACP`，中文 Windows 恒为 936）转换，**不受 `chcp`/`SetConsoleOutputCP` 影响**。因此 65001 控制台下辅助线（UTF-8 字节）与文件名（GBK 字节）混排，文件名在该模式下不可靠。

## 8. 终端与管道使用说明

### cmd.exe

| 代码页 | 辅助线 | 中文文件名 | 结论 |
|---|---|---|---|
| **936（默认）** | 正常（GB2312 表） | 正常（GBK） | **完全符合预期，推荐，无需任何设置** |
| 65001 | 乱码（字体缺字形/UTF-8 渲染缺陷） | 正常 | 不推荐；若必须使用，将控制台字体改为新宋体/Consolas/Cascadia 或用 Windows Terminal |

程序已按控制台代码页自适应框线字符集（状态矩阵"console charset"行），936 下全链路编码一致。

### PowerShell（pwsh）

若 `$PROFILE` 已设置 `[Console]::OutputEncoding = UTF-8`（常见配置），tree 输出为 GBK 字节，需临时切换。**该设置同时管辖控制台显示与管道捕获**——一次切换两处生效：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding("gbk")
tree -L 2 D:\tools-lib-note                        # 控制台显示
tree -L 2 D:\tools-lib-note | Out-File -Encoding utf8 tree.txt   # 管道捕获
[Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding("utf-8")
```

要点：

- `[Console]::OutputEncoding` = 本机命令**输出**字节 → PS 字符串的解码编码，屏幕与管道共用。
- `$OutputEncoding` = PS 字符串 → 本机命令**输入**的编码，方向相反；tree 不读交互 stdin，不相关。
- 管道捕获后内容已是正确字符串，`Out-File -Encoding utf8` 写出即为 UTF-8 文件，无需二次转换。
- 字节级精确捕获（绕开 PS 解码，保留原始字节流）：

```powershell
Start-Process build\tree.exe -ArgumentList '-L','2','D:\tools-lib-note' -RedirectStandardOutput tree.txt
```

### 脚本/CI 场景（重定向）

输出重定向到管道/文件时程序不介入字符集，输出固定为 UTF-8 辅助线字节流（可移植）。文件名仍为 GBK 字节（`readdir` 限制），需要纯 UTF-8 文件名时暂不支持。可显式 `TREE_CHARSET=UTF-8` 强制框线表。
- 编译存在 `%ld` 与 `size_t` 格式符警告，为上游源码在 LLP64 模型下的固有问题，与本构建层无关。

## 9. 与 MSYS2 tree.exe 的路线对比

MSYS2 的 `/usr/bin/tree.exe`（v2.3.1）在 cmd 中 936/65001 辅助线与中文文件名均正常，符号链接也显示 `->`。原因是它跑在 **msys-2.0.dll**（POSIX 模拟运行时，3.37 MB）之上，该 DLL 在三个层面拦截模拟：

1. **文件 API**：`readdir` 取宽字符文件名后内部统一转 UTF-8（不受 `CP_ACP`=936 限制）；`stat/lstat/readlink` 完整模拟 POSIX 链接语义——实测重定向输出为全 UTF-8 字节流，junction 显示 `->` 目标。
2. **控制台输出**：检测到 stdout 为控制台时用 `WriteConsoleW`（UTF-16 宽 API），**绕过代码页**——936/65001 均正常；重定向时输出 UTF-8 字节。

本分支选兼容层路线（原生 PE、零第三方 DLL、POSIX 语义按边界降级）而非直接使用 MSYS2 版，核心权衡：

| 维度 | MSYS2 tree.exe | 本分支 mingw tree.exe |
|---|---|---|
| 辅助线（936/65001 控制台） | 正常（宽字符直写） | 936 正常 / 65001 字体受限 |
| 中文文件名 | 正常（内部 UTF-8） | 936 正常 / 65001 乱码（GBK 字节） |
| 符号链接/junction | 正常显示 `->` | 当普通目录 |
| 运行时依赖 | msys-2.0.dll（3.37 MB）+ KERNEL32 | 仅系统 DLL |
| 二进制体积 | 78 KB | 156 KB |

若分发环境允许携带 `msys-2.0.dll`，MSYS2 版全场景语义正确；本分支适合要求单文件、零依赖的场景，936 控制台下已完全可用。

## 10. 测试结果

测试结果归档于 `test/results/`：

| 文件 | 内容 |
|---|---|
| `build.log` | 完整构建命令与输出 |
| `implemented.log` | 已实现功能测试（命令 + 输出） |
| `not-implemented.log` | 降级/未实现功能测试（命令 + 输出） |
| `dependencies.txt` | 运行时 DLL 依赖清单 |
| `status-matrix.txt` | 兼容层实现状态矩阵 |

夹具位于 `test/fixtures/`， junction 测试目录为 `test/tmp_compat/`（运行时生成，已 gitignore）。
