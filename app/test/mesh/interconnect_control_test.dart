import 'dart:async';
import 'dart:convert';

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/interconnect_control_state.dart';
import 'package:dsh_app/state/mesh_drawer_state.dart';
import 'package:dsh_app/state/mesh_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/state/workspaces_state.dart';
import 'package:dsh_app/ui/shell/drawer/mesh_devices.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';
import '../shell/golden_harness.dart' show FakeRuntime, FakeSettings, runningStatus;
import '../workspace/support.dart';

/// A real in-memory DSH RPC host with the three extra session methods the
/// controller uses. Session creation and workspace selection still go through
/// the production SessionsController and DshClient.
class _ControlHost extends FakeWorkspaceHost {
  _ControlHost() : super(folders: ['/root/workspace']);

  final Map<String, String?> _presets = {};
  final Set<String> _onHost = {};
  final List<Map<String, Object?>> createRequests = [];
  final List<Map<String, Object?>> promptRequests = [];
  final List<String> projectionReads = [];
  final List<String> createdIds = [];
  final Completer<void> createEntered = Completer<void>();

  Completer<void>? createGate;
  DshRemoteException? createFailure;
  DshRemoteException? promptFailure;
  String? actualPreset = interconnectControlPreset;

  void seedControlSession(String id, {String? preset = interconnectControlPreset}) {
    _onHost.add(id);
    _presets[id] = preset;
  }

  void deleteSession(String id) => _onHost.remove(id);

  @override
  Future<RpcResult> call(String endpoint, Map<String, Object?> args, {Duration? timeout}) async {
    final request = (args['request'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
    switch (endpoint) {
      case 'session/create':
        createRequests.add(Map<String, Object?>.of(request));
        if (!createEntered.isCompleted) createEntered.complete();
        final gate = createGate;
        if (gate != null) await gate.future;
        final failure = createFailure;
        if (failure != null) return RpcError(failure);
        final result = await super.call(endpoint, args, timeout: timeout);
        if (result is RpcOk) {
          final value = (result.value as Map?)?.cast<String, Object?>();
          final id = value?['sessionId'] as String?;
          if (id != null) {
            createdIds.add(id);
            _onHost.add(id);
            _presets[id] = actualPreset;
          }
        }
        return result;
      case 'session/projections':
        final id = request['sessionId'] as String? ?? '';
        projectionReads.add(id);
        if (!_onHost.contains(id)) return const RpcOk(null);
        return RpcOk({
          'asOfSeq': 1,
          'values': {'agentPreset': _presets[id], 'title': '互联控制'},
        });
      case 'session/prompt':
        promptRequests.add(Map<String, Object?>.of(request));
        final failure = promptFailure;
        if (failure != null) return RpcError(failure);
        return RpcOk({'requestId': request['requestId']});
    }
    return super.call(endpoint, args, timeout: timeout);
  }
}

class _MutableActiveHost extends ActiveHostController {
  _MutableActiveHost(this.initial);

  final HostRef initial;

  @override
  HostRef build() => initial;

  void switchTo(HostRef next) => state = next;
}

/// Production controllers over a fake Host transport and mocked preferences.
class _ControlScope {
  _ControlScope({_ControlHost? host, this.initialHost = HostRef.local, bool connected = true})
    : host = host ?? _ControlHost() {
    connection = workspaceHost(this.host);
    connectionState = connected ? AsyncData<HostConnection?>(connection) : const AsyncLoading<HostConnection?>();
  }

  final _ControlHost host;
  final HostRef initialHost;
  late final HostConnection connection;
  late final AsyncValue<HostConnection?> connectionState;

  List<Override> get overrides => [
    activeHostProvider.overrideWith(() => _MutableActiveHost(initialHost)),
    activeConnectionProvider.overrideWithValue(connectionState),
    localRuntimeProvider.overrideWith(() => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus))),
    // Deliberately on: the control session must not silently inherit the
    // global "auto approve commands" escalation.
    settingsProvider.overrideWith(() => FakeSettings(const AppSettings(loaded: true, autoApproveCommands: true))),
  ];
}

