"""Run under tests/session.sh in an isolated audio and D-Bus session."""
import sys,subprocess as sp,time,json,os
if '--mock' in sys.argv:
 import dbus,dbus.service,dbus.mainloop.glib
 from gi.repository import GLib
 dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
 class Player(dbus.service.Object):
  def __init__(self,name):
   self.name=name;self.playing=True
   self.busname=dbus.service.BusName('org.mpris.MediaPlayer2.'+name,bus=dbus.SessionBus(private=True))
   super().__init__(self.busname,'/org/mpris/MediaPlayer2')
  @dbus.service.method('org.freedesktop.DBus.Properties',in_signature='s',out_signature='a{sv}')
  def GetAll(self,iface):
   if iface=='org.mpris.MediaPlayer2':return {'Identity':self.name,'DesktopEntry':self.name.lower()}
   return {'PlaybackStatus':'Playing' if self.playing else 'Paused','CanPlay':True,'CanPause':True,'CanGoNext':True,'CanGoPrevious':True,'CanControl':True,
    'Metadata':dbus.Dictionary({'xesam:title':'Evening Signals' if self.name=='TestOne' else 'Daybreak','xesam:artist':dbus.Array(['Arcveil demo'],signature='s')},signature='sv')}
  @dbus.service.method('org.mpris.MediaPlayer2.Player')
  def Pause(self):self.playing=False
  @dbus.service.method('org.mpris.MediaPlayer2.Player')
  def Play(self):self.playing=True
  @dbus.service.method('org.mpris.MediaPlayer2.Player')
  def Next(self):pass
  @dbus.service.method('org.mpris.MediaPlayer2.Player')
  def Previous(self):pass
 players=[Player('TestOne'),Player('TestTwo')]
 GLib.MainLoop().run()
 sys.exit()
def ctl(*args):return sp.check_output(['pactl',*map(str,args)],text=True).strip()
def ls(kind):return json.loads(ctl('-f','json','list',kind))
def gain(o):return next(iter(o['volume'].values()))['value']
def read():return json.loads(sp.check_output(['./utility-test'],text=True))
assert ctl('get-default-sink')=='TestOutput'
mock=sp.Popen(['/usr/bin/python3',__file__,'--mock'])
recorders=[];module=None
try:
 time.sleep(.5)
 p=read()['players'];assert len(p)==2 and all(x['playing'] for x in p),p
 sp.run(['./utility-test','org.mpris.MediaPlayer2.TestOne','Pause'],check=True)
 p={x['id']:x for x in read()['players']}
 assert not p['org.mpris.MediaPlayer2.TestOne']['playing'] and p['org.mpris.MediaPlayer2.TestTwo']['playing']
 sp.run(['./utility-test','org.mpris.MediaPlayer2.TestOne','Play'],check=True)
 try:module=sp.check_output(['pactl','load-module','module-null-source','source_name=TestMic'],text=True,stderr=sp.DEVNULL).strip()
 except sp.CalledProcessError:
  module=ctl('load-module','module-remap-source','master=TestOutput.monitor','source_name=TestMic')
 for name in ['RecordOne','RecordTwo']:
  recorders.append(sp.Popen(['pacat','--record','--device=TestMic','--client-name='+name],stdout=sp.DEVNULL))
 time.sleep(.5)
 streams=[o for o in ls('source-outputs') if o['properties'].get('application.name') in ['RecordOne','RecordTwo']];assert len(streams)==2,streams
 a,b=streams;before=gain(b)
 ctl('set-source-output-volume',a['index'],'31%')
 ctl('set-source-output-mute',a['index'],'1')
 after={o['index']:o for o in ls('source-outputs')}
 assert abs(gain(after[a['index']])/65536-.31)<.001 and after[a['index']]['mute']
 assert gain(after[b['index']])==before and not after[b['index']]['mute']
 utilities=read();assert len(utilities['microphones'])>=1 and len(utilities['recordings'])>=2
 assert all(not x['name'].endswith('.monitor') for x in utilities['microphones'])
 print('PASS two independent recording levels and mutes, monitor exclusion, two targeted media players')
 if '--ui' in sys.argv:
  sp.run(['./utility-test','--ui','--with-media'],check=True,timeout=120)
finally:
 for p in recorders:p.terminate();p.wait()
 if module:ctl('unload-module',module)
 mock.terminate();mock.wait()
