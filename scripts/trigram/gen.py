#!/usr/bin/env python3
"""Build a character-trigram model from a frequency word list.

Input: a "word<space>count" list (Hermit Dave FrequencyWords format) or a
"count<space>word" one (OPUS freq files).
Output: the text model consumed by Core/Trigram.swift —
    floor <logprob>
    <trigram> <logprob>     # conditional log P(c3 | c1 c2)

Words are lowercased and filtered to alphabetic characters; each is padded
"^^" + word + "$" so word-initial/final patterns count. Trigram counts are
weighted by the word's corpus frequency. Add-k smoothing; unseen trigrams get
`floor` (clearly below any observed value) so wrong-layout junk scores low.

With --holdout FILE the test words of calibrate.py are written there ("word count"):
the 2000 most frequent, which stay in the model as they do in the shipped one, and
every tenth of the rest, left out of the model (one frequent word held out would
weigh more than the whole tail). A summary goes to stderr: the share of the
list's tokens kept and the most frequent words, to catch a corpus in the wrong
language or encoding.

Usage: gen.py <freq_list.txt> [--min-count N] [--k 0.1] [--script GEORGIAN] [--map şșţț] [--holdout FILE] > model.txt
"""
import sys, math, argparse, unicodedata
from collections import defaultdict

HELD_FROM = 2000

def is_alpha(ch):
    return unicodedata.category(ch).startswith("L")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("freq")
    ap.add_argument("--min-count", type=int, default=2)
    ap.add_argument("--k", type=float, default=0.1)
    ap.add_argument("--top", type=int, default=200_000)
    ap.add_argument("--script", help="keep a word only when it is all in this script (Unicode name prefix: GEORGIAN, "
                    "GREEK ...) or all Latin")
    ap.add_argument("--map", default="", help="letter pairs, wrong then right: \"şșţț\" turns ş into ș and ţ into ț")
    ap.add_argument("--holdout", help="write calibrate.py's test words here; the rare ones are left out of the model")
    a = ap.parse_args()
    held = open(a.holdout, "w", encoding="utf-8") if a.holdout else None
    total = kept = 0.0
    first = []
    count_first = None
    fix = str.maketrans(a.map[0::2], a.map[1::2])

    ctx = defaultdict(float)          # count(c1 c2)
    tri = defaultdict(float)          # count(c1 c2 c3)
    seen_third = set()                # distinct 3rd chars (smoothing vocab)

    n = 0
    for line in open(a.freq, encoding="utf-8", errors="ignore"):
        parts = line.split()
        if len(parts) < 2:
            continue
        if count_first is None:   # one format per file: a number can be a word too
            count_first = parts[0].isdigit() and not parts[-1].isdigit()
        word, cnt = (parts[-1], parts[0]) if count_first else (parts[0], parts[-1])
        try:
            cnt = float(cnt)
        except ValueError:
            continue
        total += cnt
        if cnt < a.min_count:
            continue
        w = word.lower().translate(fix)
        if not w or any(not is_alpha(c) for c in w):
            continue
        if a.script and not any(all(unicodedata.name(c, "").startswith(s) for c in w) for s in (a.script, "LATIN")):
            continue
        n += 1
        if n > a.top:
            break
        kept += cnt
        if len(first) < 12:
            first.append(w)
        if held and (n <= HELD_FROM or n % 10 == 0):
            held.write(f"{w} {cnt:.0f}\n")
            if n > HELD_FROM:
                continue
        padded = "^^" + w + "$"
        for i in range(2, len(padded)):
            c1, c2, c3 = padded[i-2], padded[i-1], padded[i]
            ctx[c1+c2] += cnt
            tri[c1+c2+c3] += cnt
            seen_third.add(c3)

    V = max(1, len(seen_third))
    k = a.k
    out = {}
    lo = math.inf
    for t, c in tri.items():
        p = (c + k) / (ctx[t[:2]] + k * V)
        lp = math.log(p)
        out[t] = lp
        lo = min(lo, lp)
    floor = lo - 3.0   # unseen trigram: clearly below any observed value

    w = sys.stdout.write
    w(f"# trigram model: {n} words, {len(out)} trigrams, V(3rd)={V}\n")
    w(f"floor {floor:.4f}\n")
    for t in sorted(out):
        w(f"{t} {out[t]:.4f}\n")
    sys.stderr.write(f"{kept / max(1.0, total):.0%} of tokens kept, {n} words: {' '.join(first)}\n")

if __name__ == "__main__":
    main()
