# CC Installer — 一键安装包设计规格

## 概述

面向中国零基础 Windows 用户的 Claude Code + CC Switch 一键安装包。解决三大核心问题：
1. 中国用户访问 Anthropic API 不便/成本高
2. GitHub 被 GFW 阻断，无法正常下载组件
3. 零 AI 基础用户面对命令行安装的恐惧

目标用户群体：电商工作者、小公司、科研人员。

---

## 架构总览

```
┌─────────────────────────────────────────────────────┐
│                    安装.bat                          │
│              (唯一用户入口，绕过 PowerShell 执行策略)     │
├─────────────────────────────────────────────────────┤
│  Layer 1: 环境检测与修复引擎                          │
│  - Node.js 检测 → 缺则从 bundle 解压 portable 版      │
│  - 磁盘空间检测 → 不足则阻断 + 人话提示                │
│  - 网络连通性检测（在线模式）→ 全不通则引导离线包       │
├─────────────────────────────────────────────────────┤
│  Layer 2: 组件安装引擎                               │
│  - 镜像源自动测速选最优                               │
│  - 断点续传 + 指数退避重试                            │
│  - 离线 bundle 命中则跳过网络                         │
│  - 安装 Claude Code + CC Switch                     │
├─────────────────────────────────────────────────────┤
│  Layer 3: 安装后动作                                 │
│  - 写入 Node.js PATH 到 HKCU 注册表（无需管理员）     │
│  - 创建桌面快捷方式（使用绝对路径，不依赖 PATH）        │
│  - 安装自检 + 健康检查完成屏                          │
│  - 写入结构化安装日志                                 │
│  - 设置 DISABLE_AUTOUPDATER=1（避免被墙报错吓到用户）  │
└─────────────────────────────────────────────────────┘
```

**核心原则：**
- `.bat` 引导 → `.ps1` 执行 → 一切 portable → 零管理员权限
- 所有异常给"人话"提示 + 下一步明确指引
- CC Switch 负责 Provider 管理与切换 GUI，安装器不替代它
- **离线 bundle 是最后一道防线，必须自包含所有组件**

---

## 文件结构

```
cc-installer/
├── 安装.bat                        # 唯一用户入口
├── 检查更新.bat                     # 自更新入口
├── 卸载.bat                         # 清理脚本（含"保留 API Key"选项）
├── README.md                        # 图文安装说明
│
├── src/
│   ├── engine/
│   │   ├── main.ps1                 # 安装主控
│   │   ├── check_env.ps1            # Layer 1: 环境检测与修复
│   │   ├── install_components.ps1   # Layer 2: 组件安装 + 镜像策略
│   │   ├── update_checker.ps1       # 更新检查 + 下载 + 安装
│   │   ├── verify_install.ps1       # 安装后自检 + 健康检查完成屏
│   │   ├── create_shortcuts.ps1     # 创建桌面快捷方式（绝对路径）
│   │   └── uninstall.ps1            # 卸载引擎（清理注册表 + 文件 + 快捷方式）
│   │
│   ├── mirror/
│   │   ├── sources.json             # 多源地址配置（Gitee/阿里云/npmmirror/npmjs）
│   │   └── speed_test.ps1           # 自动测速选最优源
│   │
│   └── utils/
│       └── logger.ps1               # 结构化安装日志
│
├── bundle/                           # 离线组件仓库（build 时填充）
│   ├── nodejs-portable.zip           # Node.js v18+ 便携版
│   ├── claude-code.tgz               # Claude Code npm 包（npm pack 产物）
│   ├── cc-switch.msi                 # CC Switch 安装包
│   └── manifest.json                 # 组件版本号 + sha256 + 兼容性锁定
│
└── build/                            # 维护者打包脚本
    ├── build_online.bat              # 构建在线安装器 (~10MB)
    ├── build_offline.bat             # 构建离线完整包 (~250MB)
    ├── build_silent.bat              # 构建静默部署包
    └── fetch_deps.ps1                # 预拉取所有依赖到 bundle/
```

---

## Windows 安装障碍与应对

| # | 障碍 | 用户看到 | 根因 | 应对 |
|---|------|---------|------|------|
| ① | PowerShell 执行策略 | `running scripts is disabled` | 默认 Restricted | `.bat` 内 `-ExecutionPolicy Bypass` |
| ② | Mark of the Web | 文件被阻止 | 下载文件被打 Zone.Identifier 标记 | `.bat` 首行 `Unblock-File` 递归解除 |
| ③ | npm 全局安装权限 | EPERM | 默认路径需管理员 | Node.js portable，全局路径设用户目录 |
| ④ | SmartScreen/Defender | Windows 已保护你的电脑 | 未知发布者 | 主力用 `.zip` + `.bat` 分发（零警告） |

