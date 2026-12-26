#!/usr/bin/env python3
"""Measure the auto-mode thresholds on the language pairs of languages.tsv.

Decision rule, as `decideAutoTarget` in Core/Auto.swift (word W typed on the layout
of language A, W' the same keys on the layout of language B):
    convert  iff  score(W, A) < autoGarbage
             and  gate < autoGarbage  and  alt > plausible  and  alt - gate > margin
where gate is W's best score among A and its script's common languages, alt is the
score of W' in B, and margin is the widest of `autoMargin` and the two scripts' rows
in `autoScriptMargins`.

Per pair, with held-out words weighted by their frequency:
    fixed  - words of one language typed on the other's layout that convert
    false  - words typed right that convert anyway
The keys are real: layouts.tsv is the macOS layouts as `layouts.swift` reads them
(plain, Shift, Option, dead keys). It compares scores only, so it is for choosing a
margin (--sweep); the numbers to trust come from calibrate.swift, which runs the
same words through the engine and also sees a word fixed into the wrong text.

Needs models/<code>.txt and holdout/<code>_test.txt: run `build-all.sh --holdout`.

Usage: calibrate.py [--sweep] [code ...]
    --sweep  also print every margin from the shared one to +1.0
    code     only the pairs with these languages
"""
import os, re, subprocess, sys, unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
COMMON = {"CYRILLIC": ["ru", "uk"], "LATIN": ["en"]}          # scriptCommonLanguages
ISO = {"LATIN": "Latn", "CYRILLIC": "Cyrl", "GREEK": "Grek", "HEBREW": "Hebr", "GEORGIAN": "Geor"}
FALSE_CAP = 0.001

# --- trigram scoring (mirrors Core/Trigram.swift) ---
def load_model(path):
    floor, table = None, {}
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        key, _, val = line.rpartition(" ")
        if key == "floor":
            floor = float(val)
        else:
            table[key] = float(val)
    return floor, table

def score(word, model):
    floor, table = model
    chars = "^^" + word.lower() + "$"
    return sum(table.get(chars[i-2:i+1], floor) for i in range(2, len(chars))) / (len(chars) - 2)

# --- layouts ---
class Layout:
    def __init__(self):
        self.single = {}    # (code, mods) -> char
        self.pairs = {}     # (dead code, dead mods, code, mods) -> char
        self.keys = {}      # char -> its keys: the lowest layer, then one key before a dead-key pair

    def add(self, code, mods, dead, ch):
        if dead:
            self.pairs[dead + (code, mods)] = ch
            keys, rank = [dead, (code, mods)], (dead[1] | mods, 1)
        else:
            self.single[(code, mods)] = ch
            keys, rank = [(code, mods)], (mods, 0)
        if ch not in self.keys or rank < self.keys[ch][0]:
            self.keys[ch] = (rank, keys)

    def strokes(self, word):
        """The keys that type `word`, None when a letter is not on the layout."""
        out = []
        for ch in word:
            if ch not in self.keys:
                return None
            out += self.keys[ch][1]
        return out

    def typed(self, strokes):
        """What these keys type here, None when one of them types nothing."""
        out, i = [], 0
        while i < len(strokes):
            pair = self.pairs.get(strokes[i] + strokes[i + 1]) if i + 1 < len(strokes) else None
            if pair:
                out.append(pair)
                i += 2
                continue
            if strokes[i] not in self.single:
                return None
            out.append(self.single[strokes[i]])
            i += 1
        return "".join(out)

def load_layouts(names):
    path = f"{HERE}/layouts.tsv"
    ids = ["com.apple.keylayout." + n for n in names]
    have = set(l.split("\t")[0] for l in open(path, encoding="utf-8")) if os.path.exists(path) else set()
    if not set(ids) <= have:
        with open(path, "w", encoding="utf-8") as f:
            subprocess.run(["swift", f"{HERE}/layouts.swift"] + ids, stdout=f, check=True)
    layouts = {}
    for line in open(path, encoding="utf-8"):
        lid, _, code, mods, dcode, dmods, ch = line.rstrip("\n").split("\t")
        dead = None if dcode == "-" else (int(dcode), int(dmods))
        layouts.setdefault(lid.rsplit(".", 1)[1], Layout()).add(int(code), int(mods), dead, ch)
    return layouts

