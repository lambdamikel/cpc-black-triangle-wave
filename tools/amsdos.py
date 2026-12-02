"""amsdos.py raw NAME.EXT out load exec -- add an AMSDOS header (binary file, hex addresses)"""
import sys
data = open(sys.argv[1], 'rb').read()
name, ext = sys.argv[2].upper().split('.')
h = bytearray(128)
h[1:9] = name.ljust(8).encode(); h[9:12] = ext.ljust(3).encode()
h[18] = 2
load, exe = int(sys.argv[4], 16), int(sys.argv[5], 16)
h[21:23] = load.to_bytes(2, 'little')
h[24:26] = len(data).to_bytes(2, 'little')
h[26:28] = exe.to_bytes(2, 'little')
h[64:67] = len(data).to_bytes(3, 'little')
h[67:69] = sum(h[:67]).to_bytes(2, 'little')
open(sys.argv[3], 'wb').write(bytes(h) + data)
print(f'  {sys.argv[2]}: {len(data)} bytes, load &{load:04X}')
