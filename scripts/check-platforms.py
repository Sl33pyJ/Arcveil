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

# The portable library uses the renderer's exact parameter bounds on both platforms.
for bound in ['low','high']:
    core=re.search(rf'{bound}\[29\]=\{{([^}}]+)\}}',read('Core/Spatial.c'))[1]
    swift=re.search(rf'{bound}:\[Float\]=\[([^\]]+)\]',read('Sources/Tunings.swift'))[1]
    qt=re.search(rf'{bound}\[29\]=\{{([^}}]+)\}}',read('linux/tunings.h'))[1]
    values=lambda text:[float(v) for v in text.split(',')]
    require(values(core)==values(swift)==values(qt),'Portable tuning limits differ from renderer')
for label in ['Bypass spatial processing','Saved tunings','Reconnect audio']:
    require(label in read('linux/main.cpp') and label in (read('Sources/Tunings.swift')+read('Sources/AudioStatus.swift')+read('Sources/Preferences.swift')),f'Missing public control {label}')
print('Portable tuning bounds and recovery controls match both platforms')

native_names={name.lower().replace('_',' ') for name in themes}
unique=[];signatures=set();names=set(native_names)
for theme in palettes:
    name=theme['name'].lower().replace('_',' ')
    signature=tuple(theme[k].lower() for k in ['bg','main','caret','sub','text','error'])
    if name not in names and signature not in signatures:
        names.add(name);signatures.add(signature);unique.append(theme)
light=sum(sum(int(t['bg'][i:i+2],16)*w for i,w in [(1,.2126),(3,.7152),(5,.0722)])>140 for t in unique)
require(len(unique)+len(themes)==194 and light==63,'Deduplicated theme groups changed; update UI tests and docs')
print('194 distinct public themes: 131 dark, 63 light')
