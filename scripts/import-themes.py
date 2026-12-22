"""Regenerate the native RGB palette pack from the vendored Monkeytype source."""
from pathlib import Path
import json,re,sys

root=Path(__file__).resolve().parents[1]
source=(root/'Themes/upstream-themes.ts').read_text()
body=source.split('export const themes: Record<ThemeName, Theme> = {')[1].split('export type ThemeWithName')[0]
rows=[]
def rgb(hex_color,background):
    code=hex_color[1:]
    if len(code) in [3,4]:code=''.join(c*2 for c in code)
    assert len(code) in [6,8]
    if len(code)==8:
        alpha=int(code[6:],16)/255
        return '#'+''.join(f'{round(int(code[i:i+2],16)*alpha+int(background[i:i+2],16)*(1-alpha)):02x}' for i in [0,2,4])
    return '#'+code.lower()
for match in re.finditer(r'(?:^|\n)  (?:"([^"]+)"|(\w+)): \{(.*?)\n  \}',body,re.S):
    fields=dict(re.findall(r'(\w+): "(#[0-9a-fA-F]+)"',match[3]))
    if not fields:continue
    background=rgb(fields['bg'],'000000')[1:]
    rows.append(dict(name=match[1] or match[2],**{k:rgb(v,background) for k,v in fields.items()}))
assert len(rows)==187 and len({r['name'] for r in rows})==187
text=json.dumps(sorted(rows,key=lambda x:x['name']),indent=2)+'\n'
path=root/'Themes/monkeytype.json'
if '--check' in sys.argv:assert path.read_text()==text
else:path.write_text(text)
print('Verified 187 Monkeytype palettes' if '--check' in sys.argv else 'Imported 187 Monkeytype palettes')
