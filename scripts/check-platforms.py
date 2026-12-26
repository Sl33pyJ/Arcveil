"""Catch platform drift in release numbers, themes and update intervals."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
def read(path):
    return (root / path).read_text()

def require(condition, message):
    if not condition:
        sys.exit(message)

version = re.search(r'CFBundleShortVersionString</key><string>([0-9.]+)', read('build.sh'))[1]
linux = read('linux/main.cpp')
require('VERSION = (' + version.replace('.', ', ') + ')' in read('linux/update.py'), 'Linux updater version differs')
for path in ['linux/main.cpp', 'Sources/Preferences.swift', 'Sources/Updates.swift']:
    require(version in read(path), f'Check version in {path}')
mac = read('Sources/Appearance.swift').split('var values:')[0]
themes = set(re.findall(r'\w+ = "([^"]+)"', mac))
other = set(re.findall(r'\{"([^"]+)","[a-f0-9 ]+"\}', read('linux/ui.h')))
require(themes == other and len(themes) >= 9, f'Theme mismatch {themes ^ other}')
for label in ['Manually', 'Daily', 'Weekly', 'Every two weeks', 'Monthly']:
    require(label in linux and label in read('Sources/Updates.swift'), f'Missing {label}')
for label in ['Reactive volume glow', 'Glow effects', 'Animations']:
    require(label in linux and label in (read('Sources/Help.swift') + read('Sources/Panel.swift')), f'Missing {label}')
print(f'Arcveil {version} · {len(themes)} themes and matching update controls')

import json
palettes=json.loads(read('Themes/monkeytype.json'))
require(len(palettes)==187 and len({p['name'] for p in palettes})==187,'Monkeytype collection mismatch')
require(all(re.fullmatch(r'#[0-9a-f]{6}',value) for p in palettes for key,value in p.items() if key!='name'),'Invalid native theme color')
require('Themes/monkeytype.json' in read('build.sh') and 'Themes/monkeytype.json' in read('linux/package.sh'),'Missing bundled theme pack')
print('187 shared Monkeytype palettes validated')

import hashlib
head=root/'Core/Data/kemar.head'
require(hashlib.sha256(head.read_bytes()).hexdigest()=='5ec16ad52405189ad9b803bb26bf96be3bdd2384c39ff9052598d245dcf9cd75','Head dataset differs')
for path in ['build.sh','linux/package.sh']:
    require('Core/Data/kemar.head' in read(path) and 'Core/NOTICE.txt' in read(path),'Missing spatial data or notices')
print('Shared headphone dataset and packaging validated')
