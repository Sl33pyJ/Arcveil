"""Generate labeled 7.1 test noise. No third-party audio or music."""
import pathlib, random, struct, sys, time
rate=48000
rng=random.Random(18)
cycle=bytearray()
for channel in range(8):
    for frame in range(int(.9*rate)):
        value=int((rng.random()-.5)*1400) if frame<int(.6*rate) else 0
        cycle.extend(struct.pack('<8h',*(value if k==channel else 0 for k in range(8))))
data=bytes(cycle)*10
fmt=struct.pack('<HHIIHHHHI',0xfffe,8,rate,rate*16,16,16,22,16,0x63f)+bytes.fromhex('0100000000001000800000aa00389b71')
body=b'WAVEfmt '+struct.pack('<I',len(fmt))+fmt+b'data'+struct.pack('<I',len(data))+data
path=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else 'build/discrete71-'+str(time.time_ns())+'.wav')
with path.open('xb') as f:f.write(b'RIFF'+struct.pack('<I',len(body))+body)
print(path.resolve())