Future<void> _settle([int turns = 30]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

ProviderContainer _containerFor(_ControlScope scope) {
  final container = ProviderContainer(overrides: scope.overrides);
  addTearDown(container.dispose);
  container.listen(sessionsProvider, (_, _) {});
  container.listen(workspacesProvider, (_, _) {});
  container.listen(currentSessionProvider, (_, _) {});
  return container;
}

Map<String, Object?>? _recordIn(String? raw) {
  if (raw == null) return null;
  final value = jsonDecode(raw);
  return (value as Map).cast<String, Object?>();
}

Future<void> _selectSavedSession(String id) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(InterconnectControlController.preferenceKey, jsonEncode({'sessionId': id}));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Interconnect Control session lifecycle', () {
    test(
      'creates in the local default workspace, confirms computer-use, queues the desktop briefing and opens it',
      () async {
        final scope = _ControlScope();
        final workspace = scope.host.seedWorkspace('/root/workspace');
        final container = _containerFor(scope);
        await _settle();

        expect(await container.read(interconnectControlProvider.notifier).open(), isTrue);
        await _settle();

        final id = scope.host.createdIds.single;
        expect(scope.host.createRequests, hasLength(1));
        expect(scope.host.createRequests.single['workspaceId'], workspace['workspaceId']);
        expect(scope.host.createRequests.single['agentPreset'], 'computer-use');
        expect(scope.host.argsOf('commands/execute'), isEmpty, reason: 'the control preset keeps its own approvals');

        final prompt = scope.host.promptRequests.single;
        expect(prompt['sessionId'], id);
        expect(prompt['mode'], 'queue');
        expect(prompt['requestId'], isA<String>().having((value) => value.isNotEmpty, 'non-empty', isTrue));
        expect(prompt['content'], [
          {'type': 'text', 'text': interconnectControlWelcome},
        ]);
        expect(interconnectControlWelcome.split('\n'), hasLength(5));
        for (final tool in const [
          'remote_fs_roots',
          'remote_fs_list',
          'remote_fs_search',
          'remote_fs_read',
          'remote_fs_copy',
          'remote_exec',
          'device_agent',
          'device_agent_devices',
          'device_agent_status',
          'device_agent_stop',
        ]) {
          expect(interconnectControlWelcome, contains(tool));
        }

        expect(container.read(currentSessionProvider), id);
        expect(container.read(interconnectControlProvider).opening, isFalse);
        expect(container.read(interconnectControlProvider).failure, isNull);
        final stored = _recordIn(
          (await SharedPreferences.getInstance()).getString(InterconnectControlController.preferenceKey),
        );
        expect(stored, {'sessionId': id});
      },
    );

    test('reuses an existing saved local session without creating or sending the briefing again', () async {
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.seedControlSession('existing-control');
      await _selectSavedSession('existing-control');
      final container = _containerFor(scope);
      await _settle();

      expect(await container.read(interconnectControlProvider.notifier).open(), isTrue);
      await _settle();

      expect(scope.host.projectionReads, ['existing-control']);
      expect(scope.host.createRequests, isEmpty);
      expect(scope.host.promptRequests, isEmpty);
      expect(container.read(currentSessionProvider), 'existing-control');
      expect(container.read(interconnectControlProvider).failure, isNull);
    });

    test('a deleted saved session is forgotten and replaced with a newly briefed session', () async {
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.seedControlSession('deleted-control');
      await _selectSavedSession('deleted-control');
      final container = _containerFor(scope);
      await _settle();
      scope.host.deleteSession('deleted-control');

      expect(await container.read(interconnectControlProvider.notifier).open(), isTrue);
      await _settle();

      expect(scope.host.projectionReads.first, 'deleted-control');
      final created = scope.host.createdIds.single;
      expect(created, isNot('deleted-control'));
      expect(scope.host.promptRequests.single['sessionId'], created);
      expect(
        _recordIn((await SharedPreferences.getInstance()).getString(InterconnectControlController.preferenceKey)),
        {'sessionId': created},
      );
      expect(container.read(currentSessionProvider), created);

      // Later clicks return to that replacement, including after a restart.
      final next = _containerFor(_ControlScope(host: scope.host));
      await _settle();
      expect(await next.read(interconnectControlProvider.notifier).open(), isTrue);
      expect(scope.host.createdIds, [created]);
      expect(scope.host.promptRequests, hasLength(1));
      expect(next.read(currentSessionProvider), created);
    });

    test('send failure keeps the UI closed and retries the same session with the same idempotency key', () async {
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.promptFailure = const DshRemoteException('gateway/internal', 'queue unavailable');
      final container = _containerFor(scope);
      await _settle();
      final controller = container.read(interconnectControlProvider.notifier);

      expect(await controller.open(), isFalse);
      final id = scope.host.createdIds.single;
      final requestId = scope.host.promptRequests.single['requestId'] as String;
      expect(container.read(currentSessionProvider), isNull);
      expect(container.read(interconnectControlProvider).opening, isFalse);
      final failure = container.read(interconnectControlProvider).failure;
      expect(failure?.kind, InterconnectControlFailureKind.send);
      expect(failure?.detail, contains('gateway/internal'));
      expect(failure?.detail, contains('queue unavailable'));
      expect(
        _recordIn((await SharedPreferences.getInstance()).getString(InterconnectControlController.preferenceKey)),
        {'sessionId': id, 'requestId': requestId},
      );

      scope.host.promptFailure = null;
      expect(await controller.open(), isTrue);
      await _settle();
      expect(scope.host.createdIds, [id]);
      expect(scope.host.createRequests, hasLength(1));
      expect(scope.host.promptRequests, hasLength(2));
      expect(scope.host.promptRequests.last['sessionId'], id);
      expect(scope.host.promptRequests.last['requestId'], requestId);
      expect(container.read(currentSessionProvider), id);
      expect(container.read(interconnectControlProvider).failure, isNull);
      expect(
        _recordIn((await SharedPreferences.getInstance()).getString(InterconnectControlController.preferenceKey)),
        {'sessionId': id},
      );
    });

    test('a runtime that falls back from computer-use gets no briefing and no opened session', () async {
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.actualPreset = 'orb-phone';
      final container = _containerFor(scope);
      await _settle();
      final controller = container.read(interconnectControlProvider.notifier);

      expect(await controller.open(), isFalse);
      expect(scope.host.createRequests.single['agentPreset'], 'computer-use');
      expect(scope.host.createdIds, hasLength(1));
      expect(scope.host.promptRequests, isEmpty);
      expect(container.read(currentSessionProvider), isNull);
      final failure = container.read(interconnectControlProvider).failure;
      expect(failure?.kind, InterconnectControlFailureKind.presetUnavailable);
      expect(failure?.detail, 'orb-phone');
      expect((await SharedPreferences.getInstance()).getString(InterconnectControlController.preferenceKey), isNull);
    });

    test('a missing computer-use preset stays a diagnosable creation error', () async {
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.createFailure = const DshRemoteException(
        'agent-preset/not-found',
        'preset computer-use is not installed',
      );
      final container = _containerFor(scope);
      await _settle();

      expect(await container.read(interconnectControlProvider.notifier).open(), isFalse);
      expect(scope.host.promptRequests, isEmpty);
      expect(container.read(currentSessionProvider), isNull);
      final failure = container.read(interconnectControlProvider).failure;
      expect(failure?.kind, InterconnectControlFailureKind.create);
      expect(failure?.detail, contains('agent-preset/not-found'));
      expect(failure?.detail, contains('computer-use'));
      expect((await SharedPreferences.getInstance()).getString(InterconnectControlController.preferenceKey), isNull);
    });

    test('does nothing while the local connection is not ready or another host is active', () async {
      final connecting = _ControlScope(connected: false);
      connecting.host.seedWorkspace('/root/workspace');
      final first = _containerFor(connecting);
      await _settle();
      expect(await first.read(interconnectControlProvider.notifier).open(), isFalse);
      expect(first.read(interconnectControlProvider).failure?.kind, InterconnectControlFailureKind.notConnected);
      expect(connecting.host.createRequests, isEmpty);
      expect(connecting.host.promptRequests, isEmpty);
      expect(first.read(currentSessionProvider), isNull);

      final remote = _ControlScope(initialHost: const HostRef.ssh('pc'));
      remote.host.seedWorkspace('/root/workspace');
      final second = _containerFor(remote);
      await _settle();
      expect(await second.read(interconnectControlProvider.notifier).open(), isFalse);
      expect(second.read(interconnectControlProvider).failure?.kind, InterconnectControlFailureKind.notLocal);
      expect(remote.host.createRequests, isEmpty);
      expect(remote.host.promptRequests, isEmpty);
      expect(second.read(currentSessionProvider), isNull);
    });

    test('concurrent opens share one creation and one queue operation', () async {
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.createGate = Completer<void>();
      final container = _containerFor(scope);
      await _settle();
      final controller = container.read(interconnectControlProvider.notifier);

      final first = controller.open();
      final second = controller.open();
      expect(identical(first, second), isTrue);
      expect(container.read(interconnectControlProvider).opening, isTrue);
      await scope.host.createEntered.future;
      await _settle();
      expect(scope.host.createRequests, hasLength(1));
      expect(scope.host.promptRequests, isEmpty);

      scope.host.createGate!.complete();
      expect(await Future.wait([first, second]), [true, true]);
      await _settle();
      expect(scope.host.createRequests, hasLength(1));
      expect(scope.host.promptRequests, hasLength(1));
      expect(scope.host.createdIds, hasLength(1));
      expect(container.read(currentSessionProvider), scope.host.createdIds.single);
      expect(container.read(interconnectControlProvider).opening, isFalse);
      expect(container.read(interconnectControlProvider).failure, isNull);
    });

    test('switching away from the local host during creation interrupts without briefing or opening', () async {
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.createGate = Completer<void>();
      final container = _containerFor(scope);
      await _settle();

      final opening = container.read(interconnectControlProvider.notifier).open();
      await scope.host.createEntered.future;
      (container.read(activeHostProvider.notifier) as _MutableActiveHost).switchTo(const HostRef.ssh('pc'));
      await _settle();
      scope.host.createGate!.complete();
      expect(await opening, isFalse);
      await _settle();

      expect(scope.host.createdIds, hasLength(1));
      expect(scope.host.promptRequests, isEmpty);
      expect(container.read(currentSessionProvider), isNull);
      expect(container.read(interconnectControlProvider).opening, isFalse);
      expect(container.read(interconnectControlProvider).failure?.kind, InterconnectControlFailureKind.interrupted);
      expect((await SharedPreferences.getInstance()).getString(InterconnectControlController.preferenceKey), isNull);
    });

    test('virtual entry copy exists in both merged languages', () {
      final zh = lookupL10n(const Locale('zh', 'CN'));
      final en = lookupL10n(const Locale('en'));
      expect([zh.meshControlTitle, zh.meshControlSubtitle, zh.meshControlBadge], ['互联控制', '虚拟设备 · 调度所有设备', '虚拟']);
      expect(
        [en.meshControlTitle, en.meshControlSubtitle, en.meshControlBadge],
        ['Interconnect Control', 'Virtual device · orchestrate all devices', 'Virtual'],
      );
      expect(zh.meshControlPresetUnavailable('orb-phone'), contains('computer-use'));
      expect(en.meshControlPresetUnavailable('orb-phone'), contains('computer-use'));
    });
  });

  group('Interconnect Control drawer row', () {
    Widget section(_ControlScope scope, {VoidCallback? onClose, MeshDrawerSnapshot? snapshot}) => testApp(
      MeshDevicesSection(onClose: onClose),
      overrides: [
        ...scope.overrides,
        drawerMeshDataProvider.overrideWith(
          (ref) => Stream.value(snapshot ?? const MeshDrawerSnapshot(status: MeshStatus(paired: false))),
        ),
      ],
    );
    const peerSnapshot = MeshDrawerSnapshot(
      status: MeshStatus(paired: true, connection: 'connected'),
      tree: MeshTree(
        nodes: [MeshNode(nodeId: 'pc', name: 'PC', platform: 'windows', online: true, self: false)],
        cursor: 1,
      ),
    );

    testWidgets('stays pinned with no paired or online peers beside the real rows', (tester) async {
      usePhoneView(tester);
      final scope = _ControlScope();
      await tester.pumpWidget(section(scope));
      await tester.pump();

      expect(find.text('我的设备'), findsOneWidget);
      expect(find.text('互联控制'), findsOneWidget);
      expect(find.text('虚拟设备 · 调度所有设备'), findsOneWidget);
      expect(find.text('虚拟'), findsOneWidget);
      final control = find.byKey(const ValueKey('drawer-device-interconnect-control'));
      expect(control, findsOneWidget);
      expect(find.descendant(of: control, matching: find.text('在线')), findsNothing);
      expect(find.descendant(of: control, matching: find.text('离线')), findsNothing);
      expect(find.byKey(const ValueKey('drawer-device-local')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-interconnect-control-badge')), findsOneWidget);
      expect(
        tester.getTopLeft(control).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('drawer-device-local'))).dy),
      );

      final container = ProviderScope.containerOf(tester.element(find.byType(MeshDevicesSection)));
      expect(container.read(drawerMeshDeviceProvider), drawerLocalDeviceId);
      expect(container.read(interconnectControlProvider).failure, isNull);
      expect(find.byKey(const ValueKey('drawer-interconnect-control-error')), findsNothing);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('does not change real peer ordering, statuses or selection', (tester) async {
      usePhoneView(tester);
      final scope = _ControlScope();
      final snapshot = MeshDrawerSnapshot(
        status: const MeshStatus(paired: true, connection: 'connected'),
        tree: MeshTree.fromJson({
          'cursor': 1,
          'nodes': [
            {'nodeId': 'self', 'name': 'Phone', 'self': true, 'online': true},
            {'nodeId': 'z-offline', 'name': 'Zeta', 'online': false},
            {'nodeId': 'a-online', 'name': 'Alpha', 'online': true},
            {'nodeId': 'b-offline', 'name': 'Beta', 'online': false},
          ],
        }),
      );
      await tester.pumpWidget(section(scope, snapshot: snapshot));
      await tester.pump();

      Finder row(String id) => find.byKey(ValueKey('drawer-device-$id'));
      final order = ['interconnect-control', 'local', 'a-online', 'b-offline', 'z-offline'];
      final tops = [for (final id in order) tester.getTopLeft(row(id)).dy];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]), reason: '${order[i]} stays in its real device order');
      }
      expect(find.descendant(of: row('local'), matching: find.text('在线')), findsOneWidget);
      expect(find.descendant(of: row('a-online'), matching: find.text('在线')), findsOneWidget);
      expect(find.descendant(of: row('b-offline'), matching: find.text('离线')), findsOneWidget);
      expect(find.descendant(of: row('z-offline'), matching: find.text('离线')), findsOneWidget);
      expect(find.descendant(of: row('interconnect-control'), matching: find.text('在线')), findsNothing);
      expect(find.descendant(of: row('interconnect-control'), matching: find.text('离线')), findsNothing);

      final container = ProviderScope.containerOf(tester.element(find.byType(MeshDevicesSection)));
      await tester.tap(row('a-online'));
      await tester.pump();
      expect(container.read(drawerMeshDeviceProvider), 'a-online');
      expect(container.read(currentSessionProvider), isNull);
      expect(scope.host.createRequests, isEmpty);
      expect(scope.host.promptRequests, isEmpty);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'tap creates, sends the briefing, opens the conversation, closes the drawer and comes back to the same session',
      (tester) async {
        usePhoneView(tester);
        final scope = _ControlScope();
        scope.host.seedWorkspace('/root/workspace');
        var closes = 0;
        await tester.pumpWidget(section(scope, onClose: () => closes++, snapshot: peerSnapshot));
        await tester.pump();
        final container = ProviderScope.containerOf(tester.element(find.byType(MeshDevicesSection)));
        container.read(drawerMeshDeviceProvider.notifier).select('pc');
        await tester.pump();
        expect(container.read(drawerMeshDeviceProvider), 'pc');

        await tester.tap(find.byKey(const ValueKey('drawer-device-interconnect-control')));
        for (var i = 0; i < 100 && container.read(currentSessionProvider) == null; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        await tester.pump(const Duration(milliseconds: 10));
        final id = scope.host.createdIds.single;
        expect(container.read(currentSessionProvider), id);
        expect(closes, 1);
        expect(container.read(drawerMeshDeviceProvider), drawerLocalDeviceId);
        expect(scope.host.createRequests.single['agentPreset'], 'computer-use');
        expect((scope.host.promptRequests.single['content'] as List).single, {
          'type': 'text',
          'text': interconnectControlWelcome,
        });
        expect(container.read(interconnectControlProvider).opening, isFalse);
        expect(find.byKey(const ValueKey('drawer-interconnect-control-error')), findsNothing);
        expect(find.text('互联控制'), findsOneWidget);
        expect(find.text('虚拟'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('drawer-device-interconnect-control')));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(closes, 2);
        expect(container.read(currentSessionProvider), id);
        expect(scope.host.createRequests, hasLength(1));
        expect(scope.host.promptRequests, hasLength(1));

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets('a failed send leaves the previous conversation active and shows the error in the drawer', (
      tester,
    ) async {
      usePhoneView(tester);
      final scope = _ControlScope();
      scope.host.seedWorkspace('/root/workspace');
      scope.host.promptFailure = const DshRemoteException('gateway/internal', 'queue unavailable');
      var closes = 0;
      await tester.pumpWidget(section(scope, onClose: () => closes++, snapshot: peerSnapshot));
      await tester.pump();
      final container = ProviderScope.containerOf(tester.element(find.byType(MeshDevicesSection)));
      container.read(drawerMeshDeviceProvider.notifier).select('pc');
      await tester.pump(const Duration(milliseconds: 10));

      await tester.tap(find.byKey(const ValueKey('drawer-device-interconnect-control')));
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        final state = container.read(interconnectControlProvider);
        if (!state.opening && state.failure != null) break;
      }
      await tester.pump();

      expect(closes, 0);
      expect(container.read(currentSessionProvider), isNull);
      expect(container.read(drawerMeshDeviceProvider), 'pc');
      final state = container.read(interconnectControlProvider);
      expect(state.opening, isFalse);
      expect(state.failure?.kind, InterconnectControlFailureKind.send);
      expect(find.byKey(const ValueKey('drawer-interconnect-control-error')), findsOneWidget);
      expect(find.textContaining('调度简报发送失败'), findsOneWidget);
      expect(find.textContaining('gateway/internal'), findsOneWidget);
      expect(find.textContaining('queue unavailable'), findsOneWidget);
      // The fixed virtual device and the real local device remain ordinary,
      // usable rows; the failure did not leak into their online state.
      expect(find.text('互联控制'), findsOneWidget);
      expect(find.text('虚拟设备 · 调度所有设备'), findsOneWidget);
      expect(find.text('虚拟'), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-device-local')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-device-interconnect-control')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
