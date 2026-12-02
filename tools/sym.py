"""sym.py: load build/spire.sym (rasm format 'bank:addr NAME') -> dict name.lower() -> addr"""
def load(path='build/spire.sym'):
    s = {}
    for line in open(path):
        p = line.split()
        if len(p) >= 2 and ':' in p[0]:
            s[p[1].lower()] = int(p[0].split(':')[1], 16)
    return s
