"""Status of the FORD documentation of GOTM's Fortran code.

    python tools/doc_status.py [ROOT] [--check]

Writes a FORD page (Markdown) to standard output with
- a table of the files that need work,
- modules, procedures and dummy arguments without a `!!` doc comment,
- the `@todo` items in the doc comments (what is still to be documented),
- procedures whose doc is a title only.
docs/Makefile runs it before FORD (ford/pages/doc_status.md, not in git). With --check the
exit code is 1 if anything is undocumented (for CI).

Covers what FORD documents: src/ without extras/sediment, and python/*.F90.
"""
import re, sys
from pathlib import Path

args = [a for a in sys.argv[1:] if not a.startswith('--')]
ROOT = Path(args[0] if args else Path(__file__).resolve().parent.parent)
files = [p for p in sorted((ROOT/'src').rglob('*.F90')) if 'extras/sediment' not in str(p)]
files += sorted((ROOT/'python').glob('*.F90'))

PROC = re.compile(r'^\s*(?:(?:pure|elemental|recursive|impure|module|integer|logical|character(?:\([^)]*\))?|real(?:\([^)]*\))?|double\s+precision|type\s*\([^)]*\)|complex(?:\([^)]*\))?)\s+)*(subroutine|function)\s+(\w+)\s*(\(([^)]*)\))?(.*)$', re.I)
MOD = re.compile(r'^\s*module\s+(?!procedure\b)(\w+)\s*$', re.I)
END = re.compile(r'^\s*end\s*(subroutine|function|module|interface)?\b', re.I)
IFACE = re.compile(r'^\s*(abstract\s+)?interface\b', re.I)
ENDIFACE = re.compile(r'^\s*end\s*interface\b', re.I)

def strip(l):
    return l.rstrip('\n')

results = []
for f in files:
    lines = [strip(l) for l in f.read_text(errors='replace').splitlines()]
    n = len(lines)
    i = 0
    in_iface = 0
    stack = []
    while i < n:
        l = lines[i]
        code = l.split('!')[0] if not l.lstrip().startswith('!') else ''
        if l.lstrip().startswith('#') or not code.strip():
            i += 1; continue
        if IFACE.match(code):
            in_iface += 1; i += 1; continue
        if ENDIFACE.match(code):
            in_iface -= 1; i += 1; continue
        if in_iface:
            i += 1; continue
        m = MOD.match(code)
        pm = PROC.match(code) if not re.match(r'^\s*end\b', code, re.I) else None
        if m or pm:
            # join continuation lines
            stmt = code; j = i
            while stmt.rstrip().endswith('&'):
                j += 1; stmt = stmt.rstrip()[:-1] + ' ' + lines[j].split('!')[0].lstrip().lstrip('&')
            # doc: next non-blank line starting with !! ; or predoc !> above
            k = j + 1
            while k < n and not lines[k].strip(): k += 1
            doc = []
            while k < n and lines[k].lstrip().startswith('!!'):
                doc.append(lines[k].lstrip()[2:].strip()); k += 1
            pre = i > 0 and lines[i-1].lstrip().startswith('!>')
            has = bool([d for d in doc if d]) or pre
            if m:
                results.append(dict(file=str(f.relative_to(ROOT)), kind='module', name=m.group(1), line=i+1, doc=has, ndoc=len([d for d in doc if d]), args=[]))
                i = j + 1; continue
            pm = PROC.match(stmt)
            kind, name, args = pm.group(1).lower(), pm.group(2), pm.group(4) or ''
            args = [a.strip().lower() for a in args.split(',') if a.strip()]
            rest = pm.group(5) or ''
            rm = re.search(r'result\s*\(\s*(\w+)\s*\)', rest, re.I)
            # scan declarations of the procedure body until contains/end of this procedure
            undoc = []; found = set()
            k2 = j + 1
            depth = 0
            while k2 < n:
                c = lines[k2]
                cc = c.split('!')[0]
                if IFACE.match(cc):
                    depth += 1; k2 += 1; continue
                if ENDIFACE.match(cc):
                    depth -= 1; k2 += 1; continue
                if depth:
                    pm2 = PROC.match(cc)
                    if pm2 and pm2.group(2).lower() in args and depth == 1:
                        x = pm2.group(2).lower(); found.add(x)
                        kk = k2 + 1
                        while lines[kk - 1].split('!')[0].rstrip().endswith('&'): kk += 1
                        if not (kk < n and lines[kk].lstrip().startswith('!!')): undoc.append(x)
                    k2 += 1; continue
                if re.match(r'^\s*(contains|end\s*(subroutine|function)\b|end\s*$)', cc, re.I):
                    break
                if '::' in cc:
                    decl = cc.split('::', 1)[1]
                    # names: strip dims/initialisers
                    decl = re.sub(r'\([^()]*\)', '', re.sub(r'\([^()]*\)', '', decl))
                    names = [re.split(r'[=\s]', x.strip())[0].lower() for x in decl.split(',') if x.strip()]
                    hit = [x for x in names if x in args]
                    if hit:
                        trailing = '!!' in c
                        nextdoc = k2 + 1 < n and lines[k2+1].lstrip().startswith('!!') and lines[k2+1].lstrip()[2:].strip() != ''
                        for x in hit:
                            found.add(x)
                            if not (trailing or nextdoc): undoc.append(x)
                k2 += 1
            missing_decl = [a for a in args if a not in found and a != '*']
            results.append(dict(file=str(f.relative_to(ROOT)), kind=kind, name=name, line=i+1, doc=has,
                                ndoc=len([d for d in doc if d]), args=args, undoc_args=undoc, nodecl=missing_decl))
            i = j + 1; continue
        i += 1

