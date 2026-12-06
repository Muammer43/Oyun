#!/usr/bin/env python3
"""Applies a balance preset to the wood workshop JSON (used during tuning).
usage: python3 tools/tune.py growth base_mult unlock_csv auto_frac"""
import json, sys
p = 'config/factories/wood_workshop.json'
d = json.load(open(p))
growth = float(sys.argv[1])
bases = dict(zip(['log_supply','saw','planer','cnc','assembly','paint','packer','dock'], map(float, sys.argv[2].split(','))))
unlocks = dict(zip(['planer','cnc','assembly','paint','packer'], map(float, sys.argv[3].split(','))))
auto_frac = float(sys.argv[4])
for st in d['stations']:
    st['upgrade_growth'] = growth
    st['upgrade_base'] = bases[st['id']]
    if st['id'] in unlocks:
        st['unlock_cost'] = unlocks[st['id']]
        st['automation_cost'] = round(unlocks[st['id']] * auto_frac)
json.dump(d, open(p, 'w'), indent=1)
