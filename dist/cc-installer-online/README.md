# Claude Code + CC Switch 一键安装包

面向中国 Windows 用户的一键安装工具，自动完成 Claude Code + CC Switch + 国内 AI Provider 的全链路配置。

## 支持 Provider

- **DeepSeek**（推荐，性价比高，¥1/1M tokens）
- **Zhipu GLM**（GLM-4-Plus，国内旗舰）
- 更多 Provider 可在 **CC Switch** 中一键切换（50+ 内置预设）

## 安装步骤

### 在线安装（有网络）

1. 下载 `cc-installer-online.zip` 并解压
2. 双击 `安装.bat`
3. 等待安装完成（约 2-5 分钟）
4. 双击桌面 **"CC Switch"** → 粘贴 API Key → 切换 Provider
5. 双击桌面 **"Claude Code"** → 开始 AI 对话

### 离线安装（无网络 / 防火墙后）

1. 下载 `cc-installer-offline.zip`（约 250MB）并解压
2. 双击 `安装.bat`
3. 后续同在线安装

## 安装后

桌面会出现三个快捷方式：

| 快捷方式 | 用途 |
|---------|------|
| **Claude Code** | 双击开始 AI 对话 |
| **CC Switch** | 配置 AI 引擎、API Key、切换 Provider |
| **检查更新** | 检查并更新所有组件 |

## 获取 API Key

- **DeepSeek**：https://platform.deepseek.com/api_keys
- **GLM**：https://open.bigmodel.cn/usercenter/apikeys

## 更新

双击桌面 **"检查更新"** 即可获取最新版本。所有更新源使用国内镜像，无需翻墙。

## 卸载

双击 `卸载.bat`，可选择是否保留 API Key 配置和 CC Switch 数据。

## 常见问题

**Q: 双击安装.bat 没反应？**
A: 请确保已解压 zip 后再运行，不要在压缩包内直接双击。

**Q: 提示 "running scripts is disabled"？**
A: 安装.bat 已自动绕过此限制。如仍遇到，请以管理员身份运行。

**Q: 终端找不到 claude 命令？**
A: 重新打开终端即可。桌面快捷方式使用绝对路径，双击即可直接使用。

**Q: 安装后 Claude Code 报网络错误？**
A: 这是预期的——因为禁用了 Claude Code 内置的自动更新（它走 GitHub 被墙）。你应通过桌面的"检查更新"来更新。

**Q: 如何验证安装成功？**
A: 安装完成后会自动展示健康检查结果，包括各组件版本和 API 连通性。

**Q: 安装日志在哪？**
A: `%APPDATA%\cc-installer\install.log`
