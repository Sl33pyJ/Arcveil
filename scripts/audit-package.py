"""Read-only package hygiene checks; not a substitute for signing or runtime tests."""
import hashlib,re,sys,tarfile,zipfile
from pathlib import Path,PurePosixPath

def inspect(name,data):
    p=PurePosixPath(name)
    if p.is_absolute() or '..' in p.parts:raise ValueError(f'Unsafe archive path: {name}')
    if any(v in p.parts for v in ['.git','.DS_Store','PrivateBuild']):raise ValueError(f'Unintended file: {name}')
    if p.suffix.lower() in ['.log','.db','.sqlite','.sqlite3']:raise ValueError(f'Runtime data in package: {name}')
    for value in [b'/Users/toasty/',b'/Volumes/Sl33py_Drive/',b'DesignLab',b'designLab']:
        if value in data:raise ValueError(f'Private build marker in {name}')
    if re.search(rb'(?:gh[pousr]_|sk-proj-)[A-Za-z0-9_-]{20,}',data):raise ValueError(f'Credential-like content in {name}')

for arg in sys.argv[1:]:
    path=Path(arg);names=[]
    if path.suffix=='.zip':
        with zipfile.ZipFile(path) as a:
            for i in a.infolist():
                names.append(i.filename)
                if not i.is_dir():inspect(i.filename,a.read(i))
    else:
        with tarfile.open(path,'r:*') as a:
            for i in a.getmembers():
                names.append(i.name)
                if i.isfile():inspect(i.name,a.extractfile(i).read())
    for required in ['kemar.head','LICENSE','NOTICE']:
        if not any(n.endswith('/'+required) for n in names):raise ValueError(f'Missing {required}: {path.name}')
    print('PASS',path.name,len(names),'entries',hashlib.sha256(path.read_bytes()).hexdigest())
