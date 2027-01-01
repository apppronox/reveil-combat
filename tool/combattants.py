"""Dessine les combattants génériques de l'app (créations originales) dans assets/fighters.json.

Couleurs : l = lumière, m = milieu, d = sombre, h = reflet ; l'app choisit le rouge ou le bleu.
Les chemins sont en coordonnées absolues, séparés par des espaces : M L Q C Z.
Repère : 400 de large, centre en x = 200, tête vers y = 50, le bas du torse dépasse du cadre.
"""
import json, re

def norm(d):
    tok = re.findall(r'[MLHVCQZqv]|-?\d*\.?\d+', d)
    out, i, x, y, cmd = [], 0, 0.0, 0.0, None
    def num():
        nonlocal i
        i += 1
        return float(tok[i - 1])
    while i < len(tok):
        if tok[i].isalpha(): cmd = tok[i]; i += 1
        if cmd == 'Z': out.append(['Z']); continue
        if cmd == 'H': x = num(); out.append(['L', x, y]); continue
        if cmd == 'V': y = num(); out.append(['L', x, y]); continue
        n = {'M': 2, 'L': 2, 'Q': 4, 'q': 4, 'C': 6}[cmd]
        p = [num() for _ in range(n)]
        if cmd == 'q': p = [v + (x if k % 2 == 0 else y) for k, v in enumerate(p)]
        x, y = p[-2:]
        out.append([cmd.upper(), *p])
        if cmd == 'M': cmd = 'L'
    return ' '.join(' '.join(c if isinstance(c, str) else f'{c:.1f}'.rstrip('0').rstrip('.') for c in s) for s in out)

def P(d, c): return [norm(d), c]

def body(b):
    X = lambda x: round(200 + (x - 200) * b, 1)
    torso = [
        P(f'M{X(150)} 236 C{X(110)} 250 {X(62)} 262 {X(46)} 318 L{X(66)} 420 L{X(84)} 680 H{X(316)} L{X(334)} 420 L{X(354)} 318 C{X(338)} 262 {X(290)} 250 {X(250)} 236 Z', 'm'),
        P(f'M{X(150)} 236 C{X(110)} 250 {X(62)} 262 {X(46)} 318 L{X(66)} 420 L{X(84)} 680 H200 V250 Z', 'l'),
        P(f'M200 352 C{X(170)} 372 {X(120)} 368 {X(98)} 340 L{X(96)} 358 C{X(122)} 390 {X(172)} 392 200 372 Z', 'm'),
        P(f'M200 352 C{X(230)} 372 {X(280)} 368 {X(302)} 340 L{X(304)} 358 C{X(278)} 390 {X(228)} 392 200 372 Z', 'd'),
        P('M196 372 H204 V680 H196 Z', 'd'),
    ] + [P(f'M{X(150)} {y} Q200 {y+14} 200 {y+8} V{y+14} Q{X(170)} {y+18} {X(150)} {y} Z', 'm') for y in (425, 470)]
    top = [
        P(f'M{X(136)} 250 L{X(156)} 244 Q{X(160)} 300 200 304 V400 H{X(72)} L{X(66)} 372 Q{X(128)} 330 {X(136)} 250 Z', 'd'),
        P(f'M{X(264)} 250 L{X(244)} 244 Q{X(240)} 300 200 304 V400 H{X(328)} L{X(334)} 372 Q{X(272)} 330 {X(264)} 250 Z', 'd'),
        P(f'M{X(72)} 388 H{X(328)} V400 H{X(72)} Z', 'l'),
    ]
    neck = [
        P(f'M160 190 L{X(140)} 246 Q200 290 {X(260)} 246 L240 190 Z', 'm'),
        P(f'M160 190 L{X(140)} 246 Q175 272 200 270 L186 190 Z', 'l'),
    ]
    return {'torso': torso, 'top': top, 'neck': neck, 'shift': round(82 * b - 82, 1) * -1}