---

## 镜像源策略

### 组件源配置

```json
{
  "nodejs": [
    { "name": "aliyun",     "url": "https://mirrors.aliyun.com/nodejs-release/v{version}/node-v{version}-win-x64.zip", "region": "cn", "priority": 1 },
    { "name": "npmmirror",  "url": "https://npmmirror.com/mirrors/node/v{version}/node-v{version}-win-x64.zip", "region": "cn", "priority": 2 },
    { "name": "official",   "url": "https://nodejs.org/dist/v{version}/node-v{version}-win-x64.zip", "region": "global", "priority": 3 }
  ],
  "claude-code": [
    { "name": "gitee-release",    "url": "https://gitee.com/{repo}/releases/download/components/claude-code.tgz", "region": "cn", "priority": 1 },
    { "name": "npmmirror-install", "url": "https://registry.npmmirror.com/@anthropic-ai/claude-code", "region": "cn", "priority": 2, "note": "实测 502 概率高，作三级备用" },
    { "name": "npmjs",            "url": "https://registry.npmjs.org/@anthropic-ai/claude-code", "region": "global", "priority": 3, "note": "GFW 间歇性阻断" }
  ],
  "cc-switch": [
    { "name": "gitee-release", "url": "https://gitee.com/{repo}/releases/download/components/cc-switch.msi", "region": "cn", "priority": 1 }
  ]
}

// {repo} 为维护者的 Gitee 仓库路径，如 yourname/cc-installer-mirror
// sources.json 支持从在线 URL 热更新，不捆绑在安装器版本中
// claude-code 三级源链：Gitee（最快）→ npmmirror（备用）→ npmjs（兜底）
// 离线 bundle 为最后一道防线，包含以上所有组件的预下载副本
```

### 实测结果（用户当前网络环境，2026-05-22）

| 源 | 状态 | 延迟 | 可用性 |
|---|------|------|--------|
| GitHub | ❌ 超时 10s+ | ∞ | 不可用 |
| npmmirror.com | ✅ | 0.44s | ⚠️ `@anthropic-ai/claude-code` 返回 502 |
| mirrors.aliyun.com | ✅ | 0.18s | ✅ Node.js 下载可用 |
| gitee.com | ✅ | 1.07s | ✅ 分发入口和模板托管 |
| npmjs.org | ✅ | 较快 | ⚠️ GFW 间歇性阻断 |
| nodejs.org | ✅ | — | ✅ 意外可达 |
| DeepSeek API | ✅ 401 | 正常 | ✅ 缺 API Key 而已 |
| GLM API | ✅ 200 | 正常 | ✅ 完全可用 |

### 测速选源算法

```
对每个源发 HEAD 请求 + 计时
  ├─ 排除超时 >5s 的源
  ├─ 排除 HTTP 错误 (4xx/5xx)
  └─ 剩余按: region=cn 优先 > priority 小 > 响应时间短
      │
  有可用源？ → 选最快源下载（断点续传 + 3次指数退避重试）
  无可用源？ → 检查 bundle/ 离线包 → 有则离线装 / 无则提示用户下载离线包
```

### 离线 bundle 清单（最后防线）

bundle/ 目录是离线安装的唯一依赖，必须自包含以下全部文件：

| 文件 | 用途 | 来源 |
|------|------|------|
| `nodejs-portable.zip` | Node.js 运行时 | 阿里云镜像预下载 |
| `claude-code.tgz` | Claude Code 本体 | `npm pack @anthropic-ai/claude-code` 预打包 |
| `cc-switch.msi` | CC Switch 桌面应用 | GitHub Release 搬运到 Gitee |
| `manifest.json` | 版本号 + sha256 + 兼容性矩阵 | 构建时自动生成 |

---

## Node.js PATH 持久化

### 问题

