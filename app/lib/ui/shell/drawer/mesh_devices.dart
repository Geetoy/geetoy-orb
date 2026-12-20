import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../../state/drawer_view_state.dart';
import '../../../state/interconnect_control_state.dart';
import '../../../state/mesh_drawer_state.dart';
import '../../../state/mesh_state.dart';
import '../../common/empty_view.dart';
import '../../mesh/mesh_session_page.dart';
import '../../mesh/mesh_ui.dart';
import '../../theme/app_icons.dart';
import '../../theme/motion.dart';

/// The drawer's device list: the phone itself plus every online/known peer
/// from the Mesh tree. Choosing a device swaps the area below this list from
/// the regular local session list to that peer's sessions (or back).
class MeshDevicesSection extends ConsumerWidget {
  const MeshDevicesSection({super.key, this.onClose});

  /// Closes the drawer after Interconnect Control opened a local conversation.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final control = ref.watch(interconnectControlProvider);
    final selected = ref.watch(drawerMeshDeviceProvider);
    final snapshot = ref.watch(drawerMeshDataProvider).value;
    final peers = [...?snapshot?.tree?.peers]
      ..sort((left, right) {
        if (left.online != right.online) return left.online ? -1 : 1;
        return left.name.toLowerCase().compareTo(right.name.toLowerCase());
      });

    // A device that left the account (or was paired under another account)
    // must not leave the drawer stuck on an unknown node.
    if (selected != drawerLocalDeviceId && snapshot != null && !peers.any((peer) => peer.nodeId == selected)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ref.read(drawerMeshDeviceProvider) == selected) {
          ref.read(drawerMeshDeviceProvider.notifier).select(drawerLocalDeviceId);
        }
      });
    }

    void choose(String nodeId) {
      if (ref.read(drawerSelectionProvider) != null) {
        ref.read(drawerSelectionProvider.notifier).end();
      }
      ref.read(drawerMeshDeviceProvider.notifier).select(nodeId);
    }

    Future<void> openControl() async {
      final opened = await ref.read(interconnectControlProvider.notifier).open();
      if (!opened || !context.mounted) return;
      // The control entry is not a Mesh node: opening its local conversation
      // returns the device list to the real local node, never selects a peer.
      ref.read(drawerMeshDeviceProvider.notifier).select(drawerLocalDeviceId);
      onClose?.call();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
            child: Text(
              l10n.meshMyDevices,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          _InterconnectControlRow(
            key: const ValueKey('drawer-device-interconnect-control'),
            opening: control.opening,
            onTap: control.opening ? null : () => unawaited(openControl()),
          ),
          if (control.opening)
            Padding(
              key: const ValueKey('drawer-interconnect-control-status'),
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l10n.meshControlOpening,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            )
          else if (control.failure case final failure?)
            Container(
              key: const ValueKey('drawer-interconnect-control-error'),
              margin: const EdgeInsets.fromLTRB(2, 0, 2, 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _interconnectControlFailureText(l10n, failure),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                        height: 1.4,
                      ),
                ),
              ),
            ),
          _DeviceRow(
            key: const ValueKey('drawer-device-local'),
            icon: AppIcons.phoneStorage,
            name: l10n.commonThisPhone,
            online: true,
            selected: selected == drawerLocalDeviceId,
            onTap: () => choose(drawerLocalDeviceId),
          ),
          for (final peer in peers)
            _DeviceRow(
              key: ValueKey('drawer-device-${peer.nodeId}'),
              icon: AppIcons.computer,
              name: peer.name,
              online: peer.online,
              selected: selected == peer.nodeId,
              onTap: () => choose(peer.nodeId),
            ),
        ],
      ),
    );
  }
}

/// The pinned virtual control device. It borrows the device row's shape and
/// typography but deliberately has no Mesh id, online dot, selection fill or
/// disclosure chevron.
class _InterconnectControlRow extends StatelessWidget {
  const _InterconnectControlRow({super.key, required this.opening, required this.onTap});

