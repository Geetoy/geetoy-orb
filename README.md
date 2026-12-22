# AI ELF Plugin Suite

本分支是 AI ELF / DSH Orb 互联插件的公开发布仓库，汇总桌面端插件、Windows 一键迁移包和鸿蒙手机端的运行时修复资料。

> GitHub 仓库：[`Geetoy/geetoy-orb`](https://github.com/Geetoy/geetoy-orb)  
> 本分支：`ai-elf/plugin-suite`  
> 其他相关分支：`ai-elf/device-browser`（桌面插件完整 Git 历史）、`ohos/interconnect-control`（手机业务代码）

## 内容索引

| 目录 | 用途 |
|---|---|
| [`desktop-plugin/ai-elf-device-browser/`](desktop-plugin/ai-elf-device-browser/) | DSH Desktop 插件源码：设备分组的左侧栏、远程会话查看/发送，以及固定虚拟设备「互联控制」 |
| [`migration-package/`](migration-package/) | Windows 新电脑的一键迁移包说明、恢复脚本和可直接下载的 `dsh-one-click-migration-0.1.1.zip` |
| [`mobile-ohos/`](mobile-ohos/) | 鸿蒙 App「互联控制」虚拟入口的 runtime7 预设修复与最终 HAP（分卷保存） |
| [`docs/VERIFICATION.md`](docs/VERIFICATION.md) | 构建、安装和真机/隔离环境验收记录 |
| [`docs/screenshots/`](docs/screenshots/) | 手机端修复后的设备抽屉和实际工具调用结果 |

## 1. 桌面插件：ai-elf-device-browser 0.2.1

在安装了 `ai-elf` 互联底座的 DSH Desktop 中，插件提供：

- 「我的设备」固定分组：本机保持原生 WorkspaceBrowser，同时列出已配对设备及其会话。
- 远程会话主面板：查看真实记录、发送消息、停止、刷新和新建会话。
- 固定虚拟设备 **互联控制**：第一次点击自动创建并启动 Computer Use 模式调度会话，以后回到同一会话。
  通过既有互联工具查询设备、只读搜索会话/文件、用 `remote_fs_copy` 在设备间传送文件，跨设备写入保留确认卡。
- 0.2.1 修复冷启动顺序问题：首次启动时先等待并订阅 `sidebar.workspaces` 的内置占用者注册，再就地包装，不再依赖热重载才出现。

源码文件：[client.js](desktop-plugin/ai-elf-device-browser/client.js)、[README](desktop-plugin/ai-elf-device-browser/README.md)。  
完整历史可查看 GitHub 分支 [`ai-elf/device-browser`](https://github.com/Geetoy/geetoy-orb/tree/ai-elf/device-browser)，对应提交 `10e58b8`。

> 第一版控制记录保存在发起设备本地；手机/电脑分别创建自己的控制会话。它依赖 DSH Desktop 与 `ai-elf` Mesh，不是独立于 DSH 的软件。

## 2. Windows 一键迁移包 0.1.1

**直接下载：** [`migration-package/release/dsh-one-click-migration-0.1.1.zip`](migration-package/release/dsh-one-click-migration-0.1.1.zip)（84,466,782 字节）

SHA256：`85181f0fd06409f0dde34bbd75c82297e025c14067851ff65ad1795f08020a9e`

适用：Windows x64 + DeepSeek Harness Desktop `0.3.0-rc.4`。

新电脑流程：

1. 安装 DSH Desktop，启动并用 DeepSeek 账号登录一次，然后完全退出。
2. 完整解压 ZIP，双击 `一键恢复配置.cmd`。
3. 重新打开 DSH。

迁移包恢复深色主题、默认模型/推理强度、默认 Agent 预设、权限、CUA 开关、11 个插件（公开包固定精确版本 + 三个可移植 tgz，其中 `ai-elf-device-browser` 已升级到冷启动修复版 0.2.1）、语音/唤醒偏好、头像、浮岛、动态壁纸等。**不会**包含账号凭据、API Key/TTS 密钥、Mesh 配对、会话/附件/Memories、本机路径或缓存。详细说明见 [migration-package/README.md](migration-package/README.md)。

恢复脚本在真实 Windows PowerShell 5.1 下、隔离的空 DSH 档案中实测成功：11 个插件均正确落盘，设置与壁纸路径恢复，DSH `--dump-config` 校验通过。

## 3. 鸿蒙手机端：互联控制虚拟设备

手机端业务实现对应 `Geetoy/geetoy-orb` 分支 [`ohos/interconnect-control`](https://github.com/Geetoy/geetoy-orb/tree/ohos/interconnect-control) 的提交 `877f452`：抽屉里固定显示「互联控制」，打开本机控制会话并发送调度说明。

该提交依赖运行时提供 `computer-use` 预设。DSH web-app 0.2.2-rc.1 在手机上只有 standard/ptc/minimal/cordis，因此最初报错 `Unknown agent preset: computer-use`。本仓库 [`mobile-ohos/runtime/`](mobile-ohos/runtime/) 保存了真机验证过的修复：

- 预设：`id: computer-use`、名称「互联控制」，含 persona、时间上下文、本地 bash、压缩、询问、网页和 `device_agent` / `remote-direct-tools`。
- `inject_interconnect_preset_runtime.py`：从 runtime5 追加到实际生效的 DSH web-app 内置预设文件，产物 runtime7 `ohos-3989d092a4615d3b4a478a45`。
- 修复后真机验收：新控制会话真实调用 `device_agent_devices` 和 `remote_fs_roots`，识别个人电脑在线、工作区 `dsh_orb` / `开源项目` 和常用目录。

最终签名 HAP 为 141,673,458 字节，因超过 GitHub 单文件限制，拆成四个分卷：

```
mobile-ohos/release/ai-elf-0.2.1-ohos-signed-interconnect-control-r7.hap.part000
...part001
...part002
...part003
```

SHA256：`2864036c64263a629301ff8899b74bb1f5fbb34077ad5495ad40ebea07ce1727`

Windows 下运行 `mobile-ohos/release/Reassemble-Hap.ps1`，或 Bash 下运行 `reassemble-hap.sh`，拼接后会校验 SHA256。也可在手机端重新构建；详见 [mobile-ohos/README.md](mobile-ohos/README.md)。

## 安全与边界

- 本仓库公开，只发布插件代码、通用配置和已脱敏的安装包；不要向公共分支提交 `.credentials.yaml`、登录令牌、API Key、配对私钥、聊天内容或设备标识。
- 迁移包生成时清空了 `orb-voice.json` 的 `asrApiKey` / `qwenApiKey`，并检查包内文本未包含来源密钥；只迁移白名单中的外观/行为设置。
- 新电脑仍需安装一次 DSH Desktop、登录 DeepSeek 账号并重新配对 Mesh；迁移包让其余设置和插件无需逐个部署，但不等于自动云同步，也不是不装 DSH 的独立软件。
- 跨设备真实动作（复制/写入等）仍由现有 remote 工具确认卡控制。复杂自然语言「从会话定位某张照片并跨设备传送」尚未做完整端到端验收。

## License

本次新增的桌面插件和迁移/打包脚本采用 MIT License（见 [`desktop-plugin/ai-elf-device-browser/LICENSE`](desktop-plugin/ai-elf-device-browser/LICENSE)）。第三方依赖及 HAP 中包含的上游组件遵循各自许可证。