Portable Node.js 解压到 `%USERPROFILE%\cc-runtime\nodejs\` 后，其 PATH 只对当前 PowerShell 进程有效。用户关掉安装器再打开终端，`node` / `claude` / `npm` 命令全部找不到。

### 方案：双轨策略

**一、注册表写入（用户级，无需管理员权限）**

```powershell
# 写入 HKCU\Environment\Path（当前用户 PATH，不需要管理员）
$runtimePath = "$env:USERPROFILE\cc-runtime\nodejs"
[Environment]::SetEnvironmentVariable("Path", $runtimePath + ";" + [Environment]::GetEnvironmentVariable("Path", "User"), "User")
```

写入位置：`HKCU\Environment\Path`（仅影响当前用户，不触发 UAC）。

**注意：** 注册表 PATH 修改需重新登录才全局生效。安装完成后提示用户"可能需要重新登录或重启终端"。

**二、桌面快捷方式使用绝对路径（即时可用，不依赖 PATH）**

```powershell
# Claude Code 桌面快捷方式的目标
# 不依赖 PATH，直接用绝对路径调用
%USERPROFILE%\cc-runtime\nodejs\node.exe %USERPROFILE%\cc-runtime\nodejs\node_modules\@anthropic-ai\claude-code\dist\cli.mjs
```

快捷方式用绝对路径直接调用，**用户双击即可用，无需等待 PATH 生效**。

**三、安装完提示**

安装完成屏显示：

```
PATH 已更新，部分终端可能需要重新打开。
桌面快捷方式已使用绝对路径，双击即可直接使用。
```

---

## 卸载脚本设计

### 清理范围

| # | 位置 | 内容 | 处理方式 |
|---|------|------|----------|
| 1 | `%USERPROFILE%\cc-runtime\` | Node.js + npm 全局包 | 删除整个目录 |
| 2 | CC Switch | MSI 安装的应用 | `msiexec /x cc-switch.msi /quiet` |
| 3 | `~/.cc-switch/` | CC Switch 数据库 + 设置 + Skills | 交互询问 |
| 4 | `~/.claude/settings.json` | Claude Code 配置（含 API Key 指向） | 交互询问 |
| 5 | `HKCU\Environment\Path` | 注册表中的 runtime PATH | 移除 cc-runtime 相关条目 |
| 6 | `%USERPROFILE%\Desktop\` | 桌面快捷方式 | 删除三个 .lnk 文件 |
| 7 | `%APPDATA%\cc-installer\` | 安装日志 | 删除整个目录 |

### 交互流程

```
双击 "卸载.bat"
    │
    ▼
┌───────────────────────────────────┐
│  即将卸载 Claude Code + CC Switch  │
│                                   │
│  ☐ 同时删除 API Key 配置           │
│    （不勾选：保留 Key，下次重装不用  │
│     重新输入）                     │
│                                   │
│  ☐ 同时删除 CC Switch 数据         │
│    （含 Skills、对话历史、用量统计） │
│                                   │
│  [确认卸载]    [取消]              │
└───────────────────────────────────┘
    │
    ▼
  执行清理 → 输出清理日志 → 完成
