import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connection_state.dart';
import 'hosts_state.dart';
import 'sessions_state.dart';

/// The desktop device browser's scheduling preset. The phone engine may not
/// install the desktop Computer Use bundle; [InterconnectControlController]
/// never substitutes a different preset when this one is unavailable.
const interconnectControlPreset = 'computer-use';

/// The desktop device browser's `MESH_CONTROL_WELCOME`, verbatim. This is the
/// briefing sent once to a new (or not yet confirmed) control conversation.
final interconnectControlWelcome = const [
  '你是「互联控制」，用户的跨设备调度助手。你不是只能聊天的普通助手：用户在这里告诉你要在手机、电脑、平板之间查找、整理或传送资源。',
  '你可以使用互联/远程工具：remote_fs_roots、remote_fs_list、remote_fs_search、remote_fs_read、remote_fs_copy、remote_exec，以及 device_agent、device_agent_devices、device_agent_status、device_agent_stop。先确认哪些设备在线；用中文简要说明计划后直接调用工具，不要只给操作建议。',
  '当用户说“从某个会话里找某张照片/文件”时，先在对应设备的会话记录里定位来源：可用只读的 remote_fs_search 搜索 DSH 的 session 日志/工作区，或派 device_agent 到该设备只读查找自己的会话历史；找到确切路径后确认文件存在和大小。不要凭空编造会话、文件路径或传送结果。',
  '要传送已有文件时优先用 remote_fs_copy：填写 from_device、from_path、to_device、to_path。目标先选对方常用下载/接收目录（remote_fs_roots 可查），文件名冲突时先询问用户，不要覆盖原文件。若目标设备还需要打开或处理文件，可派 device_agent 并附上本地文件路径。复制或写文件的工具会弹确认卡，请先用一句话说清来源设备、来源会话/路径、目标设备和目标位置，再调用；用户拒绝或设备离线时停止并说明。',
  '可以读取或总结各设备会话、继续某个会话或让 device_agent 做后续任务；完成后报告查到什么、来自哪台设备哪个会话、发送到了哪里、是否成功。不要读取密码/验证码，不执行与用户要求无关的修改。',
].join('\n');

enum InterconnectControlFailureKind {
  notLocal,
  notConnected,
  interrupted,
  savedSession,
  create,
  presetCheck,
  presetUnavailable,
  send,
}

/// A content-free outcome code plus the Host/client diagnostic for display.
class InterconnectControlFailure {
  const InterconnectControlFailure(this.kind, [this.detail]);

  final InterconnectControlFailureKind kind;
  final String? detail;
}

class InterconnectControlState {
  const InterconnectControlState({this.opening = false, this.failure});

  final bool opening;
  final InterconnectControlFailure? failure;
}

/// One control conversation on this phone. A pending [requestId] means the
/// briefing was not confirmed delivered yet; retrying reuses both the saved
/// session and the Host's idempotency key instead of creating another session.
class _ControlSessionRecord {
  const _ControlSessionRecord(this.sessionId, {this.requestId});

  final String sessionId;
  final String? requestId;

  Map<String, String> toJson() => {'sessionId': sessionId, 'requestId': ?requestId};

