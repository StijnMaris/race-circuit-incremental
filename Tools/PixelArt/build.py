import sys,importlib,inspect
from multiprocessing import Pool
MODULES=['parts_wheels','parts_drive','parts_body']

def drawings():
    for module in MODULES:
        for name,f in inspect.getmembers(importlib.import_module(module),inspect.isfunction):
            if f.__module__==module and not inspect.signature(f).parameters: yield module,name

def draw(job):
    module,name,out=job
    getattr(importlib.import_module(module),name)().render().resize((96,96),0).save(f'{out}/{name}.png')
    return name

if __name__=='__main__':
    out=sys.argv[1]; only=set(sys.argv[2:])
    jobs=[(m,n,out) for m,n in drawings() if not only or n in only]
    with Pool(4) as pool: print(len(pool.map(draw,jobs)),'icons')
