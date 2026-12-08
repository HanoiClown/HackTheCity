"""Build the editable Roblox place deterministically, using only Python's stdlib."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent
SOURCES = [
    ('1_GameConfig', 'ModuleScript', 'ReplicatedStorage'),
    ('2_ProceduralModels', 'ModuleScript', 'ReplicatedStorage'),
    ('3_WorldBuilder', 'Script', 'ServerScriptService'),
    ('4_DataAndFactionManager', 'ModuleScript', 'ServerScriptService'),
    ('5_TycoonEngine', 'ModuleScript', 'ServerScriptService'),
    ('6_CityHackingAndPvP', 'ModuleScript', 'ServerScriptService'),
    ('7_GameServer', 'Script', 'ServerScriptService'),
    ('8_ClientUIAndQTE', 'LocalScript', 'StarterPlayerScripts'),
    ('9_ClientVFXAndAnimations', 'LocalScript', 'StarterPlayerScripts'),
]


def property_node(parent: ET.Element, kind: str, name: str, value) -> ET.Element:
    node = ET.SubElement(parent, kind, name=name)
    if kind == 'bool':
        node.text = 'true' if value else 'false'
    elif kind == 'Color3':
        for key, component in zip(('R', 'G', 'B'), value):
            ET.SubElement(node, key).text = str(component / 255)
    elif kind == 'Vector3':
        for key, component in zip(('X', 'Y', 'Z'), value):
            ET.SubElement(node, key).text = str(component)
    else:
        node.text = str(value)
    return node


def item(parent: ET.Element, cls: str, name: str, identifier: str):
    node = ET.SubElement(parent, 'Item', {'class': cls, 'referent': identifier})
    props = ET.SubElement(node, 'Properties')
    property_node(props, 'string', 'Name', name)
    return node, props


def build(output: Path, compile_sources: bool = True) -> dict:
    root = ET.Element('roblox', {
        'version': '4',
        'xmlns:xmime': 'http://www.w3.org/2005/05/xmlmime',
        'xmlns:xsi': 'http://www.w3.org/2001/XMLSchema-instance',
    })
    ET.SubElement(root, 'External').text = 'null'
    ET.SubElement(root, 'External').text = 'nil'
    services = {}
    service_props = {}
    for name in ('Workspace','Lighting','ReplicatedStorage','ServerScriptService',
                 'StarterPlayer','StarterGui','Players','Teams','SoundService','ReplicatedFirst'):
        services[name], service_props[name] = item(root, name, name, 'RBX_' + name)
    services['StarterPlayerScripts'], _ = item(
        services['StarterPlayer'], 'StarterPlayerScripts', 'StarterPlayerScripts', 'RBX_StarterPlayerScripts')
    _, workspace_props = services['Workspace'], service_props['Workspace']
    property_node(workspace_props, 'float', 'Gravity', 196.2)
    property_node(workspace_props, 'float', 'FallenPartsDestroyHeight', -150)
    property_node(workspace_props, 'bool', 'StreamingEnabled', True)
    property_node(workspace_props, 'int', 'StreamingMinRadius', 128)
    property_node(workspace_props, 'int', 'StreamingTargetRadius', 320)
    property_node(workspace_props, 'token', 'ModelStreamingBehavior', 2)
    property_node(service_props['StarterPlayer'], 'float', 'CharacterWalkSpeed', 18)
    property_node(service_props['StarterPlayer'], 'float', 'CameraMaxZoomDistance', 120)
    property_node(service_props['StarterPlayer'], 'float', 'CameraMinZoomDistance', 6)
    property_node(service_props['StarterGui'], 'bool', 'ResetPlayerGuiOnSpawn', False)
    lighting = service_props['Lighting']
    property_node(lighting, 'token', 'Technology', 4)
    property_node(lighting, 'float', 'Brightness', 2.3)
    property_node(lighting, 'float', 'ClockTime', 14.5)
    property_node(lighting, 'bool', 'GlobalShadows', True)
    property_node(lighting, 'Color3', 'Ambient', (108,126,162))
    property_node(lighting, 'Color3', 'OutdoorAmbient', (139,161,189))
    property_node(lighting, 'float', 'ExposureCompensation', .1)
    manifest = {'format': 'Roblox XML v4', 'sources': [], 'output': output.name}
    compiler = ROOT/'tools'/'luau'/'luau-compile.exe'
    for name, cls, service in SOURCES:
        path = ROOT/'src'/(name+'.lua')
        if not path.exists():
            raise FileNotFoundError(f'Required gameplay source missing: {path.name}')
        source = path.read_text(encoding='utf-8-sig')
        if '\x00' in source:
            raise ValueError(f'NUL byte in {path.name}')
        if '-- TODO' in source or re.search(r'\bTODO\b', source):
            raise ValueError(f'Unimplemented TODO in {path.name}')
        if name == '1_GameConfig':
            match = re.search(r'Config\.BuildId\s*=\s*"([^"]+)"', source)
            if match:
                manifest['build_id'] = match.group(1)
        if compile_sources:
            if not compiler.exists():
                raise FileNotFoundError('Official Luau compiler missing; use --skip-compile only for packaging.')
            run = subprocess.run([str(compiler),'--null',str(path)],capture_output=True,text=True)
            if run.returncode:
                raise RuntimeError(f'{path.name}:\n{run.stdout}\n{run.stderr}')
        _, props = item(services[service], cls, name, 'RBX_' + name)
        property_node(props, 'ProtectedString', 'Source', source)
        if cls != 'ModuleScript':
            property_node(props, 'bool', 'Disabled', False)
        manifest['sources'].append({
            'file': path.name, 'class': cls, 'parent': service,
            'lines': len(source.splitlines()),
            'sha256': hashlib.sha256(source.encode('utf-8')).hexdigest(),
        })
    ET.indent(root, space='  ')
    output.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(root).write(output, encoding='utf-8', xml_declaration=True)
    parsed = ET.parse(output).getroot()
    scripts = [n for n in parsed.iter('Item') if n.attrib['class'] in ('Script','ModuleScript','LocalScript')]
    assert len(scripts) == 9, f'Expected nine gameplay scripts, found {len(scripts)}'
    for node, source_entry in zip(scripts, sorted(manifest['sources'], key=lambda s:(
        ['ReplicatedStorage','ServerScriptService','StarterPlayerScripts'].index(s['parent']),s['file']))):
        # Compare using embedded script name, independent of service traversal order.
        name = node.find("Properties/string[@name='Name']").text
        original = (ROOT/'src'/(name+'.lua')).read_text(encoding='utf-8-sig')
        embedded = node.find("Properties/ProtectedString[@name='Source']").text
        assert embedded == original, f'XML source roundtrip mismatch: {name}'
    manifest['bytes'] = output.stat().st_size
    manifest['sha256'] = hashlib.sha256(output.read_bytes()).hexdigest()
    (ROOT/'build_manifest.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
    return manifest


def verify(output: Path) -> dict:
    """Reject a place saved from an older Studio buffer before running it."""
    root = ET.parse(output).getroot()
    expected = {name for name, _, _ in SOURCES}
    found = {}
    for node in root.iter('Item'):
        if node.attrib.get('class') not in ('Script', 'ModuleScript', 'LocalScript'):
            continue
        name = node.findtext("Properties/string[@name='Name']")
        if name in found:
            raise ValueError(f'Duplicate production script: {name}')
        found[name] = node.findtext("Properties/ProtectedString[@name='Source']") or ''
    if set(found) != expected:
        raise ValueError(f'Unexpected script inventory: {sorted(set(found) ^ expected)}')
    stale = [name for name, source in found.items()
             if source.replace('\r\n', '\n') != (ROOT/'src'/(name+'.lua')).read_text(encoding='utf-8-sig')]
    if stale:
        raise ValueError('STALE STUDIO SAVE: embedded scripts differ from src: ' + ', '.join(stale)
                         + '. Preserve that file, rebuild, and reopen the new file in Studio.')
    return {'bytes': output.stat().st_size, 'sha256': hashlib.sha256(output.read_bytes()).hexdigest(),
            'scripts': len(found)}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=ROOT/'HackTheCity_Codex.rbxlx')
    parser.add_argument('--skip-compile',action='store_true')
    parser.add_argument('--verify-only',action='store_true',help='Check that the current place embeds current src; do not write.')
    args = parser.parse_args()
    if args.verify_only:
        print(json.dumps(verify(args.output), indent=2))
        raise SystemExit(0)
    report = build(args.output,not args.skip_compile)
    for entry in report['sources']:
        print(f"OK {entry['file']}: {entry['lines']} lines -> {entry['parent']}/{entry['class']}")
    print(f"BUILT {args.output} ({report['bytes']:,} bytes; XML roundtrip exact)")
