# DSH 一键迁移包 0.1.0（Windows x64）

这是给 DeepSeek Harness Desktop **0.3.0-rc.4 / Windows x64** 制作的预配置迁移包。它把来源电脑的主题、默认模型、权限、Agent 预设、界面偏好和已安装插件打包，在新电脑上一次性恢复，不必逐个安装插件。

## 新电脑怎么用

1. 安装 **DeepSeek Harness Desktop**（推荐与来源电脑相同的 `0.3.0-rc.4`、Windows x64）。
2. 先正常打开 DSH，用你自己的 DeepSeek 账号登录，看到主界面后**完全退出 DSH**（不要只点窗口右上角的隐藏；请从托盘/菜单退出，确认任务管理器里没有 `DeepSeek Harness` 进程）。
3. 把整个压缩包**完整解压**到一个普通文件夹（不要在 ZIP 预览窗口里直接运行）。
4. 双击 **`一键恢复配置.cmd`**。保持网络连接，等黑色窗口提示成功后按任意键关闭。
5. 重新打开 DSH Desktop。此时应恢复熟悉的深色主题、默认模型、Agent 预设、权限、浮岛、头像、动态壁纸、语音唤醒偏好与插件集合。

整个恢复过程不删除、不结束你正在运行的 DSH；如检测到 DSH 仍在运行，会提示你先正常退出。脚本不需要管理员权限，只写入当前用户自己的 `%USERPROFILE%\.dsh` 目录。

如果自动找不到 DSH 安装目录，可在 PowerShell 里把安装目录传给脚本，例如：

```powershell
powershell -ExecutionPolicy Bypass -File ".\Restore-DshSetup.ps1" -DshRoot "E:\DeepSeek Harness"
```

## 会恢复什么

- 你的 `cordis.patch.yml` 设置：深色主题、默认模型与推理强度、默认 Agent 预设、默认权限、CUA、UI 偏好等
- 已安装插件清单及精确版本：`ai-elf`、`ai-elf-device-browser`、`dshmarket`、`dsh-mnemon`、`dsh-island`、`dsh-claude-preset`、`dsh-context`、`dsh-boot-suite`、`better-dsh-session-deletetool`、`dsh-pet`、`@local/dsh-scratchpad`
- 本机定制插件已打包进 `plugins/`：`ai-elf-0.3.5-aielf.18.tgz`、`ai-elf-device-browser-0.2.0.tgz`、`local-dsh-scratchpad-1.0.0.tgz`，不再引用来源电脑的 F:/C: 路径
- 语音与唤醒偏好（`orb-voice.json`，密钥字段已清空）
- 权限偏好、框选工具栏、文本选择工具、毫分坐标等小型设置
- 自定义头像（`orb-avatar`）
- 浮岛位置/缩放（`dsh-island/settings.json`）
- 自定义聊天动态壁纸（约 4 MB 的 MP4）及其偏好
- Orb 浮层/背景的模型选择改写为账号可用的 `deepseek-account / deepseek-flash / max`

## 不会恢复、需要在新电脑自己完成什么

- **DeepSeek 登录凭据**：登录请在新电脑完成，迁移包不含账号令牌
- **API Key、密码、验证码、Qwen TTS 等密钥**：已从导出内容中清空。如果以后要开启语音合成，请在新电脑重新填入
- DSH 互联（Mesh）配对信息、设备 ID、审计记录：每台电脑独立配对，请在手机/电脑的「互联」里重新配对
- 会话记录、附件、Documents、Memories、工作区文件、本地路径插件的数据：此包只迁移熟悉的工作设置，不迁移私人内容
- 本地工作区位置/打开的会话：聊天记录仍保存在原电脑
- 更新检查状态、临时历史、缓存、Electron 运行时、Python/Node 工具环境

迁移后你仍需在新电脑上完成 DSH 账号登录和互联配对；除此之外不需要逐个去插件市场安装插件。

## 会不会覆盖已有设置？如何回滚

- 首次在新电脑使用时，新档案里没有额外插件，脚本会直接恢复。
- 如果目标 DSH 已有额外插件/设置，脚本会要求输入 `Y` 确认（非交互时可用 `-Force`），并**先备份**现有的 `package.json`、`pnpm-workspace.yaml`、`pnpm-lock.yaml`、`cordis.patch.yml` 到 `%USERPROFILE%\.dsh\migration-backups\pre-restore-时间\`。
- 每次恢复还会在该目录写 `restore-report.json`，列出恢复的包、时间、目标 DSH 安装位置和备份位置。
- 脚本只复制白名单里的偏好；迁移包不包含 `%USERPROFILE%\.dsh\.credentials.yaml`、登录数据库、会话日志和内存数据库。

## 插件安装方式与网络

新电脑通过 DSH 自带的 Node/pnpm 运行时执行一次依赖安装：本地三个插件走包内 tgz，公开插件走 npm 的精确版本（已固定到来源电脑当前解析版本），因此首次需要联网。脚本不会运行包内未列入清单的任意脚本，也不会修改系统 PATH 或安装全局软件。

## 包内校验

- `manifest.json` 记录版本、来源 DSH 版本、各插件版本及 SHA256、文件大小、包含/排除项
- `SHA256SUMS.txt` 可用于手工校验
- 恢复脚本在成功前逐项确认所有声明的插件和关键设置文件都已落盘；失败时给出原配置备份位置

## 当前限制

- 这是手动一键迁移包（从本地/云端压缩包恢复），还不是自动双向云同步插件。若以后做成 GitHub 开源的「配置同步」插件，可复用同一份插件清单与配置白名单。
- 仅适用于 Windows x64 + DSH Desktop `0.3.0-rc.4`；其他 DSH 版本或架构未验证。
- 未迁移账号凭据、聊天和 machine ID 是刻意的安全边界，不是遗漏。