FACE = [
    P('M148 128 C146 84 166 58 200 58 C234 58 254 84 252 128 L248 168 L228 206 Q200 222 172 206 L152 168 Z', 'l'),
    P('M200 58 C234 58 254 84 252 128 L248 168 L228 206 Q214 214 200 214 L208 168 L204 130 Z', 'm'),
    P('M148 128 q-12 -4 -10 14 q2 20 14 22 Z', 'l'), P('M252 128 q12 -4 10 14 q-2 20 -14 22 Z', 'm'),
    P('M158 124 L194 132 L194 142 L164 138 Z', 'd'), P('M242 124 L206 132 L206 142 L236 138 Z', 'd'),
    P('M198 138 L190 168 L204 172 L206 140 Z', 'h'),
]
MOUTH = [P('M182 188 Q200 182 220 188 L214 194 Q200 190 186 194 Z', 'd')]
BEARD = [P('M150 156 L164 176 Q182 176 200 178 Q218 176 236 176 L250 156 L246 180 L228 214 Q200 232 172 214 L154 180 Z', 'd')]
SHORT = [P('M146 124 C140 74 166 46 202 46 C240 46 260 76 254 124 L246 106 Q238 86 200 88 Q162 86 154 106 Z', 'd')]
MOHAWK = [P('M176 88 C172 58 184 38 204 36 C224 40 230 58 224 88 Q200 80 176 88 Z', 'd')]
CURLY = [P('M144 124 q-12 -14 0 -26 q-8 -20 12 -28 q2 -20 24 -18 q14 -14 30 -2 q20 -8 28 12 q20 4 16 26 q12 14 0 36 L246 106 Q228 88 200 92 Q170 88 154 106 Z', 'd')]
SHINE = [P('M162 98 Q172 76 194 72 L192 92 Q176 92 162 108 Z', 'h')]
LONG = [P('M146 126 C140 74 166 46 202 46 C240 46 260 76 254 126 L246 104 Q226 78 200 76 Q174 78 154 104 Z', 'd')]
def blob(cx, cy, r, s): return P(f'M{cx-r} {cy} Q{cx-r} {cy-s} {cx} {cy-s} Q{cx+r} {cy-s} {cx+r} {cy} Q{cx+r} {cy+s} {cx} {cy+s} Q{cx-r} {cy+s} {cx-r} {cy} Z', 'd')
BRAID = [P('M240 90 L264 130 L250 160 Z', 'd')] + [blob(262 + i * 3, 140 + i * 24, 14, 16) for i in range(6)]
BUN = [blob(206, 42, 24, 22)]

heads = {
    'short-beard': FACE + BEARD + SHORT, 'short': FACE + MOUTH + SHORT,
    'curly': FACE + MOUTH + CURLY, 'curly-beard': FACE + BEARD + CURLY,
    'bald-beard': FACE + SHINE + BEARD, 'bald': FACE + SHINE + MOUTH, 'mohawk': FACE + MOUTH + MOHAWK,
    'w-braid': BRAID + FACE + MOUTH + LONG, 'w-bun': BUN + FACE + MOUTH + LONG,
}

def arm(l, s, g, thumb):
    bars = [P(f'M{x} 198 H{x+3} V{y} H{x} Z', g) for x, y in ((105, 217), (122, 214), (139, 216))]
    return [
        P('M52 300 C40 350 46 396 78 420 C104 424 122 404 128 380 L112 310 Z', s),
        P('M70 420 C52 396 66 330 92 268 L146 276 C150 330 132 398 112 424 Q88 434 70 420 Z', l),
        P('M112 424 C132 398 150 330 146 276 L126 273 C126 330 112 390 92 428 Z', s),
        P('M84 284 L88 262 L150 268 L148 292 Z', 'h'),
        P('M82 262 C74 226 82 200 104 194 L140 196 C160 200 166 220 160 244 L152 270 Z', g),
        P('M88 214 C90 200 100 196 112 196 L140 198 C154 202 158 212 156 224 Q122 210 88 226 Z', l),
        *bars,
        P('M150 226 Q166 226 164 242 Q160 258 140 256 L128 246 Q134 232 150 226 Z', thumb),
    ]

json.dump({
    'bodies': {'light': body(.9), 'medium': body(1), 'heavy': body(1.12)},
    'heads': heads,
    'leftArm': arm('l', 'm', 'd', 'l'),   # dessiné tel quel, décalé de (shift, 10)
    'rightArm': arm('m', 'd', 'd', 'm'),  # dessiné en miroir, décalé de (shift, 34)
}, open('assets/fighters.json', 'w'), separators=(',', ':'))