  static _ControlSessionRecord? decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map) return null;
      final sessionId = value['sessionId'];
      if (sessionId is! String || sessionId.trim().isEmpty) return null;
      final requestId = value['requestId'];
      return _ControlSessionRecord(
        sessionId,
        requestId: requestId is String && requestId.isNotEmpty ? requestId : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Opens (or starts) the real local DSH conversation behind the drawer's
/// virtual Interconnect Control device. Only the control session id and an
/// optional, unconfirmed prompt request id are persisted, locally.
class InterconnectControlController extends Notifier<InterconnectControlState> {
  static const preferenceKey = 'mesh.interconnect-control.v1';

  Future<bool>? _inFlight;
  int _run = 0;

  @override
  InterconnectControlState build() {
    ref.onDispose(() {
      _run++;
      _inFlight = null;
    });
    return const InterconnectControlState();
  }

  /// Returns true only after a confirmed, still-local control session became
  /// the active conversation. Concurrent calls share one attempt.
  Future<bool> open() {
    final pending = _inFlight;
    if (pending != null) return pending;
    final future = _open(++_run);
    _inFlight = future;
    return future;
  }

  bool _isCurrent(int run, HostConnection connection) {
    if (!ref.mounted || _run != run) return false;
    if (!ref.read(activeHostProvider).isLocal) return false;
    final active = ref.read(activeConnectionProvider);
    return !active.isLoading && !active.hasError && identical(active.value, connection);
  }

  Future<bool> _open(int run) async {
    if (ref.mounted) state = const InterconnectControlState(opening: true);
    InterconnectControlFailure? failure;
    var opened = false;
    try {
      if (!ref.read(activeHostProvider).isLocal) {
        failure = const InterconnectControlFailure(InterconnectControlFailureKind.notLocal);
        return false;
      }
      final active = ref.read(activeConnectionProvider);
      // A loading/error value may retain the previous connection; it is not
      // currently usable and must not be adopted for a new write.
      final connection = active.isLoading || active.hasError ? null : active.value;
      if (connection == null || !connection.isLocal) {
        failure = const InterconnectControlFailure(InterconnectControlFailureKind.notConnected);
        return false;
      }
      bool current() => _isCurrent(run, connection);
      bool interrupted() {
        failure = const InterconnectControlFailure(InterconnectControlFailureKind.interrupted);
        return false;
      }

      if (!current()) return interrupted();
      final SharedPreferences prefs;
      try {
        prefs = await SharedPreferences.getInstance();
      } catch (error) {
        if (!current()) return interrupted();
        failure = InterconnectControlFailure(InterconnectControlFailureKind.savedSession, error.toString());
        return false;
      }
      if (!current()) return interrupted();

      final saved = _ControlSessionRecord.decode(prefs.getString(preferenceKey));
      if (saved != null) {
        SessionProjections? projections;
        try {
          projections = await connection.client.projections(saved.sessionId);
        } catch (error) {
          if (!current()) return interrupted();
          failure = InterconnectControlFailure(InterconnectControlFailureKind.savedSession, error.toString());
          return false;
        }
        if (!current()) return interrupted();
        if (projections != null) {
          final requestId = saved.requestId;
          if (requestId == null) {
            ref.read(currentSessionProvider.notifier).select(saved.sessionId);
            opened = true;
            return true;
          }
          if (projections.agentPreset != interconnectControlPreset) {
            failure = InterconnectControlFailure(
              InterconnectControlFailureKind.presetUnavailable,
              projections.agentPreset ?? 'default',
            );
            return false;
          }
          final delivered = await _sendBriefing(
            connection,
            saved.sessionId,
            requestId,
            current,
            onFailure: (next) => failure = next,
          );
          if (delivered == null) return false;
          opened = await _finishOpening(prefs, delivered, current, (next) => failure = next);
          return opened;
        }
        // The saved conversation no longer exists on the local Host. Forget
        // the stale pointer and start over; an existing conversation is never
        // replaced without checking the Host first.
        try {
          await prefs.remove(preferenceKey);
        } catch (_) {
          // A new record below overwrites it; a read error must not block it.
        }
        if (!current()) return interrupted();
      }

      final String sessionId;
      try {
        sessionId = await ref
            .read(sessionsProvider.notifier)
            .createForConnection(
              connection,
              autoApprove: false,
              agentPreset: interconnectControlPreset,
              isCurrent: current,
            );
      } catch (error) {
        if (!current()) return interrupted();
        failure = InterconnectControlFailure(InterconnectControlFailureKind.create, error.toString());
        return false;
      }
      if (!current()) return interrupted();
      if (sessionId.trim().isEmpty) {
        failure = const InterconnectControlFailure(
          InterconnectControlFailureKind.create,
          'Host returned an empty session id',
        );
        return false;
      }

      // The Host is authoritative about the resulting composition. An older
      // runtime can ignore or fall back from the requested preset; never send
      // the orchestrator briefing to that other agent.
      SessionProjections? projections;
      try {
        projections = await connection.client.projections(sessionId);
      } catch (error) {
        if (!current()) return interrupted();
        failure = InterconnectControlFailure(InterconnectControlFailureKind.presetCheck, error.toString());
        return false;
      }
      if (!current()) return interrupted();
      if (projections == null) {
        failure = InterconnectControlFailure(
          InterconnectControlFailureKind.presetCheck,
          'session $sessionId not found after creation',
        );
        return false;
      }
      if (projections.agentPreset != interconnectControlPreset) {
        failure = InterconnectControlFailure(
          InterconnectControlFailureKind.presetUnavailable,
          projections.agentPreset ?? 'default',
        );
        return false;
      }

      final requestId = _newRequestId();
      await _write(prefs, _ControlSessionRecord(sessionId, requestId: requestId));
      if (!current()) return interrupted();
      final delivered = await _sendBriefing(
        connection,
        sessionId,
        requestId,
        current,
        onFailure: (next) => failure = next,
      );
      if (delivered == null) return false;
      opened = await _finishOpening(prefs, delivered, current, (next) => failure = next);
      return opened;
    } finally {
      _inFlight = null;
      if (ref.mounted && _run == run) {
        state = InterconnectControlState(failure: failure);
      }
    }
  }

  Future<String?> _sendBriefing(
    HostConnection connection,
    String sessionId,
    String requestId,
    bool Function() current, {
    required void Function(InterconnectControlFailure) onFailure,
  }) async {
    try {
      await connection.client.prompt(
        sessionId,
        interconnectControlWelcome,
        mode: PromptMode.queue,
        requestId: requestId,
      );
    } catch (error) {
      if (!current()) {
        onFailure(const InterconnectControlFailure(InterconnectControlFailureKind.interrupted));
      } else {
        onFailure(InterconnectControlFailure(InterconnectControlFailureKind.send, error.toString()));
      }
      return null;
    }
    return sessionId;
  }

  Future<bool> _finishOpening(
    SharedPreferences prefs,
    String sessionId,
    bool Function() current,
    void Function(InterconnectControlFailure) onFailure,
  ) async {
    // Delivery is confirmed: clear the pending idempotency marker before any
    // later UI work so a future click only opens this conversation.
    await _write(prefs, _ControlSessionRecord(sessionId));
    if (!current()) {
      onFailure(const InterconnectControlFailure(InterconnectControlFailureKind.interrupted));
      return false;
    }
    ref.read(currentSessionProvider.notifier).select(sessionId);
    return true;
  }

  Future<void> _write(SharedPreferences prefs, _ControlSessionRecord record) async {
    try {
      await prefs.setString(preferenceKey, jsonEncode(record.toJson()));
    } catch (_) {
      // Persistence is best effort. Within this run the Host still has the
      // pending request; a later click cannot target a different session.
    }
  }
}

final interconnectControlProvider = NotifierProvider<InterconnectControlController, InterconnectControlState>(
  InterconnectControlController.new,
);

String _newRequestId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int start, int end) =>
      bytes.sublist(start, end).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}
