"""Makes the game's sounds from scratch (same recipe as the web version). python3 tool/sounds.py"""
import math, os, random, struct, wave
RATE = 44100; random.seed(4); OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx'); os.makedirs(OUT, exist_ok=True)

def tone(b, f, to, d, v, at=0, tri=False):
    ph = 0; n0 = int(at*RATE)
    for i in range(int(d*RATE)):
        k = i/(d*RATE); ph += f*(to/f)**k/RATE
        s = math.sin(2*math.pi*ph) if not tri else 4*abs(ph % 1-.5)-1
        b[n0+i] += s*v*(.001/v)**k*min(1, i/60)

def hiss(b, d, f, v):
    n = int(d*RATE); lo = bp = 0; g = 2*math.sin(math.pi*f/RATE)
    for i in range(n):
        x = (random.random()*2-1)*(1-i/n)**2; lo += g*bp; bp += g*(x-lo-bp); b[i] += bp*v

def save(name, d, make):
    b = [0.0]*int((d+.02)*RATE); make(b); pk = max(map(abs, b)); k = min(1, .89/pk) if name != 'crunch' else .8/pk
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(b''.join(struct.pack('<h', int(x*k*32767)) for x in b))

def plop(k):
    def f(b): tone(b, 300*k, 120*k, .16, .55); tone(b, 150*k, 520*k, .09, .3, .07); hiss(b, .12, 900, .5)
    return f
for i in range(13): save(f'plop{i}', .18, plop(1.06**i))
def gold(b): plop(1.3)(b); [tone(b, f, f, .35, .25, j*.07, True) for j, f in enumerate((1046, 1318, 1568))]
save('gold', .52, gold)
def crunch(b): hiss(b, .16, 2400, 1.4); hiss(b, .09, 700, 1.2)
save('crunch', .17, crunch)
def coin(b): tone(b, 1318, 1318, .1, .3, 0, True); tone(b, 1760, 1760, .3, .3, .07, True)
save('coin', .4, coin)
