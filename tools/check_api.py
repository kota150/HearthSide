"""Checks every game function, event, template, sound and method the addon names against the client's own interface code:
    python3 tools/check_api.py PATH/TO/wow-ui-source/Interface/AddOns
Use the branch that matches the client (https://github.com/Gethe/wow-ui-source, `forever`)."""
import glob, os, re, subprocess, sys
SRC, ROOT = sys.argv[1], os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
files = [l.strip() for l in open(os.path.join(ROOT, 'HearthSide.toc')) if l.strip().endswith('.lua')]
read = lambda p: open(p, encoding='utf-8', errors='replace').read()
lua = '\n'.join(read(p) for p in glob.glob(SRC + '/**/*.lua', recursive=True))
xml = '\n'.join(read(p) for p in glob.glob(SRC + '/**/*.xml', recursive=True))
docs = '\n'.join(read(p) for p in glob.glob(SRC + '/Blizzard_APIDocumentationGenerated/*.lua'))
words = set(re.findall(r'\w+', lua)) | set(re.findall(r'\w+', xml))
methods = set(re.findall(r'Name = "(\w+)"', docs)) | set(re.findall(r'[:.](\w+)\s*\(', lua)) | set(re.findall(r'function \w+[:.](\w+)', lua))
events = set(re.findall(r'LiteralName = "(\w+)"', docs))
LUA = set('_G assert error ipairs loadstring math next pairs pcall rawget rawset select setmetatable string table tonumber tostring type unpack'.split())
ours = '\n'.join(read(os.path.join(ROOT, f)) for f in files if f not in ('RecipeData.lua', 'StandIns.lua'))
code = re.sub(r'--[^\n]*', '', ours)
own = set(re.findall(r'function\s+[\w.]*?[.:](\w+)', code)) | set(re.findall(r'\b\w+\.(\w+)\s*=\s*function', code))
bad = []
# Made by the client's string table, by other addons, or by a library that brings its own.
KNOWN = {'ITEM_BIND_QUEST', 'ITEM_CONJURED', 'ITEM_MIN_SKILL', 'ITEM_SOULBOUND', 'GetMinimapShape', 'LibStub', 'NewDataObject'}
for m in sorted(set(re.findall(r':(\w+)\(', code))):
    if m not in methods | KNOWN and m not in own and m not in dir(str) and m not in ('match', 'gmatch', 'gsub', 'sub', 'lower', 'find'): bad.append('method ' + m)
for e in sorted(set(re.findall(r'NS\.On\("(\w+)"', code))):
    if e not in events and e != 'x': bad.append('event ' + e)
for t in sorted(set(re.findall(r'CreateFrame\("\w+", [^,\n]+, [^,\n()]+, "(\w+)"', code))):
    if 'name="%s"' % t not in xml: bad.append('template ' + t)
for f in sorted(set(re.findall(r'"((?:Game|Number)Font\w+)"', code))):
    if 'name="%s"' % f not in xml: bad.append('font ' + f)
for s in sorted(set(re.findall(r'NS\.Sound\([^)]*?"(\w+)"', code)) | set(re.findall(r'"((?:IG|UI)_[A-Z_]+)"', code))):
    if not re.search(r'\b%s = \d+' % s, lua): bad.append('sound ' + s)
glob_names = set()
for f in files:
    out = subprocess.run(['luajit', '-bl', os.path.join(ROOT, f)], capture_output=True, text=True).stdout
    glob_names |= set(re.findall(r'GGET\s.*?; "(\w+)"', out))
for g in sorted(glob_names - LUA):
    if g not in words and not g.startswith('HearthSide') and g not in KNOWN: bad.append('global ' + g)
for t, f in sorted(set(re.findall(r'\b(C_\w+)\.(\w+)', code))):
    if not re.search(r'%s\.%s\b' % (t, f), lua) and not re.search(r'Namespace = "%s"' % t, docs): bad.append('api %s.%s' % (t, f))
    elif f not in methods: bad.append('api %s.%s' % (t, f))
print('\n'.join(bad) or 'every name exists in the client (%d globals, %d events)' % (len(glob_names), len(set(re.findall(r'NS\.On\("(\w+)"', code)))))
sys.exit(bool(bad))
