window.__ModuleLoader__.load({
  id: 'ai-elf-device-browser',
  factory: (require) => {
    const module = { exports: {} }
    const exports = module.exports
    Object.defineProperty(exports, Symbol.toStringTag, { value: 'Module' })
    const React = require('react')
    function h(tag, props, ...children) { return React.createElement(tag, props, ...children) }

    // Same authenticated loopback bridge the Orb settings page uses. The host
    // adapter flattens the mesh tree to nodes/workspaces/sessions for us.
    const MESH_API = '/.ai-elf/mesh'
    async function meshCall(path, options) {
      const response = await fetch(`${MESH_API}${path}`, {
        cache: 'no-store',
        ...options,
        headers: {
          accept: 'application/json',
          ...(options && options.headers ? options.headers : {}),
        },
      })
      const text = await response.text()
      let body = null
      if (text) {
        try {
          body = JSON.parse(text)
        } catch {
          body = { error: 'invalid-response', message: text.slice(0, 200) }
        }
      }
      if (!response.ok) {
        const error = new Error(body && body.message ? body.message : body && body.error ? body.error : 'request failed')
        error.status = response.status
        error.code = body && typeof body.error === 'string' ? body.error : undefined
        error.body = body
        throw error
      }
      return body
    }
    // ── Interconnect devices in the main workspace sidebar ─────────────────
    // The phone app got a device switcher first. This is its desktop sibling:
    // the whole sidebar.workspaces region is replaced by a device-first tree.
    // Local sessions still come from the normal Workspace/Session hooks, so
    // opening them uses the real DSH Conversation. Remote rows come from the
    // loopback Orb Mesh bridge and open the read/prompt/cancel pane below.
    const MESH_REMOTE_PANEL_ID = 'ai-elf-mesh-remote'
    const MESH_LOCAL_DEVICE = '__self__'
    const MESH_CONTROL_WELCOME = [
      '你是「互联控制」，用户的跨设备调度助手。你不是只能聊天的普通助手：用户在这里告诉你要在手机、电脑、平板之间查找、整理或传送资源。',
      '你可以使用互联/远程工具：remote_fs_roots、remote_fs_list、remote_fs_search、remote_fs_read、remote_fs_copy、remote_exec，以及 device_agent、device_agent_devices、device_agent_status、device_agent_stop。先确认哪些设备在线；用中文简要说明计划后直接调用工具，不要只给操作建议。',
      '当用户说“从某个会话里找某张照片/文件”时，先在对应设备的会话记录里定位来源：可用只读的 remote_fs_search 搜索 DSH 的 session 日志/工作区，或派 device_agent 到该设备只读查找自己的会话历史；找到确切路径后确认文件存在和大小。不要凭空编造会话、文件路径或传送结果。',
      '要传送已有文件时优先用 remote_fs_copy：填写 from_device、from_path、to_device、to_path。目标先选对方常用下载/接收目录（remote_fs_roots 可查），文件名冲突时先询问用户，不要覆盖原文件。若目标设备还需要打开或处理文件，可派 device_agent 并附上本地文件路径。复制或写文件的工具会弹确认卡，请先用一句话说清来源设备、来源会话/路径、目标设备和目标位置，再调用；用户拒绝或设备离线时停止并说明。',
      '可以读取或总结各设备会话、继续某个会话或让 device_agent 做后续任务；完成后报告查到什么、来自哪台设备哪个会话、发送到了哪里、是否成功。不要读取密码/验证码，不执行与用户要求无关的修改。',
    ].join('\n')
    const meshBrowserListeners = new Set()
    let meshBrowserRefresh = null
    let meshBrowserState = {
      status: null,
      tree: null,
      error: '',
      loading: true,
      selectedDevice: MESH_LOCAL_DEVICE,
      remote: null,
    }

    function getMeshBrowserState() {
      return meshBrowserState
    }

    function subscribeMeshBrowser(listener) {
      meshBrowserListeners.add(listener)
      return () => { meshBrowserListeners.delete(listener) }
    }

    function publishMeshBrowser(patch) {
      meshBrowserState = { ...meshBrowserState, ...patch }
      for (const listener of [...meshBrowserListeners]) {
        try { listener() } catch (_) {}
      }
    }

    function useMeshBrowserState() {
      const [, rerender] = React.useState(0)
      React.useEffect(() => {
        const listener = () => rerender((value) => value + 1)
        meshBrowserListeners.add(listener)
        return () => { meshBrowserListeners.delete(listener) }
      }, [])
      return meshBrowserState
    }

    function meshBrowserLang() {
      const lang = `${document.documentElement?.lang || ''}${navigator.language || ''}`.toLowerCase()
      return lang.startsWith('zh') ? 'zh' : 'en'
    }

    const MESH_BROWSER_WORDS = {
      zh: {
        myDevices: '我的设备',
        refresh: '刷新',
        refreshDevices: '刷新设备与会话',
        addWorkspace: '添加工作区',
        controlTitle: '互联控制',
        controlSubtitle: '虚拟设备 · 调度所有设备',
        controlOpening: '正在打开互联控制…',
        controlBadge: '虚拟',
        search: '搜索设备、工作区或会话…',
        loading: '正在读取互联设备…',
        loadError: '读取互联设备失败',
        retry: '重试',
        online: '在线',
        offline: '离线',
        thisDevice: '本机',
        sessions: (n) => `${n} 个会话`,
        messages: (n) => `${n} 条记录`,
        noSessions: '还没有会话',
        deviceOffline: '这台设备离线，暂时无法读取会话。',
        noWorkspaces: '这个设备还没有工作区。',
        newSession: '新建会话',
        defaultWorkspace: '默认工作区',
        ungrouped: '未分组',
        backToChat: '返回对话',
        refreshSession: '刷新会话',
        stop: '停止',
        send: '发送',
        sending: '发送中…',
        emptySession: '这个会话还没有记录。',
        readOnlyHint: '设备离线或会话为只读，暂时不能发送消息。',
        reasoning: '思考',
        arguments: '调用参数',
        result: '结果',
        tool: '工具',
        messagePlaceholder: '给这台设备上的会话发消息…（Enter 发送，Shift+Enter 换行）',
        sessionLoadFailed: '无法读取这个远程会话',
        promptFailed: '消息发送失败',
        cancelFailed: '停止失败',
        noSelection: '还没有选择远程会话。',
        status: {
          idle: '空闲',
          running: '进行中',
          'waiting-approval': '等待确认',
          'waiting-question': '等待回答',
          failed: '失败',
          unknown: '状态未知',
        },
      },
      en: {
        myDevices: 'My devices',
        refresh: 'Refresh',
        refreshDevices: 'Refresh devices and sessions',
        addWorkspace: 'Add workspace',
        controlTitle: 'Interconnect Control',
        controlSubtitle: 'Virtual device · orchestrate all devices',
        controlOpening: 'Opening Interconnect Control…',
        controlBadge: 'Virtual',
        search: 'Search devices, workspaces or sessions…',
        loading: 'Reading interconnect devices…',
        loadError: 'Could not load interconnect devices',
        retry: 'Retry',
        online: 'Online',
        offline: 'Offline',
        thisDevice: 'This device',
        sessions: (n) => `${n} ${n === 1 ? 'session' : 'sessions'}`,
        messages: (n) => `${n} ${n === 1 ? 'entry' : 'entries'}`,
        noSessions: 'No sessions yet',
        deviceOffline: 'This device is offline. Its sessions cannot be read right now.',
        noWorkspaces: 'This device has no workspaces yet.',
        newSession: 'New session',
        defaultWorkspace: 'Default workspace',
        ungrouped: 'Ungrouped',
        backToChat: 'Back to chat',
        refreshSession: 'Refresh session',
        stop: 'Stop',
        send: 'Send',
        sending: 'Sending…',
        emptySession: 'This session has no messages yet.',
        readOnlyHint: 'This device is offline or the session is read-only, so messages cannot be sent.',
        reasoning: 'Reasoning',
        arguments: 'Arguments',
        result: 'Result',
        tool: 'Tool',
        messagePlaceholder: 'Message this session on the remote device… (Enter to send, Shift+Enter for a new line)',
        sessionLoadFailed: 'Could not load this remote session',
        promptFailed: 'Could not send the message',
        cancelFailed: 'Could not stop the session',
        noSelection: 'No remote session is selected.',
        status: {
          idle: 'Idle',
          running: 'Running',
          'waiting-approval': 'Waiting for approval',
          'waiting-question': 'Waiting for an answer',
          failed: 'Failed',
          unknown: 'Unknown',
        },
      },
    }

    function meshBrowserWords() {
      return MESH_BROWSER_WORDS[meshBrowserLang()]
    }

    function meshBrowserErrorMessage(error) {
      return error && typeof error.message === 'string' && error.message !== ''
        ? error.message
        : String(error || 'request failed')
    }

    function meshBrowserStatusTone(status) {
      if (status === 'running') return 'running'
      if (status === 'waiting-approval' || status === 'waiting-question') return 'waiting'
      if (status === 'failed') return 'failed'
      return 'idle'
    }

    function meshBrowserWorkspaceTitle(workspace, words) {
      const raw = typeof workspace?.title === 'string' ? workspace.title.trim() : ''
      if (raw === 'default-workspace') return words.defaultWorkspace
      if (raw !== '') return raw
      const path = typeof workspace?.path === 'string' ? workspace.path.replace(/[\\/]+$/, '') : ''
      const base = path.split(/[\\/]/).filter(Boolean).pop() || ''
      return base || workspace?.workspaceId || words.ungrouped
    }

    function meshBrowserLocalTitle(session, words) {
      if (session?.blank === true) return words.newSession
      const title = typeof session?.title === 'string' ? session.title.trim() : ''
      if (title !== '') return title
      const display = typeof session?.displayTitle === 'string' ? session.displayTitle.trim() : ''
      return display || session?.id || ''
    }

    function meshBrowserMatches(query, ...parts) {
      if (query === '') return true
      return parts.some((part) => String(part || '').toLowerCase().includes(query))
    }

    function MeshBrowserIcon({ name, size = 16 }) {
      const common = {
        viewBox: '0 0 24 24', width: size, height: size, fill: 'none', stroke: 'currentColor',
        strokeWidth: 1.7, strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true,
        style: { display: 'block', flex: 'none' },
      }
      if (name === 'devices') {
        return h('svg', common,
          h('rect', { x: 7, y: 2.5, width: 10, height: 19, rx: 2.2 }),
          h('path', { d: 'M10.5 18.4h3' }))
      }
      if (name === 'computer') {
        return h('svg', common,
          h('rect', { x: 3, y: 4, width: 18, height: 12.5, rx: 2 }),
          h('path', { d: 'M8.5 20h7M12 16.5V20' }))
      }
      if (name === 'refresh') {
        return h('svg', common, h('path', { d: 'M20 11a8 8 0 0 0-14.3-3.6L4 9.5M4 4.5v5h5M4 13a8 8 0 0 0 14.3 3.6L20 14.5M20 19.5v-5h-5' }))
      }
      if (name === 'plus') {
        return h('svg', common, h('path', { d: 'M12 5v14M5 12h14' }))
      }
      if (name === 'folder') {
        return h('svg', common,
          h('path', { d: 'M3 7.5a2 2 0 0 1 2-2h5l2 2.5h7a2 2 0 0 1 2 2V18a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z' }))
      }
      if (name === 'back') {
        return h('svg', common, h('path', { d: 'M14.5 5.5 8 12l6.5 6.5' }))
      }
      if (name === 'chevron') {
        return h('svg', common, h('path', { d: 'm8 10 4 4 4-4' }))
      }
      if (name === 'hub') {
        return h('svg', common,
          h('circle', { cx: 12, cy: 12, r: 2.6 }),
          h('circle', { cx: 5, cy: 6, r: 1.5 }),
          h('circle', { cx: 19, cy: 6, r: 1.5 }),
          h('circle', { cx: 5, cy: 18, r: 1.5 }),
          h('circle', { cx: 19, cy: 18, r: 1.5 }),
          h('path', { d: 'm7 7.7 3 2.7m7-2.7-3 2.7M7 16.3l3-2.7m7 2.7-3-2.7' }))
      }
      return h('svg', common, h('circle', { cx: 12, cy: 12, r: 8 }))
    }

    const meshBrowserStyle = `
.ai-elf-mb-root { display:flex; flex-direction:column; flex:1 1 auto; min-height:0; min-width:0; color:var(--dsw-alias-label-primary); font-size:13px; }
.ai-elf-db-shell { display:flex; flex-direction:column; flex:1 1 auto; min-height:0; min-width:0; color:var(--dsw-alias-label-primary); }
.ai-elf-db-top { flex:none; min-width:0; padding-bottom:2px; border-bottom:1px solid var(--dsw-alias-border-secondary,rgba(127,127,127,.13)); }
.ai-elf-db-native { display:flex; flex-direction:column; flex:1 1 auto; min-height:0; min-width:0; overflow:hidden; }
.ai-elf-db-native > * { flex:1 1 auto; min-height:0; min-width:0; }
.ai-elf-mb-header { display:flex; align-items:center; justify-content:space-between; gap:8px; padding:8px 8px 3px 11px; flex:none; }
.ai-elf-mb-title { font-size:13px; font-weight:600; color:var(--dsw-alias-label-secondary); letter-spacing:.01em; }
.ai-elf-mb-header-actions { display:flex; align-items:center; gap:1px; }
.ai-elf-mb-icon-btn { display:inline-flex; align-items:center; justify-content:center; width:27px; height:27px; flex:none; padding:0; border:0; border-radius:8px; background:transparent; color:var(--dsw-alias-label-secondary); cursor:pointer; transition:background .12s ease,color .12s ease; }
.ai-elf-mb-icon-btn:hover,.ai-elf-mb-mini-btn:hover { background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.14)); color:var(--dsw-alias-label-primary); }
.ai-elf-mb-icon-btn:focus-visible,.ai-elf-mb-mini-btn:focus-visible,.ai-elf-mb-device-head:focus-visible,.ai-elf-mb-session:focus-visible,.ai-elf-mb-group-toggle:focus-visible,.ai-elf-mr button:focus-visible,.ai-elf-mr textarea:focus-visible { outline:2px solid var(--dsw-alias-button-info-fill,#2f6fed); outline-offset:1px; }
.ai-elf-mb-icon-btn.is-reading svg { animation:ai-elf-mb-spin .9s linear infinite; }
@keyframes ai-elf-mb-spin { to { transform:rotate(360deg); } }
.ai-elf-mb-search { box-sizing:border-box; flex:none; width:calc(100% - 16px); margin:4px 8px 5px; padding:7px 10px; border:1px solid var(--dsw-alias-border-secondary,rgba(127,127,127,.18)); border-radius:9px; background:var(--dsw-alias-bg-layer-2,transparent); color:inherit; font:inherit; font-size:12.5px; outline:none; }
.ai-elf-mb-search::placeholder { color:var(--dsw-alias-label-tertiary,var(--dsw-alias-label-secondary)); opacity:.8; }
.ai-elf-mb-scroll { flex:1 1 auto; min-height:0; overflow-y:auto; overflow-x:hidden; padding:0 0 12px; scrollbar-width:thin; }
.ai-elf-mb-device { margin:0 0 2px; }
.ai-elf-mb-device-head { box-sizing:border-box; width:100%; display:flex; align-items:center; gap:8px; padding:8px 8px 8px 9px; border:0; border-radius:11px; background:transparent; color:inherit; text-align:left; font:inherit; cursor:pointer; transition:background .12s ease; }
.ai-elf-mb-control { margin:0 0 5px; border:1px solid color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 27%,transparent); background:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 7%,transparent); }
.ai-elf-mb-device-head.ai-elf-mb-control:hover { background:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 13%,transparent); }
.ai-elf-mb-control .ai-elf-mb-device-icon { color:var(--dsw-alias-label-primary-inverted,#fff); background:linear-gradient(140deg,var(--dsw-alias-button-info-fill,#2f6fed),color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 55%,#7b61ff)); }
.ai-elf-mb-control .ai-elf-mb-count { color:var(--dsw-alias-button-info-fill,#2f6fed); background:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 11%,transparent); }
.ai-elf-mb-control[disabled] { cursor:progress; opacity:.75; }
.ai-elf-mb-device-head:hover { background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.13)); }
.ai-elf-mb-device-head.is-open { background:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 10%,transparent); }
.ai-elf-mb-device-icon { flex:none; display:flex; align-items:center; justify-content:center; width:29px; height:29px; border-radius:8px; color:var(--dsw-alias-button-info-fill,#2f6fed); background:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 11%,transparent); }
.ai-elf-mb-device-head.is-offline .ai-elf-mb-device-icon { color:var(--dsw-alias-label-secondary); background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.12)); }
.ai-elf-mb-device-body { flex:1; min-width:0; display:flex; flex-direction:column; gap:1px; }
.ai-elf-mb-device-name { overflow:hidden; text-overflow:ellipsis; white-space:nowrap; font-size:13px; font-weight:600; line-height:1.35; }
.ai-elf-mb-device-meta { display:flex; align-items:center; gap:5px; font-size:11px; line-height:1.35; color:var(--dsw-alias-label-secondary); white-space:nowrap; overflow:hidden; text-overflow:ellipsis; }
.ai-elf-mb-dot { display:inline-block; flex:none; width:6px; height:6px; border-radius:50%; background:var(--dsw-alias-label-tertiary,var(--dsw-alias-label-secondary)); }
.ai-elf-mb-dot.is-running { background:var(--dsw-alias-state-success-primary,#12b76a); }
.ai-elf-mb-dot.is-waiting { background:var(--dsw-alias-state-warn-primary,#d97706); }
.ai-elf-mb-dot.is-failed { background:var(--dsw-alias-state-error-primary,#d92d20); }
.ai-elf-mb-dot.is-offline { background:var(--dsw-alias-label-tertiary,rgba(127,127,127,.45)); }
.ai-elf-mb-count { flex:none; padding:1px 5px; border-radius:6px; background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.12)); color:var(--dsw-alias-label-secondary); font-size:10.5px; white-space:nowrap; }
.ai-elf-mb-chevron { flex:none; color:var(--dsw-alias-label-secondary); transition:transform .15s ease; }
.ai-elf-mb-chevron.is-open { transform:rotate(180deg); }
.ai-elf-mb-children { display:flex; flex-direction:column; min-width:0; padding-bottom:5px; }
.ai-elf-mb-group { margin:1px 0 0; }
.ai-elf-mb-group-head { display:flex; align-items:center; gap:1px; padding:3px 7px 2px 20px; }
.ai-elf-mb-group-toggle { flex:1; min-width:0; display:flex; align-items:center; gap:6px; padding:5px 5px; border:0; border-radius:7px; background:transparent; color:var(--dsw-alias-label-secondary); font:inherit; font-size:12px; font-weight:600; cursor:pointer; text-align:left; }
.ai-elf-mb-group-toggle:hover { color:var(--dsw-alias-label-primary); background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.1)); }
.ai-elf-mb-group-title { overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
.ai-elf-mb-group-count { color:var(--dsw-alias-label-tertiary,var(--dsw-alias-label-secondary)); font-size:10.5px; font-weight:400; }
.ai-elf-mb-mini-btn { display:inline-flex; align-items:center; justify-content:center; flex:none; width:24px; height:24px; padding:0; border:0; border-radius:7px; background:transparent; color:var(--dsw-alias-label-secondary); cursor:pointer; }
.ai-elf-mb-session { box-sizing:border-box; width:calc(100% - 28px); margin:0 8px 1px 20px; display:flex; align-items:center; gap:7px; padding:6px 8px 6px 11px; border:0; border-radius:8px; background:transparent; color:inherit; font:inherit; font-size:13px; cursor:pointer; text-align:left; }
.ai-elf-mb-session:hover { background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.13)); }
.ai-elf-mb-session.is-active { background:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 14%,transparent); color:var(--dsw-alias-label-primary); }
.ai-elf-mb-session.is-active .ai-elf-mb-session-title { font-weight:600; }
.ai-elf-mb-session-title { flex:1; min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; line-height:1.5; }
.ai-elf-mb-session-badge { flex:none; color:var(--dsw-alias-label-secondary); font-size:10px; }
.ai-elf-mb-note,.ai-elf-mb-empty { padding:7px 10px 7px 38px; color:var(--dsw-alias-label-secondary); font-size:12px; line-height:1.5; }
.ai-elf-mb-note { padding:12px 11px; }
.ai-elf-mb-error { margin:6px 8px; padding:9px 10px; border-radius:9px; color:var(--dsw-alias-state-error-primary,#d92d20); background:color-mix(in srgb,var(--dsw-alias-state-error-primary,#d92d20) 9%,transparent); font-size:12px; line-height:1.5; overflow-wrap:anywhere; }
.ai-elf-mb-error button { display:inline-block; margin-left:6px; padding:2px 7px; border:1px solid currentColor; border-radius:6px; background:transparent; color:inherit; cursor:pointer; font:inherit; font-size:11px; }
.ai-elf-mb-rail { display:flex; flex-direction:column; align-items:center; flex:1; padding-top:4px; color:var(--dsw-alias-label-secondary); }
.ai-elf-mb-rail-btn { display:flex; align-items:center; justify-content:center; width:36px; height:36px; margin:0 auto 4px; padding:0; border:0; border-radius:10px; background:transparent; color:inherit; cursor:pointer; }
.ai-elf-mb-rail-btn:hover { background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.13)); color:var(--dsw-alias-label-primary); }

.ai-elf-mr-root { display:flex; flex-direction:column; flex:1 1 auto; width:100%; height:100%; min-width:0; min-height:0; color:var(--dsw-alias-label-primary); background:var(--dsw-alias-bg-primary,var(--dsw-alias-bg-layer-1,transparent)); }
.ai-elf-mr-top { flex:none; display:flex; align-items:center; gap:10px; padding:12px 20px; border-bottom:1px solid var(--dsw-alias-border-secondary,rgba(127,127,127,.16)); background:var(--dsw-alias-bg-layer-2,transparent); }
.ai-elf-mr-back,.ai-elf-mr-btn { display:inline-flex; align-items:center; justify-content:center; gap:5px; flex:none; border:0; border-radius:9px; background:transparent; color:var(--dsw-alias-label-secondary); padding:7px 9px; font:inherit; font-size:12.5px; cursor:pointer; white-space:nowrap; }
.ai-elf-mr-back:hover,.ai-elf-mr-btn:hover { background:var(--dsw-alias-interactive-bg-hover,rgba(127,127,127,.14)); color:var(--dsw-alias-label-primary); }
.ai-elf-mr-btn.is-danger { color:var(--dsw-alias-state-error-primary,#d92d20); }
.ai-elf-mr-identity { flex:1; min-width:0; display:flex; flex-direction:column; gap:1px; }
.ai-elf-mr-title { font-size:14px; font-weight:600; line-height:1.45; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
.ai-elf-mr-sub { display:flex; align-items:center; gap:6px; min-width:0; color:var(--dsw-alias-label-secondary); font-size:11.5px; line-height:1.4; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
.ai-elf-mr-status { display:inline-flex; align-items:center; gap:4px; flex:none; }
.ai-elf-mr-scroll { flex:1 1 auto; min-height:0; overflow-y:auto; padding:24px 24px 10px; }
.ai-elf-mr-thread { width:100%; max-width:920px; margin:0 auto; display:flex; flex-direction:column; gap:13px; }
.ai-elf-mr-row { min-width:0; font-size:14px; line-height:1.65; }
.ai-elf-mr-row.is-user { align-self:flex-end; max-width:86%; white-space:pre-wrap; overflow-wrap:anywhere; padding:9px 13px; border-radius:16px 16px 4px 16px; background:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 15%,transparent); color:var(--dsw-alias-label-primary); }
.ai-elf-mr-row.is-assistant { align-self:stretch; white-space:pre-wrap; overflow-wrap:anywhere; padding:2px 3px; }
.ai-elf-mr-thinking { border:1px solid var(--dsw-alias-border-secondary,rgba(127,127,127,.16)); border-radius:11px; background:var(--dsw-alias-bg-layer-2,transparent); overflow:hidden; }
.ai-elf-mr-thinking > summary { list-style:none; cursor:pointer; padding:8px 11px; color:var(--dsw-alias-label-secondary); font-size:12px; user-select:none; display:flex; align-items:center; gap:6px; }
.ai-elf-mr-thinking > summary::-webkit-details-marker { display:none; }
.ai-elf-mr-thinking > summary::before { content:'▸'; display:inline-block; transition:transform .12s ease; }
.ai-elf-mr-thinking[open] > summary::before { transform:rotate(90deg); }
.ai-elf-mr-pre { margin:0; padding:0 13px 11px; white-space:pre-wrap; overflow-wrap:anywhere; word-break:break-word; color:var(--dsw-alias-label-secondary); font:inherit; font-size:12.5px; line-height:1.6; max-height:360px; overflow:auto; }
.ai-elf-mr-tool-name { color:var(--dsw-alias-label-primary); font-weight:600; }
.ai-elf-mr-section-label { display:block; padding:8px 13px 0; color:var(--dsw-alias-label-secondary); font-size:11px; font-weight:600; }
.ai-elf-mr-error { flex:none; margin:10px 20px 0; padding:9px 12px; border-radius:9px; color:var(--dsw-alias-state-error-primary,#d92d20); background:color-mix(in srgb,var(--dsw-alias-state-error-primary,#d92d20) 9%,transparent); font-size:12.5px; line-height:1.5; overflow-wrap:anywhere; }
.ai-elf-mr-notice { flex:none; margin:10px 20px 0; padding:8px 12px; border-radius:9px; color:var(--dsw-alias-label-secondary); background:var(--dsw-alias-bg-layer-2,rgba(127,127,127,.08)); font-size:12.5px; line-height:1.5; }
.ai-elf-mr-center { flex:1; min-height:0; display:flex; align-items:center; justify-content:center; padding:32px; color:var(--dsw-alias-label-secondary); font-size:13px; text-align:center; }
.ai-elf-mr-composer { flex:none; padding:10px 24px 20px; }
.ai-elf-mr-box { box-sizing:border-box; max-width:920px; margin:0 auto; padding:10px 11px 8px 14px; border:1px solid var(--dsw-alias-border-secondary,rgba(127,127,127,.24)); border-radius:16px; background:var(--dsw-alias-bg-overlay,var(--dsw-alias-bg-layer-2,transparent)); box-shadow:0 4px 16px rgba(0,0,0,.06); }
.ai-elf-mr-box:focus-within { border-color:color-mix(in srgb,var(--dsw-alias-button-info-fill,#2f6fed) 62%,var(--dsw-alias-border-secondary,transparent)); }
.ai-elf-mr-input { box-sizing:border-box; display:block; width:100%; min-height:24px; max-height:166px; padding:0; margin:0; border:0; outline:none; resize:none; background:transparent; color:inherit; font:inherit; font-size:14px; line-height:1.55; overflow-y:auto; }
.ai-elf-mr-input::placeholder { color:var(--dsw-alias-label-tertiary,var(--dsw-alias-label-secondary)); opacity:.85; }
.ai-elf-mr-actions { display:flex; align-items:center; justify-content:flex-end; gap:7px; margin-top:7px; }
.ai-elf-mr-send { display:inline-flex; align-items:center; justify-content:center; min-width:60px; padding:6px 14px; border:0; border-radius:10px; background:var(--dsw-alias-button-info-fill,#2f6fed); color:var(--dsw-alias-label-primary-inverted,#fff); font:inherit; font-size:12.5px; font-weight:600; cursor:pointer; }
.ai-elf-mr-send:disabled { opacity:.45; cursor:default; }
.ai-elf-mr-hint { flex:1; min-width:0; color:var(--dsw-alias-label-secondary); font-size:11.5px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
@media (max-width:700px) { .ai-elf-mr-top { padding:10px 12px; } .ai-elf-mr-scroll { padding:16px 14px 8px; } .ai-elf-mr-composer { padding:8px 12px 14px; } .ai-elf-mr-back span { display:none; } .ai-elf-mr-count { display:none; } }
`

    function MeshDeviceBrowser(props) {
      const {
        wide, expandSidebar, useSessions, useWorkspaces, usePanelInfo,
        openLocalSession: openLocal, startLocalSession: startLocal, openRemoteSession: openRemote,
        createRemoteSession, addLocalWorkspace, startInterconnectControl,
      } = props
      const words = meshBrowserWords()
      const state = useMeshBrowserState()
      const list = useSessions((snapshot) => snapshot)
      const workspaceSnapshot = useWorkspaces((snapshot) => snapshot)
      const activePanelId = usePanelInfo((info) => info.activePanelId)
      const [collapsed, setCollapsed] = React.useState({})
      const [queryText, setQueryText] = React.useState('')
      const [controlPending, setControlPending] = React.useState(null)
      const [controlOpening, setControlOpening] = React.useState(false)

      React.useEffect(() => {
        let alive = true
        let busy = false
        async function refresh() {
          if (!alive || busy) return
          busy = true
          try {
            const [status, tree] = await Promise.all([meshCall('/status'), meshCall('/tree')])
            if (!alive) return
            const rawNodes = Array.isArray(tree?.nodes) ? tree.nodes : []
            let selected = meshBrowserState.selectedDevice
            if (selected !== null && selected !== MESH_LOCAL_DEVICE && !rawNodes.some((node) => node.nodeId === selected)) {
              selected = MESH_LOCAL_DEVICE
            }
            let remote = meshBrowserState.remote
            if (remote) {
              const fresh = (Array.isArray(tree?.sessions) ? tree.sessions : []).find((row) =>
                row.nodeId === remote.nodeId && row.sessionId === remote.sessionId)
              if (fresh) {
                remote = {
                  ...remote,
                  title: fresh.title || remote.title,
                  status: fresh.status,
                  controllable: fresh.controllable === true,
                  updatedAt: fresh.updatedAt,
                }
              }
            }
            publishMeshBrowser({ status, tree, error: '', loading: false, selectedDevice: selected, remote })
          } catch (error) {
            if (alive) publishMeshBrowser({ error: meshBrowserErrorMessage(error), loading: false })
          } finally {
            busy = false
          }
        }
        meshBrowserRefresh = refresh
        void refresh()
        const timer = setInterval(() => { void refresh() }, 4000)
        return () => {
          alive = false
          clearInterval(timer)
          if (meshBrowserRefresh === refresh) meshBrowserRefresh = null
        }
      }, [])

      React.useEffect(() => {
        if (!controlPending) return
        const rows = list?.byId || {}
        const added = Object.keys(rows).filter((id) => !controlPending.includes(id)
          && rows[id]?.origin !== 'subagent' && rows[id]?.origin !== 'side')
        if (added.length === 0) return
        added.sort((left, right) => (rows[right]?.updatedAt || 0) - (rows[left]?.updatedAt || 0))
        try {
          const nodeId = state.status?.node?.nodeId || 'local'
          window.localStorage?.setItem(`ai-elf-interconnect-control:${nodeId}`, added[0])
        } catch (_) {}
        setControlPending(null)
        setControlOpening(false)
      }, [list, controlPending])

      React.useEffect(() => {
        if (!controlOpening) return undefined
        const timer = setTimeout(() => { setControlPending(null); setControlOpening(false) }, 12000)
        return () => clearTimeout(timer)
      }, [controlOpening])

      if (wide === false) {
        if (typeof props.renderNativeWorkspace === 'function') return props.renderNativeWorkspace()
        return h('div', { className: 'ai-elf-mb-rail', role: 'navigation', 'aria-label': words.myDevices },
          h('button', {
            type: 'button', className: 'ai-elf-mb-rail-btn', title: words.myDevices, 'aria-label': words.myDevices,
            onClick: () => { if (typeof expandSidebar === 'function') expandSidebar() },
          }, h(MeshBrowserIcon, { name: 'devices', size: 19 })))
      }

      const tree = state.tree
      const status = state.status
      const rawNodes = Array.isArray(tree?.nodes) ? tree.nodes : []
      const localId = status?.node?.nodeId || rawNodes[0]?.nodeId || ''
      const nodes = [...rawNodes]
      if (status?.node && status.node.nodeId && !nodes.some((node) => node.nodeId === status.node.nodeId)) nodes.unshift(status.node)
      if (nodes.length === 0 && localId === '') nodes.push({ nodeId: MESH_LOCAL_DEVICE, name: words.thisDevice, platform: 'win32', online: true })
      nodes.sort((left, right) => {
        const selfRank = Number(right.nodeId === localId) - Number(left.nodeId === localId)
        if (selfRank !== 0) return selfRank
        if (left.online !== right.online) return left.online ? -1 : 1
        return String(left.name || '').toLowerCase().localeCompare(String(right.name || '').toLowerCase())
      })

      const query = queryText.trim().toLowerCase()
      const currentId = Object.values(list?.byId || {}).find((row) => ((row?.retainedBy?.mainView) || 0) > 0)?.id
      const archived = new Set(Array.isArray(workspaceSnapshot?.archivedSessionIds) ? workspaceSnapshot.archivedSessionIds : [])
      const pinned = new Set(Array.isArray(workspaceSnapshot?.pinnedSessionIds) ? workspaceSnapshot.pinnedSessionIds : [])
      const localVisible = (row) => row && !archived.has(row.id) && row.origin !== 'subagent' && row.origin !== 'side'
        && (row.blank !== true || row.id === currentId)
      const localItems = Array.isArray(workspaceSnapshot?.items) ? workspaceSnapshot.items : []
      const accountedLocalIds = new Set()
      for (const workspace of localItems) for (const id of (workspace.sessionIds || [])) accountedLocalIds.add(id)
      const orderedLocalRows = (ids) => ids.map((id) => list?.byId?.[id]).filter(localVisible).sort((left, right) => {
        const pin = Number(pinned.has(right.id)) - Number(pinned.has(left.id))
        return pin !== 0 ? pin : (right.updatedAt || 0) - (left.updatedAt || 0)
      })
      const localGroups = localItems.map((workspace) => ({
        key: workspace.workspaceId, workspaceId: workspace.workspaceId,
        title: meshBrowserWorkspaceTitle(workspace, words), rows: orderedLocalRows(workspace.sessionIds || []),
      }))
      const ungroupedRows = orderedLocalRows([...(list?.ids || []), ...Object.keys(list?.byId || {})].filter((id, index, all) =>
        all.indexOf(id) === index && !accountedLocalIds.has(id)))
      if (ungroupedRows.length > 0) localGroups.push({ key: '__ungrouped__', workspaceId: null, title: words.ungrouped, rows: ungroupedRows })
      const localCount = localGroups.reduce((sum, group) => sum + group.rows.length, 0)

      const toggleGroup = (key) => setCollapsed((before) => ({ ...before, [key]: !before[key] }))
      const chooseDevice = (key) => {
        publishMeshBrowser({ selectedDevice: state.selectedDevice === key ? null : key })
      }

      async function openInterconnectControl() {
        const nodeKey = localId || 'local'
        const storageKey = `ai-elf-interconnect-control:${nodeKey}`
        let stored = ''
        try { stored = window.localStorage?.getItem(storageKey) || '' } catch (_) {}
        if (stored !== '' && list?.byId?.[stored]) {
          void openLocal(stored)
          return
        }
        if (controlOpening) return
        const workspaceId = (localItems.find((workspace) => String(workspace.title || '').trim() === '互联控制')
          || localItems.find((workspace) => String(workspace.title || '').trim() === 'dsh_orb')
          || localItems[0])?.workspaceId
        if (!workspaceId || typeof startInterconnectControl !== 'function') {
          publishMeshBrowser({ error: '没有可用于互联控制的本机工作区。' })
          return
        }
        setControlOpening(true)
        try {
          const sessionId = await startInterconnectControl(workspaceId, MESH_CONTROL_WELCOME)
          if (typeof sessionId === 'string' && sessionId !== '') {
            try { window.localStorage?.setItem(storageKey, sessionId) } catch (_) {}
          }
          setControlPending(null)
          setControlOpening(false)
        } catch (error) {
          setControlPending(null)
          setControlOpening(false)
          publishMeshBrowser({ error: meshBrowserErrorMessage(error) })
        }
      }

      const controlRow = h('button', {
        key: 'ai-elf-interconnect-control', type: 'button',
        className: 'ai-elf-mb-device-head ai-elf-mb-control',
        title: words.controlTitle, 'aria-label': words.controlTitle,
        'data-ai-elf-control': 'true', disabled: controlOpening,
        onClick: () => { void openInterconnectControl() },
      },
      h('span', { className: 'ai-elf-mb-device-icon' }, h(MeshBrowserIcon, { name: 'hub', size: 19 })),
      h('span', { className: 'ai-elf-mb-device-body' },
        h('span', { className: 'ai-elf-mb-device-name' }, controlOpening ? words.controlOpening : words.controlTitle),
        h('span', { className: 'ai-elf-mb-device-meta' }, words.controlSubtitle)),
      h('span', { className: 'ai-elf-mb-count' }, words.controlBadge))

      // The local device keeps DSH's real WorkspaceBrowser below the device
      // strip. That restores every built-in toolbar action (batch delete, full
      // text search, view options, add workspace) and every plugin-contributed
      // row action/menu as-is. The compact device strip only switches the
      // lower pane between this native browser and a remote device's sessions.
      if (state.selectedDevice === MESH_LOCAL_DEVICE && typeof props.renderNativeWorkspace === 'function') {
        const topRows = [controlRow]
        for (const node of nodes) {
          const isLocal = node.nodeId === localId || (localId === '' && node.nodeId === MESH_LOCAL_DEVICE)
          const key = isLocal ? MESH_LOCAL_DEVICE : node.nodeId
          const count = isLocal ? localCount : (Array.isArray(tree?.sessions) ? tree.sessions.filter((row) => row.nodeId === node.nodeId).length : 0)
          topRows.push(h('button', {
            key, type: 'button', 'data-device-id': node.nodeId,
            className: `ai-elf-mb-device-head${isLocal ? ' is-open' : ''}${node.online === false ? ' is-offline' : ''}`,
            'aria-expanded': isLocal,
            onClick: () => chooseDevice(key),
          },
          h('span', { className: 'ai-elf-mb-device-icon' },
            h(MeshBrowserIcon, { name: isLocal ? 'computer' : (node.platform === 'android' ? 'devices' : 'computer'), size: 18 })),
          h('span', { className: 'ai-elf-mb-device-body' },
            h('span', { className: 'ai-elf-mb-device-name' }, isLocal ? (node.name || words.thisDevice) : (node.name || node.nodeId)),
            h('span', { className: 'ai-elf-mb-device-meta' },
              h('span', { className: `ai-elf-mb-dot ${node.online === false ? 'is-offline' : 'is-running'}` }),
              isLocal ? `${words.thisDevice} · ${words.online}` : (node.online === false ? words.offline : words.online))),
          h('span', { className: 'ai-elf-mb-count' }, words.sessions(count)),
          h('span', { className: `ai-elf-mb-chevron${isLocal ? ' is-open' : ''}` }, h(MeshBrowserIcon, { name: 'chevron', size: 15 }))))
        }
        return h('div', { className: 'ai-elf-db-shell', 'data-ai-elf-devices': 'true' },
          h('div', { className: 'ai-elf-db-top', role: 'navigation', 'aria-label': words.myDevices },
            h('div', { className: 'ai-elf-mb-header' },
              h('span', { className: 'ai-elf-mb-title' }, words.myDevices),
              h('div', { className: 'ai-elf-mb-header-actions' },
                h('button', {
                  type: 'button', className: 'ai-elf-mb-icon-btn', title: words.refreshDevices, 'aria-label': words.refreshDevices,
                  onClick: () => { publishMeshBrowser({ loading: true }); void meshBrowserRefresh?.() },
                }, h(MeshBrowserIcon, { name: 'refresh', size: 15 })))),
            state.error !== '' ? h('div', { className: 'ai-elf-mb-error', role: 'alert' }, state.error) : null,
            ...topRows),
          h('div', { className: 'ai-elf-db-native' }, props.renderNativeWorkspace()))
      }

      function renderSessionRow(row, options) {
        const active = options.local ? (activePanelId !== MESH_REMOTE_PANEL_ID && row.id === currentId) : options.active
        const tone = meshBrowserStatusTone(options.local ? (row.running ? 'running' : 'idle') : row.status)
        return h('button', {
          key: `${options.keyPrefix}:${row.id || row.sessionId}`, type: 'button',
          className: `ai-elf-mb-session${active ? ' is-active' : ''}`,
          title: `${options.title}${options.subtitle ? ` · ${options.subtitle}` : ''}`,
          'data-session-id': row.id || row.sessionId,
          onClick: options.onClick,
        },
        tone === 'idle' ? null : h('span', { className: `ai-elf-mb-dot is-${tone}` }),
        h('span', { className: 'ai-elf-mb-session-title' }, options.title),
        options.badge ? h('span', { className: 'ai-elf-mb-session-badge' }, options.badge) : null)
      }

      function renderLocalChildren() {
        const output = []
        for (const group of localGroups) {
          const deviceMatches = query === '' || meshBrowserMatches(query, words.thisDevice, status?.node?.name || '')
          const titleMatches = meshBrowserMatches(query, group.title)
          const rows = deviceMatches || titleMatches ? group.rows : group.rows.filter((row) => meshBrowserMatches(query, meshBrowserLocalTitle(row, words)))
          if (query !== '' && !deviceMatches && !titleMatches && rows.length === 0) continue
          const collapseKey = `local:${group.key}`
          const closed = collapsed[collapseKey] === true
          output.push(h('div', { key: collapseKey, className: 'ai-elf-mb-group' },
            h('div', { className: 'ai-elf-mb-group-head' },
              h('button', {
                type: 'button', className: 'ai-elf-mb-group-toggle', 'aria-expanded': !closed,
                onClick: () => toggleGroup(collapseKey),
              },
              h(MeshBrowserIcon, { name: 'folder', size: 14 }),
              h('span', { className: 'ai-elf-mb-group-title' }, group.title),
              h('span', { className: 'ai-elf-mb-group-count' }, String(group.rows.length))),
              group.workspaceId ? h('button', {
                type: 'button', className: 'ai-elf-mb-mini-btn', title: words.newSession,
                'aria-label': `${words.newSession}: ${group.title}`,
                onClick: () => { void startLocal(group.workspaceId) },
              }, h(MeshBrowserIcon, { name: 'plus', size: 13 })) : null),
            !closed ? (rows.length === 0
              ? h('div', { className: 'ai-elf-mb-note' }, words.noSessions)
              : rows.map((row) => renderSessionRow(row, {
                local: true, keyPrefix: `local:${group.key}`, title: meshBrowserLocalTitle(row, words), subtitle: group.title,
                badge: row.running ? words.status.running : '',
                onClick: () => { void openLocal(row.id) },
              }))) : null))
        }
        if (output.length === 0 && query !== '') output.push(h('div', { key: 'local-none', className: 'ai-elf-mb-note' }, words.noSessions))
        return output
      }

      function renderRemoteChildren(node) {
        if (!node.online) return h('div', { className: 'ai-elf-mb-note' }, words.deviceOffline)
        const workspaces = (Array.isArray(tree?.workspaces) ? tree.workspaces : []).filter((workspace) => workspace.nodeId === node.nodeId)
        const sessions = (Array.isArray(tree?.sessions) ? tree.sessions : []).filter((session) => session.nodeId === node.nodeId)
        if (workspaces.length === 0) return h('div', { className: 'ai-elf-mb-note' }, words.noWorkspaces)
        const deviceMatches = query === '' || meshBrowserMatches(query, node.name || '', words.thisDevice)
        const output = []
        for (const workspace of workspaces) {
          const title = meshBrowserWorkspaceTitle(workspace, words)
          const titleMatches = meshBrowserMatches(query, title)
          const rows = sessions.filter((session) => session.workspaceId === workspace.workspaceId).sort((left, right) => (right.updatedAt || 0) - (left.updatedAt || 0))
          const visibleRows = deviceMatches || titleMatches ? rows : rows.filter((row) => meshBrowserMatches(query, row.title || row.sessionId))
          if (query !== '' && !deviceMatches && !titleMatches && visibleRows.length === 0) continue
          const collapseKey = `remote:${node.nodeId}:${workspace.workspaceId}`
          const closed = collapsed[collapseKey] === true
          output.push(h('div', { key: collapseKey, className: 'ai-elf-mb-group' },
            h('div', { className: 'ai-elf-mb-group-head' },
              h('button', {
                type: 'button', className: 'ai-elf-mb-group-toggle', 'aria-expanded': !closed,
                onClick: () => toggleGroup(collapseKey),
              },
              h(MeshBrowserIcon, { name: 'folder', size: 14 }),
              h('span', { className: 'ai-elf-mb-group-title' }, title),
              h('span', { className: 'ai-elf-mb-group-count' }, String(rows.length))),
              h('button', {
                type: 'button', className: 'ai-elf-mb-mini-btn', title: words.newSession,
                'aria-label': `${words.newSession}: ${title}`,
                onClick: () => { void createRemoteSession(node.nodeId, workspace.workspaceId) },
              }, h(MeshBrowserIcon, { name: 'plus', size: 13 }))),
            !closed ? (visibleRows.length === 0
              ? h('div', { className: 'ai-elf-mb-note' }, words.noSessions)
              : visibleRows.map((row) => renderSessionRow(row, {
                local: false, active: activePanelId === MESH_REMOTE_PANEL_ID && state.remote?.nodeId === node.nodeId && state.remote?.sessionId === row.sessionId,
                keyPrefix: collapseKey, title: row.title || row.sessionId, subtitle: title,
                badge: row.status && row.status !== 'idle' ? words.status[row.status] || row.status : '',
                onClick: () => { openRemote({ nodeId: node.nodeId, sessionId: row.sessionId, title: row.title || row.sessionId, nodeName: node.name || node.nodeId, workspaceName: title, controllable: row.controllable === true && node.online }) },
              }))) : null))
        }
        if (output.length === 0 && query !== '') output.push(h('div', { key: 'remote-none', className: 'ai-elf-mb-note' }, words.noSessions))
        return output
      }

      const deviceBlocks = []
      for (const node of nodes) {
        const isLocal = node.nodeId === localId || (localId === '' && node.nodeId === MESH_LOCAL_DEVICE)
        const key = isLocal ? MESH_LOCAL_DEVICE : node.nodeId
        const open = state.selectedDevice === key
        const count = isLocal ? localCount : (Array.isArray(tree?.sessions) ? tree.sessions.filter((row) => row.nodeId === node.nodeId).length : 0)
        const childId = `ai-elf-mb-children-${String(key).replace(/[^a-zA-Z0-9_-]/g, '-')}`
        deviceBlocks.push(h('div', { key, className: 'ai-elf-mb-device' },
          h('button', {
            type: 'button', className: `ai-elf-mb-device-head${open ? ' is-open' : ''}${node.online === false ? ' is-offline' : ''}`,
            'aria-expanded': open, 'aria-controls': childId,
            'data-device-id': node.nodeId,
            onClick: () => chooseDevice(key),
          },
          h('span', { className: 'ai-elf-mb-device-icon' },
            h(MeshBrowserIcon, { name: isLocal ? 'computer' : (node.platform === 'android' ? 'devices' : 'computer'), size: 18 })),
          h('span', { className: 'ai-elf-mb-device-body' },
            h('span', { className: 'ai-elf-mb-device-name' }, isLocal ? (node.name || words.thisDevice) : (node.name || node.nodeId)),
            h('span', { className: 'ai-elf-mb-device-meta' },
              h('span', { className: `ai-elf-mb-dot ${node.online === false ? 'is-offline' : 'is-running'}` }),
              isLocal ? `${words.thisDevice} · ${words.online}` : (node.online === false ? words.offline : words.online))),
          h('span', { className: 'ai-elf-mb-count' }, words.sessions(count)),
          h('span', { className: `ai-elf-mb-chevron${open ? ' is-open' : ''}` }, h(MeshBrowserIcon, { name: 'chevron', size: 15 }))),
          open ? h('div', { id: childId, className: 'ai-elf-mb-children' }, isLocal ? renderLocalChildren() : renderRemoteChildren(node)) : null))
      }

      const content = state.loading && state.tree === null
        ? h('div', { className: 'ai-elf-mb-note' }, words.loading)
        : state.error !== '' && state.tree === null
          ? h('div', { className: 'ai-elf-mb-error', role: 'alert' }, `${words.loadError}: ${state.error}`,
            h('button', { type: 'button', onClick: () => { publishMeshBrowser({ loading: true }); void meshBrowserRefresh?.() } }, words.retry))
          : h(React.Fragment, null,
            state.error !== '' ? h('div', { className: 'ai-elf-mb-error', role: 'alert' }, state.error) : null,
            ...deviceBlocks)

      return h('div', { className: 'ai-elf-mb-root', role: 'navigation', 'aria-label': words.myDevices, 'data-ai-elf-devices': 'true' },
        h('div', { className: 'ai-elf-mb-header' },
          h('span', { className: 'ai-elf-mb-title' }, words.myDevices),
          h('div', { className: 'ai-elf-mb-header-actions' },
            h('button', {
              type: 'button', className: 'ai-elf-mb-icon-btn', title: words.addWorkspace, 'aria-label': words.addWorkspace,
              onClick: () => { void addLocalWorkspace() },
            }, h(MeshBrowserIcon, { name: 'plus', size: 15 })),
            h('button', {
              type: 'button', className: `ai-elf-mb-icon-btn${state.loading ? ' is-reading' : ''}`, title: words.refreshDevices,
              'aria-label': words.refreshDevices,
              onClick: () => { publishMeshBrowser({ loading: true }); void meshBrowserRefresh?.() },
            }, h(MeshBrowserIcon, { name: 'refresh', size: 15 })))),
        h('input', {
          type: 'search', className: 'ai-elf-mb-search', placeholder: words.search, 'aria-label': words.search,
          value: queryText, onChange: (event) => setQueryText(event.target.value),
        }),
        h('div', { className: 'ai-elf-mb-scroll' }, controlRow, content))
    }

    function meshContentText(content) {
      if (typeof content === 'string') return content
      if (!Array.isArray(content)) return ''
      const parts = []
      for (const part of content) {
        if (!part || typeof part !== 'object') continue
        if (part.type === 'text' && typeof part.text === 'string') parts.push(part.text)
        else if (part.type === 'image') parts.push('[图片]')
      }
      return parts.join('\n')
    }

    function meshArgumentsText(value) {
      if (typeof value === 'string') return value
      if (value === undefined || value === null) return ''
      try { return JSON.stringify(value, null, 2) } catch (_) { return String(value) }
    }

    function meshRowsFromEvents(events) {
      const rows = []
      const byId = new Map()
      const upsert = (id, create) => {
        let row = byId.get(id)
        if (!row) { row = create(); rows.push(row); byId.set(id, row) }
        return row
      }
      for (const event of [...events].sort((left, right) => left.seq - right.seq)) {
        const data = event.data && typeof event.data === 'object' ? event.data : {}
        if (event.type === 'user/message') {
          const source = data.source && typeof data.source === 'object' ? data.source : {}
          if (typeof source.kind === 'string' && source.kind !== '' && source.kind !== 'user') continue
          const value = meshContentText(data.content)
          if (value.trim() === '') continue
          upsert(`user:${event.seq}`, () => ({ id: `user:${event.seq}`, kind: 'user', text: value }))
        } else if (event.type === 'assistant/message') {
          const message = data.message && typeof data.message === 'object' ? data.message : {}
          const content = message.content
          if (typeof content === 'string') {
            if (content.trim() !== '') upsert(`assistant:${event.seq}`, () => ({ id: `assistant:${event.seq}`, kind: 'assistant', text: content }))
            continue
          }
          const parts = Array.isArray(content) ? content : []
          for (let index = 0; index < parts.length; index += 1) {
            const part = parts[index] && typeof parts[index] === 'object' ? parts[index] : {}
            if (part.type === 'tool-call' || part.type === 'tool_use') {
              const name = typeof part.name === 'string' ? part.name : ''
              if (name === '') continue
              const callId = typeof part.id === 'string' ? part.id : typeof part.callId === 'string' ? part.callId : ''
              const id = callId === '' ? `tool:${event.seq}:${index}` : `tool:${callId}`
              const row = upsert(id, () => ({ id, kind: 'tool', text: name, toolName: name, args: '', result: '', isError: false }))
              row.toolName = name
              row.args = meshArgumentsText(part.arguments)
            } else {
              const value = typeof part.text === 'string' ? part.text : ''
              if (value.trim() === '') continue
              const kind = part.type === 'reasoning' || part.type === 'thinking' ? 'reasoning' : 'assistant'
              const id = `${kind}:${event.seq}:${index}`
              upsert(id, () => ({ id, kind, text: value }))
            }
          }
        } else if (event.type === 'tool/call') {
          const name = typeof data.name === 'string' ? data.name : ''
          if (name === '') continue
          const callId = typeof data.callId === 'string' ? data.callId : ''
          const id = callId === '' ? `tool:${event.seq}` : `tool:${callId}`
          const row = upsert(id, () => ({ id, kind: 'tool', text: name, toolName: name, args: '', result: '', isError: false }))
          row.toolName = name
          row.args = meshArgumentsText(data.arguments)
        } else if (event.type === 'tool/result') {
          const message = data.message && typeof data.message === 'object' ? data.message : {}
          const source = message.source && typeof message.source === 'object' ? message.source : {}
          const callId = typeof data.callId === 'string' ? data.callId : typeof message.toolCallId === 'string' ? message.toolCallId : typeof source.callId === 'string' ? source.callId : ''
          if (callId === '') continue
          const id = `tool:${callId}`
          const existing = byId.get(id)
          const name = existing ? existing.toolName : (typeof data.name === 'string' && data.name !== '' ? data.name : 'tool')
          const row = upsert(id, () => ({ id, kind: 'tool', text: name, toolName: name, args: '', result: '', isError: false }))
          row.result = meshContentText(message.content)
          row.isError = message.isError === true || data.isError === true
        }
      }
      return rows
    }

    function meshEventsRunning(events) {
      let running = false
      for (const event of events) {
        if (event.type === 'turn/start') running = true
        else if (event.type === 'turn/end') running = false
      }
      return running
    }

    function MeshRemoteSessionView(props) {
      const state = useMeshBrowserState()
      const words = meshBrowserWords()
      const remote = state.remote
      if (!remote) {
        return h('div', { className: 'ai-elf-mr-root' },
          h('div', { className: 'ai-elf-mr-center' }, words.noSelection))
      }
      return h(MeshRemoteSessionPane, { key: `${remote.nodeId}/${remote.sessionId}`, remote, closeRemote: props.closeRemote })
    }

    function MeshRemoteSessionPane({ remote, closeRemote }) {
      const state = useMeshBrowserState()
      const words = meshBrowserWords()
      const { nodeId, sessionId } = remote
      const node = (state.tree?.nodes || []).find((row) => row.nodeId === nodeId)
      const nodeName = node?.name || remote.nodeName || nodeId
      const workspace = (state.tree?.workspaces || []).find((row) => row.nodeId === nodeId && row.workspaceId === remote.workspaceId)
      const workspaceName = workspace ? meshBrowserWorkspaceTitle(workspace, words) : (remote.workspaceName || '')
      const live = (state.tree?.sessions || []).find((row) => row.nodeId === nodeId && row.sessionId === sessionId)
      const title = live?.title || remote.title || sessionId
      const sessionStatus = live?.status || remote.status || 'unknown'
      const canChat = node?.online !== false && (live ? live.controllable === true : remote.controllable === true)
      const [events, setEvents] = React.useState([])
      const [loading, setLoading] = React.useState(true)
      const [error, setError] = React.useState('')
      const [actionError, setActionError] = React.useState('')
      const [draft, setDraft] = React.useState('')
      const [sending, setSending] = React.useState(false)
      const [stopping, setStopping] = React.useState(false)
      const [reloadKey, setReloadKey] = React.useState(0)
      const scrollRef = React.useRef(null)
      const inputRef = React.useRef(null)
      const rows = React.useMemo(() => meshRowsFromEvents(events), [events])
      const running = meshEventsRunning(events) || sessionStatus === 'running'

      React.useEffect(() => {
        let alive = true
        let timer = null
        let cursor = 0
        let collected = []
        setEvents([])
        setLoading(true)
        setError('')
        async function tick(first) {
          if (!alive) return
          try {
            const page = await meshCall(`/sessions/${encodeURIComponent(nodeId)}/${encodeURIComponent(sessionId)}/page?since=${cursor}`)
            if (!alive) return
            const items = Array.isArray(page?.items) ? page.items : []
            if (items.length > 0) {
              const merged = new Map(collected.map((event) => [event.seq, event]))
              for (const frame of items) {
                if (frame && frame.event && typeof frame.seq === 'number') {
                  merged.set(frame.seq, { seq: frame.seq, type: frame.event.type || '', data: frame.event.data })
                }
              }
              collected = [...merged.values()].sort((left, right) => left.seq - right.seq).slice(-800)
              setEvents(collected)
            }
            if (typeof page?.cursor === 'number' && page.cursor > cursor) cursor = page.cursor
            if (first) setLoading(false)
            setError('')
          } catch (loadError) {
            if (!alive) return
            if (first) setLoading(false)
            setError(meshBrowserErrorMessage(loadError))
          }
          if (alive) timer = setTimeout(() => { void tick(false) }, 1200)
        }
        void tick(true)
        return () => {
          alive = false
          if (timer) clearTimeout(timer)
        }
      }, [nodeId, sessionId, reloadKey])

      React.useEffect(() => {
        const node = scrollRef.current
        if (node) node.scrollTop = node.scrollHeight
      }, [events.length, nodeId, sessionId])

      async function sendPrompt() {
        const value = draft.trim()
        if (value === '' || sending || !canChat) return
        setSending(true)
        setActionError('')
        try {
          await meshCall(`/sessions/${encodeURIComponent(nodeId)}/${encodeURIComponent(sessionId)}/prompt`, {
            method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ text: value }),
          })
          setDraft('')
          setReloadKey((value) => value + 1)
        } catch (sendError) {
          setActionError(`${words.promptFailed}: ${meshBrowserErrorMessage(sendError)}`)
        } finally {
          setSending(false)
        }
      }

      async function stopSession() {
        if (stopping || !canChat) return
        setStopping(true)
        setActionError('')
        try {
          await meshCall(`/sessions/${encodeURIComponent(nodeId)}/${encodeURIComponent(sessionId)}/cancel`, { method: 'POST' })
          setReloadKey((value) => value + 1)
        } catch (cancelError) {
          setActionError(`${words.cancelFailed}: ${meshBrowserErrorMessage(cancelError)}`)
        } finally {
          setStopping(false)
        }
      }

      const thread = rows.length === 0 ? null : h('div', { className: 'ai-elf-mr-thread' }, rows.map((row) => {
        if (row.kind === 'user') return h('div', { key: row.id, className: 'ai-elf-mr-row is-user' }, row.text)
        if (row.kind === 'assistant') return h('div', { key: row.id, className: 'ai-elf-mr-row is-assistant' }, row.text)
        if (row.kind === 'reasoning') {
          return h('details', { key: row.id, className: 'ai-elf-mr-row ai-elf-mr-thinking' },
            h('summary', null, words.reasoning),
            h('div', { className: 'ai-elf-mr-pre' }, row.text))
        }
        return h('details', { key: row.id, className: 'ai-elf-mr-row ai-elf-mr-thinking' },
          h('summary', null, h('span', { className: 'ai-elf-mr-tool-name' }, `${words.tool} · ${row.toolName}`)),
          row.args ? h(React.Fragment, null, h('span', { className: 'ai-elf-mr-section-label' }, words.arguments), h('pre', { className: 'ai-elf-mr-pre' }, row.args)) : null,
          row.result ? h(React.Fragment, null,
            h('span', { className: 'ai-elf-mr-section-label', style: row.isError ? { color: 'var(--dsw-alias-state-error-primary,#d92d20)' } : undefined }, words.result),
            h('pre', { className: 'ai-elf-mr-pre' }, row.result)) : null)
      }))

      return h('div', { className: 'ai-elf-mr-root', 'data-ai-elf-remote-session': `${nodeId}/${sessionId}` },
        h('div', { className: 'ai-elf-mr-top' },
          h('button', {
            type: 'button', className: 'ai-elf-mr-back', title: words.backToChat,
            onClick: () => { if (typeof closeRemote === 'function') closeRemote() },
          }, h(MeshBrowserIcon, { name: 'back', size: 17 }), h('span', null, words.backToChat)),
          h('div', { className: 'ai-elf-mr-identity' },
            h('div', { className: 'ai-elf-mr-title', title }, title),
            h('div', { className: 'ai-elf-mr-sub' },
              h('span', null, `${nodeName} · ${workspaceName}`),
              h('span', { className: 'ai-elf-mr-status' },
                h('span', { className: `ai-elf-mb-dot is-${meshBrowserStatusTone(running ? 'running' : sessionStatus)}` }),
                words.status[running ? 'running' : sessionStatus] || sessionStatus))),
          canChat && running ? h('button', {
            type: 'button', className: 'ai-elf-mr-btn is-danger', disabled: stopping,
            onClick: () => { void stopSession() },
          }, h('span', null, stopping ? `${words.stop}…` : words.stop)) : null,
          h('button', {
            type: 'button', className: 'ai-elf-mr-btn', title: words.refreshSession, 'aria-label': words.refreshSession,
            onClick: () => setReloadKey((value) => value + 1),
          }, h(MeshBrowserIcon, { name: 'refresh', size: 15 }))),
        error !== '' ? h('div', { className: 'ai-elf-mr-error', role: 'alert' }, `${words.sessionLoadFailed}: ${error}`) : null,
        actionError !== '' ? h('div', { className: 'ai-elf-mr-error', role: 'alert' }, actionError) : null,
        h('div', { className: 'ai-elf-mr-scroll', ref: scrollRef },
          loading ? h('div', { className: 'ai-elf-mr-center' }, h('span', { className: 'ai-elf-mb-dots' }, '…'))
            : thread || h('div', { className: 'ai-elf-mr-center' }, words.emptySession)),
        canChat
          ? h('form', {
            className: 'ai-elf-mr-composer', onSubmit: (event) => { event.preventDefault(); void sendPrompt() },
          }, h('div', { className: 'ai-elf-mr-box' },
            h('textarea', {
              ref: inputRef, className: 'ai-elf-mr-input', rows: 2, value: draft,
              placeholder: words.messagePlaceholder, 'aria-label': words.messagePlaceholder,
              onChange: (event) => setDraft(event.target.value),
              onKeyDown: (event) => {
                if (event.key === 'Enter' && !event.shiftKey && !(event.nativeEvent && event.nativeEvent.isComposing)) {
                  event.preventDefault()
                  void sendPrompt()
                }
              },
            }),
            h('div', { className: 'ai-elf-mr-actions' },
              h('span', { className: 'ai-elf-mr-hint' }, words.messages(rows.length)),
              h('button', {
                type: 'submit', className: 'ai-elf-mr-send', disabled: sending || draft.trim() === '',
              }, sending ? words.sending : words.send))))
          : h('div', { className: 'ai-elf-mr-notice' }, words.readOnlyHint))
    }

    class MeshDeviceBoundary extends React.Component {
      constructor(props) {
        super(props)
        this.state = { error: null }
      }
      static getDerivedStateFromError(error) {
        return { error }
      }
      componentDidCatch(error, info) {
        try { console.error('ai-elf-device-browser crashed', error, info) } catch (_) {}
      }
      render() {
        if (this.state.error) {
          return h('div', { className: 'ai-elf-mb-root', role: 'alert', style: { padding: '8px 0' } },
            h('div', { className: 'ai-elf-mb-error', style: { margin: 0 } }, `设备侧栏渲染出错: ${String(this.state.error?.stack || this.state.error)}`))
        }
        return h(MeshDeviceBrowser, this.props)
      }
    }
    function installMeshDeviceBrowser(ctx) {
      function layout() {
        try { return ctx.get('layout') } catch (_) { return undefined }
      }
      function workspaceService() {
        try { return ctx.get('uiWorkspace') } catch (_) { return undefined }
      }
      function workspaces() {
        try { return ctx.get('workspaces') } catch (_) { return undefined }
      }
      function selectConversation() {
        const api = layout()
        if (api && typeof api.selectPanel === 'function') api.selectPanel(null)
      }
      async function openLocalSession(sessionId) {
        try {
          selectConversation()
          const api = workspaceService()
          if (api && typeof api.openSession === 'function') api.openSession(sessionId)
        } catch (error) {
          publishMeshBrowser({ error: meshBrowserErrorMessage(error) })
        }
      }
      async function startLocalSession(workspaceId) {
        try {
          selectConversation()
          const api = workspaceService()
          if (api && typeof api.startSession === 'function') api.startSession(workspaceId, { clearPreviousDraft: false })
        } catch (error) {
          publishMeshBrowser({ error: meshBrowserErrorMessage(error) })
        }
      }
      function openRemoteSession(remote) {
        publishMeshBrowser({
          remote: { ...remote, status: remote.status || 'idle' },
          selectedDevice: remote.nodeId,
          error: '',
        })
        try {
          const api = layout()
          if (api && typeof api.selectPanel === 'function') api.selectPanel(MESH_REMOTE_PANEL_ID)
        } catch (error) {
          publishMeshBrowser({ error: meshBrowserErrorMessage(error) })
        }
      }
      async function createRemoteSession(nodeId, workspaceId) {
        try {
          const created = await meshCall(`/sessions/${encodeURIComponent(nodeId)}/create`, {
            method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ workspaceId }),
          })
          if (!created || typeof created.sessionId !== 'string' || created.sessionId === '') throw new Error('目标设备没有返回会话编号')
          const node = (meshBrowserState.tree?.nodes || []).find((row) => row.nodeId === nodeId)
          const workspace = (meshBrowserState.tree?.workspaces || []).find((row) => row.nodeId === nodeId && row.workspaceId === workspaceId)
          openRemoteSession({
            nodeId, sessionId: created.sessionId, title: created.title || created.sessionId,
            nodeName: node?.name || nodeId, workspaceName: meshBrowserWorkspaceTitle(workspace || { workspaceId }, meshBrowserWords()),
            workspaceId: workspaceId, controllable: created.controllable !== false, status: created.status || 'idle',
            updatedAt: created.updatedAt || Date.now(),
          })
          if (meshBrowserRefresh) void meshBrowserRefresh()
        } catch (error) {
          publishMeshBrowser({ error: meshBrowserErrorMessage(error) })
        }
      }
      async function addLocalWorkspace() {
        try {
          const apiWorkspace = workspaceService()
          const apiWorkspaces = workspaces()
          if (!apiWorkspace || typeof apiWorkspace.pickDirectory !== 'function' || !apiWorkspaces || typeof apiWorkspaces.create !== 'function') return
          const path = await apiWorkspace.pickDirectory()
          if (typeof path === 'string' && path.trim() !== '') await apiWorkspaces.create({ path })
        } catch (error) {
          publishMeshBrowser({ error: meshBrowserErrorMessage(error) })
        }
      }
      async function startInterconnectControl(workspaceId, prompt) {
        const api = workspaceService()
        if (!api || typeof api.connectWorkspace !== 'function' || typeof api.openSession !== 'function') {
          throw new Error('互联控制需要当前 DSH 已加载工作区服务。')
        }
        const sessionId = await api.connectWorkspace(workspaceId, { agentPreset: 'computer-use' })
        if (typeof sessionId !== 'string' || sessionId === '') throw new Error('没能创建互联控制会话。')
        let sessions
        try { sessions = ctx.get('sessions') } catch (_) {}
        if (!sessions || typeof sessions.using !== 'function') throw new Error('互联控制需要会话服务。')
        const result = await sessions.using(sessionId, { source: 'workspaceOperation' }, async (reference) => {
          return await reference.binding.session.prompt([{ type: 'text', text: prompt }], 'queue')
        })
        if (result && result.ok === false) throw new Error(result.error?.message || '互联控制启动消息发送失败。')
        api.openSession(sessionId)
        return sessionId
      }
      function closeRemoteSession() {
        selectConversation()
        publishMeshBrowser({ selectedDevice: MESH_LOCAL_DEVICE })
      }
      ctx.slots.inject('main', () => ctx.slots.register({
        name: 'main', key: MESH_REMOTE_PANEL_ID,
        inject: () => ({ closeRemote: closeRemoteSession }),
      }, MeshRemoteSessionView))
      const deviceActions = {
        openLocalSession, startLocalSession, openRemoteSession, createRemoteSession, addLocalWorkspace, startInterconnectControl,
      }
      // Keep the real WorkspaceBrowser installed and wrap its component in
      // place. Re-registering into this single slot would remove all of the
      // browser's child slots — including plugin-contributed workspace
      // buttons — which is exactly what made the previous version feel empty.
      // The wrapper forwards the renderer's complete native prop kit to both
      // our device shell and the untouched built-in component.
      ctx.slots.inject('sidebar.workspaces', () => {
        const key = 'sidebar.workspaces'
        const core = ctx.slots._core
        let wrappedEntry = null
        let wrappedComponent = null
        let originalComponent = null
        function markDirty() {
          try {
            const record = core?.records?.get(key)
            if (record) core.markDirty(key, record)
          } catch (_) {}
        }
        // Cold-start order is not guaranteed: our linked plugin's inject
        // callback can run while this single slot is declared but before the
        // built-in WorkspaceBrowser registers its occupant. Keep watching the
        // slot until that occupant exists instead of giving up once and
        // relying on a later HMR event. HMR used to hide this race.
        function syncOccupant() {
          const entries = ctx.slots.entries(key) || []
          if (wrappedEntry && wrappedComponent && entries.includes(wrappedEntry) && wrappedEntry.component === wrappedComponent) return
          wrappedEntry = null
          wrappedComponent = null
          originalComponent = null
          const entry = entries.find((item) => (item?.options?.priority ?? 0) === 0
            && typeof item.component === 'function' && !item.component.__aiElfDeviceHost)
          if (!entry) return
          const current = entry.component
          const original = current.__aiElfOriginalWorkspaceBrowser || current
          function MeshDeviceWorkspaceHost(props) {
            return h(MeshDeviceBoundary, {
              ...props, ...deviceActions,
              renderNativeWorkspace: () => h(original, props),
            })
          }
          MeshDeviceWorkspaceHost.__aiElfOriginalWorkspaceBrowser = original
          MeshDeviceWorkspaceHost.__aiElfDeviceHost = true
          entry.component = MeshDeviceWorkspaceHost
          wrappedEntry = entry
          wrappedComponent = MeshDeviceWorkspaceHost
          originalComponent = original
          markDirty()
        }
        let unsubscribe = null
        if (core && typeof core.subscribe === 'function') {
          unsubscribe = core.subscribe(key, syncOccupant)
        }
        syncOccupant()
        return () => {
          if (typeof unsubscribe === 'function') unsubscribe()
          if (wrappedEntry && wrappedComponent && wrappedEntry.component === wrappedComponent) wrappedEntry.component = originalComponent
          wrappedEntry = null
          wrappedComponent = null
          originalComponent = null
          markDirty()
        }
      })
    }


    function apply(ctx) {
      let styleNode = document.getElementById('ai-elf-device-browser-style')
      if (!styleNode) {
        styleNode = document.createElement('style')
        styleNode.id = 'ai-elf-device-browser-style'
        document.head.append(styleNode)
      }
      styleNode.textContent = meshBrowserStyle
      installMeshDeviceBrowser(ctx)
    }

    exports.apply = apply
    exports.inject = ['slots']
    return module.exports
  },
})
