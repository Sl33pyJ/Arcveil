"""Run only on the disposable server created by session.sh."""
import subprocess as sp, json, time, sys, struct, os, math
def pact(*args):
    return sp.check_output(['pactl',*args],text=True).strip()
assert 'TestOutput' == pact('get-default-sink')
def ls(kind):
    return json.loads(pact('-f','json','list',kind))
def source(name,channels=2):
    mapping=['--channel-map=front-left,front-right,front-center,lfe,rear-left,rear-right,side-left,side-right'] if channels==8 else []
    p=sp.Popen(['pacat','--playback','--client-name='+name,'--format=float32le','--rate=48000','--channels='+str(channels),'--latency-msec=30']+mapping,stdin=sp.PIPE)
    return p
import threading
def play(p,hz,channels):
    buf=b''.join(struct.pack('<'+'f'*channels,*[.15*math.sin(2*math.pi*hz*i/48000) if c==(4 if channels==8 else 0) else 0 for c in range(channels)]) for i in range(4800))
    try:
        while True: p.stdin.write(buf)
    except BrokenPipeError: pass
channels=[2,8 if '--eight' in sys.argv else 2]
players=[source('Browser',channels[0]),source('Music',channels[1])]
try:
    for p,hz,n in zip(players,[440,880],channels):
        threading.Thread(target=play,args=(p,hz,n),daemon=True).start()
    time.sleep(1)
    sp.run(sys.argv[1:] or ['./route-test'],check=True,timeout=150 if "--ui" in sys.argv else 45)
finally:
    for p in players: p.terminate(); p.wait()