# @todo blocks: (file, line, procedure/module name, text)
todos = []
for f in files:
    lines = f.read_text(errors='replace').splitlines()
    owner = ''
    for i, l in enumerate(lines):
        m = MOD.match(l.split('!')[0]) or PROC.match(l.split('!')[0])
        if m and not re.match(r'^\s*end\b', l, re.I):
            owner = m.group(2) if m.re is PROC else m.group(1)
        if l.strip().startswith('!!') and l.strip()[2:].strip().lower().startswith('@todo'):
            text = []
            k = i + 1
            while k < len(lines) and lines[k].strip().startswith('!!'):
                t = lines[k].strip()[2:].strip()
                if t.lower().startswith('@endtodo') or not t:
                    break
                text.append(t); k += 1
            todos.append((str(f.relative_to(ROOT)), i + 1, owner, ' '.join(text)))

missing = [x for x in results if not x['doc'] or x.get('undoc_args') or x.get('nodecl')]
titles = [x for x in results if x['kind'] != 'module' and x['doc'] and x['ndoc'] == 1]

out = ["title: Documentation to do", "", "# Documentation to do", "",
       "Generated from the code by `tools/doc_status.py` when the documentation is built.",
       f"{len(results)} modules and procedures are checked.", ""]
# per file: what needs work, linked to FORD's source file page
from collections import OrderedDict
byfile = OrderedDict()
def entry(f):
    return byfile.setdefault(f, dict(missing=0, todo=0, title=0))
for x in missing: entry(x['file'])['missing'] += 1
for f, *_ in todos: entry(f)['todo'] += 1
for x in titles: entry(x['file'])['title'] += 1
out += [f"## Files that need work ({len(byfile)})", "",
        "Number of items per file; the sections below list them.", "",
        "| File | Not documented | To be completed | Title only |",
        "|------|---------------:|----------------:|-----------:|"]
for f in sorted(byfile, key=lambda f: (-sum(byfile[f].values()), f)):
    e = byfile[f]
    link = f"[`{f}`](../sourcefile/{Path(f).name.lower()}.html)"
    out.append(f"| {link} | {e['missing'] or ''} | {e['todo'] or ''} | {e['title'] or ''} |")
out += ["", "## Not documented", ""]
if missing:
    for x in missing:
        if not x['doc']:
            what = 'no documentation'
        else:
            what = '; '.join(w for w in (
                'arguments ' + ', '.join(f"`{a}`" for a in x['undoc_args']) if x['undoc_args'] else '',
                'arguments without declaration ' + ', '.join(f"`{a}`" for a in x['nodecl']) if x['nodecl'] else '')
                if w)
        out.append(f"- `{x['file']}` line {x['line']}, {x['kind']} `{x['name']}`: {what}")
else:
    out.append("Every module, procedure and dummy argument has a doc comment.")
out += ["", f"## To be completed ({len(todos)})", "",
        "The `@todo` notes in the doc comments: what is still missing.", ""]
for f, line, owner, text in todos:
    out.append(f"- `{f}` line {line}, `{owner}`: {text}")
out += ["", f"## Title only ({len(titles)})", "",
        "Procedures documented with a one-line title and no description.", ""]
for x in titles:
    out.append(f"- `{x['file']}` line {x['line']}, `{x['name']}`")
print('\n'.join(out))
if '--check' in sys.argv and missing:
    sys.exit(1)