# --- thresholds from the engine ---
def thresholds():
    src = open(f"{HERE}/../../Core/Auto.swift", encoding="utf-8").read()
    def value(name):
        return float(re.search(rf"let {name}:\s*Float = (-?[\d.]+)", src).group(1))
    row = re.search(r"let autoScriptMargins[^\n]*", src).group(0)
    table = {m.group(1): float(m.group(2)) for m in re.finditer(r'Script\("(\w{4})"\): ([\d.]+)', row)}
    return value("autoGarbage"), value("autoMargin"), value("autoPlausible"), value("autoPunctPlausible"), table

def words(path, mx=6000):
    out = []
    for line in open(path, encoding="utf-8"):
        w, n = line.split()
        if len(w) >= 3:
            out.append((w, float(n)))
        if len(out) >= mx:
            break
    return out

class Lang:
    def __init__(self, code, script, layout, models):
        self.code, self.script, self.layout = code, script, layout
        self.model = models(code)
        self.common = [models(c) for c in COMMON.get(script, [])]
        self.words = words(f"{HERE}/holdout/{code}_test.txt")

    def gate(self, w):
        return max([score(w, self.model)] + [score(w, m) for m in self.common])

    def alt(self, w):
        return max([score(w, self.model)] + [score(w, m) for m in self.common[:1]])

def cases(a, b):
    """(typed-side own score, gate, alt, pure, weight) for a's words typed on b's layout
    (wrong) and for a's words typed right, read as b's (right)."""
    wrong, right = [], []
    for w, n in a.words:
        keys = a.layout.strokes(w)
        junk = keys and b.layout.typed(keys)
        if not junk or junk == w:
            continue
        pure = all(unicodedata.category(c).startswith("L") for c in junk)
        wrong.append((score(junk, b.model), b.gate(junk), a.alt(w), pure, n))
        right.append((score(w, a.model), a.gate(w), b.alt(junk), True, n))
    return wrong, right

def rate(rows, g0, plaus, punct, m):
    total = sum(r[4] for r in rows)
    hit = sum(n for own, gate, alt, pure, n in rows
              if own < g0 and gate < g0 and alt > (plaus if pure else punct) and alt - gate > m)
    return hit / max(1.0, total)

def main():
    args = [a for a in sys.argv[1:] if a != "--sweep"]
    sweep = "--sweep" in sys.argv
    rows = [l.rstrip("\n").split("\t") for l in open(f"{HERE}/languages.tsv", encoding="utf-8")
            if l.strip() and not l.startswith("#")]
    layouts = load_layouts([r[3] for r in rows])
    cache = {}
    def models(code):
        if code not in cache:
            own = f"{HERE}/models/{code}.txt"
            cache[code] = load_model(own if os.path.exists(own) else f"{HERE}/../../Resources/trigram/{code}.txt")
        return cache[code]
    langs = {r[0]: Lang(r[0], r[2], layouts[r[3]], models) for r in rows}
    g0, m0, plaus, punct, table = thresholds()

    print(f"garbage {g0}, margin {m0}; per script: {table or 'none'}")
    print("pair      fixed a>b  fixed b>a   false a   false b")
    for code, a in langs.items():
        for other in ("en", "ru"):
            b = langs[other]
            if code == other or a.script == b.script or (args and not {code, other} & set(args)):
                continue
            if code == "en" and other == "ru":
                continue   # listed as ru-en
            rowsets = cases(a, b) + cases(b, a)   # a wrong, a right, b wrong, b right
            def line(m):
                fa, ra, fb, rb = (rate(r, g0, plaus, punct, m) for r in rowsets)
                return f"{fa:9.1%} {fb:10.1%} {ra:9.2%} {rb:9.2%}   @ {m:.1f}", max(ra, rb)
            m = max([m0] + [table.get(ISO[x.script], 0) for x in (a, b)])
            text, worst = line(m)
            print(f"{code}-{other:<6}{text}{'   OVER' if worst > FALSE_CAP else ''}")
            if sweep:
                for i in range(6):
                    print(f"         {line(m0 + 0.2 * i)[0]}")

if __name__ == "__main__":
    main()