  final bool opening;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            child: Row(
              children: [
                Icon(AppIcons.workflow, size: 20, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.meshControlTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        l10n.meshControlSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                if (opening) ...[
                  SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary),
                  ),
                  const SizedBox(width: 8),
                ],
                Container(
                  key: const ValueKey('drawer-interconnect-control-badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: scheme.brightness == Brightness.dark ? 0.18 : 0.09),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    l10n.meshControlBadge,
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _interconnectControlFailureText(L10n l10n, InterconnectControlFailure failure) {
  final detail = failure.detail ?? '';
  return switch (failure.kind) {
    InterconnectControlFailureKind.notLocal => l10n.meshControlNotLocal,
    InterconnectControlFailureKind.notConnected => l10n.meshControlNotConnected,
    InterconnectControlFailureKind.interrupted => l10n.meshControlInterrupted,
    InterconnectControlFailureKind.savedSession => l10n.meshControlSavedSessionFailed(detail),
    InterconnectControlFailureKind.create => l10n.meshControlCreateFailed(detail),
    InterconnectControlFailureKind.presetCheck => l10n.meshControlPresetCheckFailed(detail),
    InterconnectControlFailureKind.presetUnavailable => l10n.meshControlPresetUnavailable(detail),
    InterconnectControlFailureKind.send => l10n.meshControlSendFailed(detail),
  };
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    super.key,
    required this.icon,
    required this.name,
    required this.online,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String name;
  final bool online;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = selected ? scheme.primary : scheme.onSurfaceVariant;
    final status = online ? l10n.meshOnline : l10n.meshOffline;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: scheme.brightness == Brightness.dark ? 0.18 : 0.09)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            child: Row(
              children: [
                Icon(icon, size: 20, color: foreground),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: selected ? scheme.onSurface : null,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: online ? const Color(0xFF2BAE66) : scheme.outline,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            status,
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(selected ? AppIcons.expand : AppIcons.disclosure, size: 16, color: foreground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sessions of the interconnect device selected in [MeshDevicesSection].
/// It deliberately opens the same [MeshSessionPage] as the full Mesh page, so
/// history, live events and attachment support are identical.
class MeshDeviceSessionList extends ConsumerWidget {
  const MeshDeviceSessionList({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final selected = ref.watch(drawerMeshDeviceProvider);
    if (selected == drawerLocalDeviceId) return const SizedBox.shrink();
    final async = ref.watch(drawerMeshDataProvider);
    final snapshot = async.value;
    if (snapshot == null) {
      if (async.isLoading) return const Center(child: CircularProgressIndicator());
      return _DeviceMessage(
        icon: AppIcons.offline,
        title: l10n.meshRequestFailed,
        retry: () => ref.invalidate(drawerMeshDataProvider),
      );
    }
    final peers = snapshot.tree?.peers ?? const <MeshNode>[];
    MeshNode? peer;
    for (final node in peers) {
      if (node.nodeId == selected) {
        peer = node;
        break;
      }
    }
    if (peer == null) {
      return _DeviceMessage(
        icon: AppIcons.offline,
        title: snapshot.error == null ? l10n.meshReadOnlyHint : l10n.meshRequestFailed,
        retry: snapshot.error == null ? null : () => ref.invalidate(drawerMeshDataProvider),
      );
    }
    final node = peer;
    if (!node.online) {
      return _DeviceMessage(icon: AppIcons.offline, title: l10n.meshReadOnlyHint);
    }

    final rows = <_MeshSessionRowData>[];
    for (final workspace in node.workspaces) {
      for (final session in workspace.sessions) {
        rows.add(_MeshSessionRowData(workspace: workspace, session: session));
      }
    }
    rows.sort((left, right) => right.session.updatedAt.compareTo(left.session.updatedAt));
    if (rows.isEmpty) {
      return _DeviceMessage(icon: AppIcons.chat, title: l10n.meshDeviceNoSessions);
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 24),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        final row = rows[index];
        final session = row.session;
        final canChat = session.controllable && node.online;
        final details = <String>[meshStatusLabel(l10n, session.status)];
        if (session.status == 'idle') {
          final updated = meshUpdatedLabel(context, session.updatedAt);
          if (updated.isNotEmpty) details.add(updated);
        }
        if (row.workspace.name.trim().isNotEmpty) details.add(row.workspace.name);
        if (!canChat) details.add(l10n.meshReadOnly);
        final scheme = Theme.of(context).colorScheme;
        return Material(
          key: ValueKey('drawer-mesh-session-${session.nodeId}/${session.sessionId}'),
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (ref.read(drawerMeshDeviceProvider) != selected) return;
              final navigator = Navigator.of(context);
              unawaited(
                navigator.push(
                  MeshSessionPage.route(
                    nodeId: node.nodeId,
                    sessionId: session.sessionId,
                    title: session.title,
                    nodeName: node.name,
                    workspaceName: row.workspace.name,
                    controllable: canChat,
                  ),
                ),
              );
              Future<void>.delayed(AppMotion.slow, onClose);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 9, 8, 9),
              child: Row(
                children: [
                  Icon(
                    canChat ? AppIcons.chat : AppIcons.lock,
                    size: 20,
                    color: canChat ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          details.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(AppIcons.disclosure, size: 16, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MeshSessionRowData {
  const _MeshSessionRowData({required this.workspace, required this.session});

  final MeshWorkspace workspace;
  final MeshSession session;
}

class _DeviceMessage extends StatelessWidget {
  const _DeviceMessage({required this.icon, required this.title, this.retry});

  final IconData icon;
  final String title;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: EmptyView(
          compact: true,
          icon: icon,
          title: title,
          actionLabel: retry == null ? null : l10n.commonRetry,
          onAction: retry,
        ),
      ),
    );
  }
}