```

两个复选框默认**都不勾选**，保护用户数据不丢失。

---

## 结构化日志格式

### 格式定义

```
[YYYY-MM-DD HH:MM:SS] [LEVEL] [MODULE] message
```

固定 4 字段，空格分隔，MODULE 用方括号包裹便于 grep。

### 日志级别

| LEVEL | 含义 | 示例 |
|-------|------|------|
| `INFO` | 正常执行步骤 | 开始安装、检测通过 |
| `WARN` | 非致命问题 | 源不可达、跳过某步骤 |
| `OK` | 步骤成功完成 | 版本检测通过、API 连通正常 |
| `ERROR` | 阻断性故障 | 所有源耗尽、磁盘不足 |
| `DEBUG` | 调试细节（仅 `/verbose` 模式） | 原始 HTTP 响应状态码 |

### 日志示例

```
[2026-05-22 14:23:01] [INFO]  [check_env]      Node.js: not found, will install portable
[2026-05-22 14:23:03] [OK]    [check_env]      Node.js portable: extracted to C:\Users\heish\cc-runtime\nodejs
[2026-05-22 14:23:08] [WARN]  [speed_test]     npmmirror @anthropic-ai/claude-code: 502, skipped
[2026-05-22 14:23:09] [INFO]  [speed_test]     gitee-release selected: latency=1.2s
[2026-05-22 14:23:12] [INFO]  [install_cc]     source=gitee-release file=claude-code.tgz
[2026-05-22 14:23:45] [OK]    [install_cc]     Claude Code installed: v2.1.148
[2026-05-22 14:23:46] [OK]    [verify_install] claude --version: 2.1.148
[2026-05-22 14:23:47] [OK]    [verify_install] DeepSeek API: connected (312ms)
[2026-05-22 14:23:47] [WARN]  [verify_install] GLM API: not configured
[2026-05-22 14:23:47] [INFO]  [main]           install complete, exit code 0
```

### 日志文件位置

`%APPDATA%\cc-installer\install.log`（每次安装覆盖，保留最近一次）。更新检查日志自动轮转，保留最近 5 次：`update_001.log` ~ `update_005.log`。

---

## CC Switch 集成策略

### 角色定位

CC Switch 是安装器分发的核心 GUI 层，提供：
- 桌面 GUI + 系统托盘
- 50+ 内置 Provider 预设（含 DeepSeek/GLM，无需手动配置 JSON）
- 热切换（无需重启终端）
- 本地代理 + 故障转移
- Token 用量统计

**关于 Provider 预埋：** CC Switch 已内置 DeepSeek 和 GLM 预设，安装完成后用户打开 CC Switch 即可在列表中看到它们。安装器不需要写入 CC Switch 的 SQLite 数据库——内置预设已覆盖目标 Provider。如果未来出现不在 CC Switch 内置列表中的新 Provider，再通过 `sources.json` 的 `providers` 模板补充。

### 获取方式

- GitHub Release 被墙 → 维护者搬运到 Gitee Release + 阿里云 OSS
- 在线模式：从 Gitee Release 下载
- 离线模式：bundle/ 内含 cc-switch.msi
- 静默安装：`msiexec /i cc-switch.msi /quiet /norestart`

### 兼容性锁定

CC Switch 通过修改 `~/.claude/settings.json` 与 Claude Code 协作。Claude Code 的 settings 格式在不同版本间可能变化（字段名、结构等），自动同步可能引入不兼容版本组合。

bundle/manifest.json 和 release-manifest.json 同时包含兼容性约束：

```json
{
  "generated_at": "2026-05-22T02:00:00Z",
  "last_sync_at": "2026-05-22T02:00:00Z",
  "components": {
    "claude-code": {
      "version": "2.1.148",
      "min-cc-switch": "3.10.0",
      "max-cc-switch": "3.x"
    },
    "cc-switch": {
      "version": "3.13.0",
      "min-claude-code": "1.0.50",
      "max-claude-code": "2.x"
    }
  }
}
```

- `min-*` 和 `max-*` 为兼容性约束，安装和更新时自动校验
- 版本范围支持 semver 通配符（`3.x` 表示 3.0.0 到 4.0.0-0）
- 安装器遇到不兼容组合时：**降级到上一兼容版本**，并记录 WARN 日志

---

## 自更新机制

### 问题

CC Switch 内置自动更新指向 GitHub（被墙），Claude Code 自动更新也走 GitHub/npm（不可靠）。

### 方案

用户桌面 "检查更新" 快捷方式，统一管理三个组件的更新：

```
Gitee Release 托管 release-manifest.json
  ├─ installer 最新版本
  ├─ claude-code 最新版本 + 兼容性约束
  ├─ cc-switch 最新版本 + 兼容性约束
  └─ last_sync_at 同步时间戳

用户双击 "检查更新" → 拉 manifest → 对比本地 → 校验兼容性 → 一键更新
```

### 维护者自动化（GitHub Actions）

**触发时机：**

| 触发方式 | 频率 | 说明 |
|---------|------|------|
| 定时触发 | 每天 UTC 02:00 | 覆盖国内白天（北京时间 10:00） |
| 事件触发 | CC Switch 新 GitHub Release 时 | 通过 GitHub Release webhook 或 RSS 监控 |

**流水线：**

```
GitHub Actions（Runner 在境外，可访问 GitHub）
  ├─ 检查 CC Switch 新 Release → 下载 .msi
  ├─ 检查 Claude Code 新 npm 版本 → npm pack → 生成 .tgz
  ├─ 计算 sha256
  ├─ 校验兼容性矩阵（读取上游 CHANGELOG / release notes 中的 breaking changes）
  ├─ 更新 release-manifest.json（含 min-* / max-* 约束 + last_sync_at）
  └─ 推送到 Gitee Release（Gitee API 境外可达）
