# 验证记录

记录时间：2026-12-20 至 2026-12-22（Asia/Shanghai）。以下均为实际执行过的检查；未执行的项目明确标注。

## 桌面插件

- 插件目录：`ai-elf-device-browser` v0.2.0，提交 `37c3105`（在功能提交 `6a0d578` 上增加 MIT LICENSE）。
- 热加载后桌面左侧显示：`互联控制`（虚拟设备 · 调度所有设备）、`个人电脑`、`Huawei Mate`，原生 WorkspaceBrowser 和工作区工具条保留。
- 点击虚拟行：第一次创建/复用 Computer Use 会话，自动提交调度说明，几秒后模型真实回复当前设备状态；再次点击回到同一会话，不重复创建。输入框没有残留测试草稿。
- 原有远程会话查看、发送（真实手机回复 OK）、停止、新建和本机原生操作仍正常；本机行为沿用原生 WorkspaceBrowser，不以自定义覆盖。
- 未执行：从桌面端让两台以上在线设备完成真实文件复制到目标的端到端验收。

## Windows 一键迁移包

- 发布文件：`dsh-one-click-migration-0.1.0.zip`，84,465,495 字节。
- SHA256：`2ded064c993bbeb33f81341858fe33f8a8dec79386e7810cd77d8db824c5110b`。
- 真实使用 DSH 自带 Node 24.22.3 + pnpm 11.28.5，从隔离 `DSH_HOME` 运行解压后的 `Restore-DshSetup.ps1`（Windows PowerShell 5.1），退出码 0。
- 恢复后逐项验证：
  - 11 个依赖均存在且版本与来源机解析版本一致；
  - `cordis.patch.yml`、头像、权限/工具偏好、浮岛设置、`orb-voice.json` 均恢复；
  - `orb-voice.json` 中 API Key/TTS 密钥字段为空，且全文扫描确认包中未含来源密钥；
  - 动态壁纸 MP4 存在，`videoId` 重写为新机器目标路径；
  - 原 `package.json` 备份到 `migration-backups/pre-restore-*`，并生成 `restore-report.json`；
  - 将隔离 profile 改名为非保留名后，用 DSH CLI `--dump-config` 校验成功（退出码 0；有一条无害的 `dsh-pet` override not found 提示）。
- 快照生成时注册表公开包从 npm 下载并解析成功（首次全量约 2 分钟，缓存热后 4.3 秒）。
- 未执行：在第二台真实物理 Windows 电脑上从零启动 Desktop GUI，以及真实账号重新登录/配对后的全流程。

## 鸿蒙手机端 runtime7 与 HAP

- 最终 HAP：`ai-elf-0.2.1-ohos-signed-interconnect-control-r7.hap`，141,673,458 字节。
- SHA256：`2864036c64263a629301ff8899b74bb1f5fbb34077ad5495ad40ebea07ce1727`。
- `check-arkts`：0 errors；`audit-hap`：OK；324 entries。
- 设备通过 `hdc install -r` 安装成功，冷启动后设备记录的 runtimeVersion 为 `ohos-3989d092a4615d3b4a478a45`。
- 干净 runtime7 上点击虚拟行：不再报 `agent-preset/not-found`；新会话「互联控制设备调度助手」显示真实回复「在线设备检查已经完成」，指出个人电脑在线、工作区 `dsh_orb` / `开源项目`、常用目录以及本机鸿蒙手机在线。
- 轨迹页确认实际工具：`device_agent_devices`、`remote_fs_roots 个人电脑`。不是固定文案。
- 旧失败测试会话已由手机 UI 永久删除，未删除用户原有正常会话；只重置了控制会话 pointer 后重新创建。
- 移动业务代码位于现有仓库分支 `ohos/interconnect-control` 的 `877f452`；runtime7 修复工具和最终 HAP 分卷在本分支 `mobile-ohos/`。
- 未执行：复杂自然语言定位会话图片并实际跨设备复制/开放文件到目标相册。

## Git 发布结构

- `ai-elf/device-browser` 分支：桌面插件独立历史（含 LICENSE）。
- `ohos/interconnect-control` 分支：手机 Flutter 业务改动。
- `ai-elf/plugin-suite` 分支：完整套件说明、源码副本、迁移 ZIP、runtime7 工具和 HAP 分卷。
- 发布前扫描迁移包/源码不包含原始语音密钥；未上传 `.dsh` 的登录凭据、会话数据库或用户私有资料。
