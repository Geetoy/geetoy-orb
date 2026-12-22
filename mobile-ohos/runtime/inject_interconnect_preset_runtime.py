"""Build runtime7 from runtime5 with the phone Interconnect Control preset.

Runtime5 already contains mesh-plugin 0.1.13 and the OHOS attachment storage
boundary fix. The phone engine mounts its built-in presets from the extracted
runtime tree's dsh-web-app bundle, not from the bridge bundle copy. Append the
verified controller preset to that active shipped preset file, refresh its
manifest row, and bump the runtime identity so the phone re-extracts it once.
"""
import hashlib
import importlib.util
import io
import json
import tempfile
import zipfile
from pathlib import Path

BASE = Path('/opt/geetoy/composed-runtime5/dsh-runtime-rawfile.zip')
OUTDIR = Path('/opt/geetoy/composed-runtime7')
OUT = OUTDIR / 'dsh-runtime-rawfile.zip'
BLOCK = Path('/mnt/f/AI ELF/tools/wsl/interconnect-control-preset.yaml')
COMPOSE = Path('/opt/geetoy/repo-aielf/runtime/ohos/package/compose-runtime.py')
REL = 'node_modules/@deepseek-ai/dsh-web-app/presets/standard.patch.yml'
OLD_SHA = '3006cc3780cddaa7fb0089e5854e6bbef4409cf1d425930fd835226b95660afd'


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def digest_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open('rb') as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def main():
    if OUTDIR.exists():
        raise SystemExit('output already exists: ' + str(OUTDIR))
    block = BLOCK.read_bytes()
    if b'id: computer-use' not in block or b'dsh-runtime/tree/runtime/ohos/dsh-mesh-plugin' not in block:
        raise SystemExit('preset fragment is not the verified phone controller variant')
    OUTDIR.mkdir(parents=True)
    with tempfile.TemporaryDirectory(prefix='control-runtime-') as td:
        staging = Path(td)
        with zipfile.ZipFile(BASE) as outer:
            nested = outer.read('dsh-runtime/runtime.zip')
        with zipfile.ZipFile(io.BytesIO(nested)) as inner:
            inner.extractall(staging)
        target = staging / 'files' / REL
        old = target.read_bytes()
        if sha(old) != OLD_SHA:
            raise SystemExit('unexpected runtime5 shipped preset hash: ' + sha(old))
        separator = b'' if old.endswith(b'\n\n') else (b'\n' if old.endswith(b'\n') else b'\n\n')
        new = old + separator + block
        target.write_bytes(new)
        manifest_path = staging / 'manifest.json'
        manifest = json.loads(manifest_path.read_text())
        old_version = manifest['runtimeVersion']
        rows = manifest['files']
        row = next(r for r in rows if r['path'] == REL)
        row['size'] = len(new)
        row['sha256'] = sha(new)
        payload_json = json.dumps({'target': 'ohos', 'dsh': manifest['dshVersion'],
                                   'node': manifest['nodeVersion'], 'files': rows},
                                  ensure_ascii=False, sort_keys=True, indent=2) + '\n'
        identity = sha(payload_json.encode())
        manifest['runtimeVersion'] = 'ohos-' + identity[:24]
        manifest_path.write_bytes((json.dumps(manifest, ensure_ascii=False, sort_keys=True,
                                              indent=2) + '\n').encode())

        spec = importlib.util.spec_from_file_location('compose_runtime', COMPOSE)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        runtime_arc = staging / 'runtime.zip'
        container = mod.write_runtime_archive(staging, runtime_arc)
        mod.write_transport_archive(runtime_arc, OUT)
        report = {'runtimeVersion': manifest['runtimeVersion'],
                  'previousRuntimeVersion': old_version,
                  'preset': {'rowId': 'preset-interconnect-control', 'id': 'computer-use',
                             'name': '互联控制', 'order': 6},
                  'activePresetFile': {'path': REL, 'originalSha256': OLD_SHA,
                                       'size': len(new), 'sha256': sha(new)},
                  'presetFragment': {'path': str(BLOCK), 'sha256': sha(block)},
                  'unchangedRuntime5': True,
                  'archive': container, 'archivePath': str(OUT),
                  'archiveBytes': OUT.stat().st_size, 'archiveSha256': digest_file(OUT),
                  'fileCount': len(rows)}
        (OUTDIR / 'runtime7-report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
        print(json.dumps({k: report[k] for k in ('runtimeVersion', 'previousRuntimeVersion', 'fileCount', 'archiveBytes', 'archiveSha256', 'preset')}))


if __name__ == '__main__':
    main()
