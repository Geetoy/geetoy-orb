# 鸿蒙手机端「互联控制」

## 组成

1. **App 业务界面**：`Geetoy/geetoy-orb` 的 `ohos/interconnect-control` 分支（commit `877f452a19800d2d486e885cbd2fd8de3ec2079a`）。它在左侧「我的设备」最上方固定虚拟行 `互联控制`，点击后打开本机 DSH 控制会话。
2. **手机运行时预设**：本目录 `runtime/interconnect-control-preset.yaml`。没有它，机身内置 web-app 只提供 standard/ptc/minimal/cordis，会报 `Unknown agent preset: computer-use`。
3. **已签名 HAP**：`release/` 中四个分卷拼接后得到最终安装包。

## runtime7 修复要点

- 基座为 runtime5 `ohos-56008a7362d06162e9409d50`，已包含 mesh 插件 0.1.13 与 OHOS 附件存储边界修复。
- 实际加载的内置预设位于 extracted runtime tree 的 `node_modules/@deepseek-ai/dsh-web-app/presets/standard.patch.yml`。直接改 `runtime/bridge/dsh-go-bridge/cordis.patch.yml` 在当时设备上不是生效路径。
- 追加一个 id 为 `computer-use`、显示名「互联控制」的 `@deepseek-ai/dsh-agent-preset`，persona 负责角色与安全边界；挂载 `@deepseek-ai/dsh-persona`、`dsh-time-context`、`dsh-tool-bash`、compaction、ask-user、web，以及 mesh 插件的 `device-agent.mjs`、`remote-direct-tools.mjs`。
- 手机上的模块绝对路径为 `/data/storage/el2/base/files/dsh-runtime/tree/runtime/ohos/dsh-mesh-plugin/lib/...`（不是桌面 `ai-elf` 的 `/opt/dsh-go/plugins/...`）。
- 脚本重新计算 manifest 行的大小/SHA256 与 runtimeVersion，新身份 `ohos-3989d092a4615d3b4a478a45`；设备提取后 SHA256 实测为 `6fa1e1ed1b997e885b8115de019f41bb42dd8388e4d9b63ce11f9cc3ce8f744c`。

## HAP 分卷与安装

`ai-elf-0.2.1-ohos-signed-interconnect-control-r7.hap` 在本目录 `release/` 被拆成 45 MB × 3 + 6,673,458 字节：

```
part000  c9300fd13bb5483a9c3f013d9c69606d918b6ab57650ce1f1f00cb88dc93e5aa
part001  dbe9ae7882679aaf50d67e4326e49206e40aae8e7a21eae7d1ac1de690ef1207
part002  8f770d705948df570d8fc1bc2db8ae100ef2c7fe6b13e917082d64bf1712d40e
part003  f9f85c0fbf50560bec87ba6eae70bca1d6b5e76a2b4ea74d35120092f03d6f94
```

Windows PowerShell：

```powershell
.\Reassemble-Hap.ps1
```

Linux/macOS Bash：

```bash
bash reassemble-hap.sh
```

拼接产物 SHA256 必须为 `2864036c64263a629301ff8899b74bb1f5fbb34077ad5495ad40ebea07ce1727`。确认无误后用 `hdc install -r <hap>` 安装；安装更新需要重启 App。HAP 体量大且属于开发签名手机包，仅保证与来源机同签名升级；其他签名/设备可能需自行重新打包和签名。

## 真机验收

- 修复后首次点击没有未知预设错误，生成新会话并自动执行欢迎说明。
- 工具调用实际出现 `device_agent_devices`、`remote_fs_roots 个人电脑`；回复识别电脑在线/工作区/目录和手机在线。
- 截图见 `../docs/screenshots/`。

## 复现构建

`runtime/run-check-arkts-interconnect-control-r7.sh`、`sign-aielf-interconnect-control-r7.sh`、`inject_interconnect_preset_runtime.py` 记录了原始 WSL 构建步骤。它们引用构建机的 `/opt/geetoy` 工具链与签名密钥，仅作为可审计记录；其他人不能在没有对应 AOT/原生运行库/签名证书时直接运行，需适配自己的环境。最终可安装 HAP 以本目录已上传分卷为准。
