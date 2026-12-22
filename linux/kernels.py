"""Convert the same MIT KEMAR measurements used by macOS to 48 kHz."""
import math, re, pathlib
source = (pathlib.Path(__file__).parent.parent/'Sources/EarData.swift').read_text()
print('#pragma once\nstatic constexpr float ir[3][2][140]={')
step=44100/48000
for name in ['a110','a145','a30']:
    data=list(map(int,re.search(name+r': \[Int16\] = \[([^\]]+)\]',source)[1].split(',')))
    assert len(data)==256
    print('{')
    for ear in [1,0]:
        out=[]
        for i in range(140):
            v=0
            for j in range(128):
                x=i*step-j
                if abs(x)>=16: continue
                p=math.pi*x
                sinc=math.sin(p)/p if abs(p)>1e-8 else 1
                v+=data[2*j+ear]*sinc*step*(.5+.5*math.cos(p/16))/32768
            out.append(str(v))
        print('{'+','.join(reversed(out))+'},')
    print('},')
print('};')
