"""Run only on the disposable server created by session.sh."""
import subprocess as sp, json, time, sys, struct, os, math
def pact(*args):
    return sp.check_output(['pactl',*args],text=True).strip()
assert 'TestOutput' == pact('get-default-sink')
def ls(kind):
    return json.loads(pact('-f','json','list',kind))
def source(name):
    p=sp.Popen(['pacat','--playback','--client-name='+name,'--format=float32le','--rate=48000','--channels=2','--latency-msec=30'],stdin=sp.PIPE)
    return p
import threading
def play(p,hz):
    buf=b''.join(struct.pack('ff',.15*math.sin(2*math.pi*hz*i/48000),0) for i in range(4800))
    try:
        while True: p.stdin.write(buf)
    except BrokenPipeError: pass
players=[source('First'),source('Second')]
try:
    for p,hz in zip(players,[440,880]):
        threading.Thread(target=play,args=(p,hz),daemon=True).start()
    time.sleep(1)
    sp.run(sys.argv[1:] or ['./route-test'],check=True,timeout=45)
finally:
    for p in players: p.terminate(); p.wait()