```

`last_sync_at` 字段在"检查更新"界面展示给用户：

```
上次同步时间：2026-05-22 10:00（约 3 小时前）
Claude Code：v2.1.148 ✅ 已是最新
CC Switch：  v3.12.0 → v3.13.0 可更新
```

### 关键配置

- Claude Code 环境变量 `DISABLE_AUTOUPDATER=1`，禁止其自己尝试更新（避免 GFW 报错吓到用户）
- CC Switch 自动更新不管它（指向 GitHub，静默失败，用户感知不到）
- 全部更新走我们的 "检查更新" 管道
- 版本兼容性校验不通过时自动降级到上一兼容版本

---

## 安装完成屏（健康检查）

verify_install.ps1 结束后展示结构化完成屏。这是用户对安装成功的直接信任锚点：

```
┌─────────────────────────────────────────────────────┐
│                                                     │
│   ✅  安装完成！                                     │
│                                                     │
│   ✅ Node.js 18.20.4          已就绪                 │
│   ✅ Claude Code 2.1.148      已安装                 │
│   ✅ CC Switch 3.13.0         已安装                 │
│   ✅ DeepSeek API             连通正常（312ms）       │
│   ⚠️  GLM API                 未配置（在 CC Switch    │
│                               中添加即可）            │
│                                                     │
│   ┌──────────────┐  ┌──────────────┐               │
│   │  打开 CC Switch │  │  开始 AI 对话  │               │
│   └──────────────┘  └──────────────┘               │
│                                                     │
│   提示：部分终端可能需要重新打开才能识别新命令。        │
│         桌面快捷方式已使用绝对路径，双击即可直接使用。   │
│                                                     │
│   安装日志：%APPDATA%\cc-installer\install.log        │
│                                                     │
└─────────────────────────────────────────────────────┘
```

每个组件的状态由实际检测填充：
- ✅ 绿色：通过
- ⚠️ 黄色：跳过或未配置（不影响使用）
- ❌ 红色：失败（阻断安装或需立即处理）

---

## 分发策略

| 渠道 | 产物 | 体积 | 适用场景 |
|------|------|------|----------|
| Gitee Release | `cc-installer-online.zip` | ~10MB | 有网络的用户 |
| Gitee Release | `cc-installer-offline.zip` | ~250MB | 防火墙后/无网络 |
| 百度网盘/阿里云盘 | `cc-installer-offline.zip` | ~250MB | 完全离线用户 |
| Gitee Release | `cc-installer-silent.zip` | ~250MB | 小公司批量静默部署 |

---

## 分发格式说明

| 格式 | 入口 | 适用场景 |
|------|------|----------|
| `.zip`（在线/离线） | 解压后双击 `安装.bat` | 主力分发格式，绕过所有 Windows 安全限制 |
| `.exe`（NSIS 自解压） | 双击运行 | 可选格式，需代码签名证书避免 SmartScreen 拦截 |

两种格式内部逻辑完全一致，区别仅在外层包装。`.bat` + `.zip` 零安全警告，作为推荐格式。

---

## 静默部署（小公司批量安装）

```cmd
安装.bat /silent /config:deploy.json
```

`deploy.json` 示例：
```json
{
  "provider": "deepseek",
  "apiKeyEnv": "DEEPSEEK_KEY",
  "installDir": "C:\\Users\\Public\\cc-runtime",
  "createShortcuts": true,
  "skipVerify": false
}
```

**API Key 的安全注入：**

| 方式 | 字段 | 说明 |
|------|------|------|
| 明文（仅本地测试） | `"apiKey": "sk-xxxxx"` | 不推荐，deploy.json 可能被提交到版本库 |
| **环境变量（推荐）** | `"apiKeyEnv": "DEEPSEEK_KEY"` | 从系统/用户环境变量读取，JSON 里不留明文 |
| 交互输入 | 不填任何 Key 字段 | 安装时弹出输入框，适合单机安装 |

支持参数：

| 参数 | 说明 |
|------|------|
| `/silent` | 跳过所有 GUI 交互 |
| `/config:<path>` | 指定预配置 JSON 文件路径 |
| `/log:<path>` | 指定安装日志输出路径（默认 `%APPDATA%\cc-installer\install.log`） |

---

## 技术选型

| 层 | 技术 | 原因 |
|----|------|------|
| 引导入口 | `.bat` (cmd) | 不受 PowerShell 执行策略限制 |
| 安装引擎 | PowerShell 5.1+ | Windows 原生自带，无需安装依赖 |
| PATH 持久化 | `HKCU\Environment` 注册表 | 用户级写入，无需管理员 |
| 快捷方式 | 绝对路径 `.lnk` | 不依赖 PATH 即时可用 |
| 打包工具 | 7z SFX / 纯 zip | 零安全警告 |
| 组件获取 | Gitee Release + 阿里云 OSS + npmmirror + npmjs | GFW 内可达，三级回退 |
| Node.js | portable 版 | 无需管理员权限，不写注册表 |
| Provider 管理 | CC Switch 桌面 GUI | 已有完整功能，不自研替代 |
| 更新管道 | GitHub Actions → Gitee Release | Runner 境外可达 GitHub，Gitee 境外可达 |

---

## 明确不做的事

- 不要求管理员权限
- 不要求用户先配 PowerShell 执行策略
- 不自研 Provider 切换 GUI（CC Switch 已有）
- 不提供本地代理（CC Switch 已内置）
- v1.0 不做 macOS/Linux（后续版本补充）
- GitHub 不作为任何在线下载源
- deploy.json 不强制要求明文 Key（支持环境变量注入）
