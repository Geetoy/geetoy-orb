import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'mesh_state.dart';

/// Sentinel for the phone itself in the drawer's device list. Real node ids
/// are non-empty strings, so the empty string stays unambiguous.
const drawerLocalDeviceId = '';

/// The drawer's selected interconnect device. This is presentation state only:
/// the main shell and its active host stay untouched until a remote session
/// is opened.
class DrawerMeshDeviceController extends Notifier<String> {
  @override
  String build() => drawerLocalDeviceId;

  void select(String nodeId) {
    if (state != nodeId) state = nodeId;
  }
}

final drawerMeshDeviceProvider = NotifierProvider<DrawerMeshDeviceController, String>(
  DrawerMeshDeviceController.new,
);

/// One snapshot of the interconnect tree for the sidebar. Kept outside the
/// full Mesh settings page so opening the drawer does not reset that page's
/// own expansion state or re-run its link polling.
class MeshDrawerSnapshot {
  const MeshDrawerSnapshot({this.status, this.tree, this.error});

  final MeshStatus? status;
  final MeshTree? tree;
  final String? error;

  bool get paired => status?.paired == true;
}

/// Poll the local mesh plugin while the drawer's device list is mounted. The
/// route is loopback-only and cheap; six seconds keeps remote online/running
/// changes reasonably fresh without driving the phone's radio itself.
final drawerMeshDataProvider = StreamProvider.autoDispose<MeshDrawerSnapshot>((ref) async* {
  final api = ref.watch(meshApiProvider);
  if (api == null) {
    yield const MeshDrawerSnapshot();
    return;
  }
  MeshStatus? lastStatus;
  MeshTree? lastTree;
  while (true) {
    try {
      final status = await api.status();
      final tree = status.paired ? await api.tree() : null;
      lastStatus = status;
      lastTree = tree;
      yield MeshDrawerSnapshot(status: status, tree: tree);
    } catch (error) {
      yield MeshDrawerSnapshot(status: lastStatus, tree: lastTree, error: error.toString());
    }
    await Future<void>.delayed(const Duration(seconds: 6));
  }
});
