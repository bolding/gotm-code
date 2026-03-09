#!/usr/bin/env python3
"""
Apply FORD-style formatting polish to GOTM Fortran source files:

  1. Blank line after the opening !! doc blob, before `use` statements.
  2. Blank line BEFORE `IMPLICIT NONE`.
  3. Blank line AFTER  `IMPLICIT NONE`.
  4. A `!----...` separator line between the last declaration and the
     first executable statement.

The separator length matches the standard GOTM 72-char style.
"""

import re
import sys
from pathlib import Path

# ── regex helpers ────────────────────────────────────────────────────────────

USE_RE      = re.compile(r'^\s*use\b', re.IGNORECASE)
IMPLICIT_RE = re.compile(r'^\s*implicit\s+none\b', re.IGNORECASE)
FORD_DOC_RE = re.compile(r'^\s*!!')
COMMENT_RE  = re.compile(r'^\s*!')
BLANK_RE    = re.compile(r'^\s*$')
PREPROC_RE  = re.compile(r'^\s*#')
COLCOLON_RE = re.compile(r'::')   # declaration separator

# Sub/function scope open/close
SCOPE_OPEN  = re.compile(
    r'^\s*(subroutine|function|program|module\s+procedure)\s+\w+',
    re.IGNORECASE)
SCOPE_CLOSE = re.compile(
    r'^\s*end\s*(subroutine|function|program|module\s+procedure)\b',
    re.IGNORECASE)
MODULE_RE   = re.compile(r'^\s*module\b(?!\s+procedure)', re.IGNORECASE)

# Declaration-line patterns (non-executable)
DECL_TYPE_RE = re.compile(
    r'^\s*(?:'
    r'integer|real|realtype|character|logical|complex|double\s+precision'
    r'|type\s*\(|class\s*\('
    r'|dimension\b|allocatable\b|target\b|pointer\b|save\b'
    r'|parameter\b|data\b|include\b|common\b|equivalence\b'
    r'|public\b|private\b|protected\b|external\b|intrinsic\b'
    r'|interface\b|end\s+interface\b|procedure\b|abstract\b'
    r'|contains\b'
    r')',
    re.IGNORECASE,
)

# Clearly-executable statement starters
EXEC_RE = re.compile(
    r'^\s*(?:'
    r'call\b'
    r'|do\b'
    r'|if\s*\('
    r'|else\b|elseif\b|else\s+if\b'
    r'|end\s*if\b|end\s*do\b|end\s*select\b|end\s*where\b|end\s*forall\b'
    r'|select\b'
    r'|write\s*\(|read\s*\(|print\b'
    r'|open\s*\(|close\s*\(|rewind\s*\(|flush\s*\('
    r'|return\b|stop\b|cycle\b|exit\b|continue\b'
    r'|go\s*to\b|goto\b'
    r'|allocate\s*\(|deallocate\s*\(|nullify\s*\('
    r'|where\b|forall\b|associate\b'
    r'|[a-zA-Z_]\w*\s*(?:\(.*\)\s*)?='   # assignment
    r')',
    re.IGNORECASE,
)

SEPARATOR = '!------------------------------------------------------------------------\n'


def is_declaration(line):
    s = line.rstrip()
    if BLANK_RE.match(s) or COMMENT_RE.match(s) or PREPROC_RE.match(s):
        return True
    if COLCOLON_RE.search(s):          # has :: → declaration
        return True
    if DECL_TYPE_RE.match(s):
        return True
    return False


def is_executable(line):
    s = line.rstrip()
    if BLANK_RE.match(s) or COMMENT_RE.match(s) or PREPROC_RE.match(s):
        return False
    return bool(EXEC_RE.match(s))


# ── core transformer ─────────────────────────────────────────────────────────

def convert(lines):
    """Return transformed list of lines."""
    out = []
    n   = len(lines)

    # Phase flags
    in_scope         = False   # inside subroutine / function / program
    past_implicit    = False   # seen IMPLICIT NONE in current scope
    separator_done   = False   # already inserted the !--- separator
    in_doc_blob      = False   # currently inside the opening !! block
    doc_blob_done    = False   # finished the opening !! block

    i = 0
    while i < n:
        raw     = lines[i]
        stripped = raw.rstrip()

        # ── track scope ──────────────────────────────────────────────────
        if SCOPE_OPEN.match(stripped):
            in_scope       = True
            past_implicit  = False
            separator_done = False
            in_doc_blob    = False
            doc_blob_done  = False
            out.append(raw)
            i += 1
            continue

        if SCOPE_CLOSE.match(stripped):
            in_scope      = False
            past_implicit = False
            separator_done = False
            in_doc_blob   = False
            doc_blob_done = False
            out.append(raw)
            i += 1
            continue

        # ── opening !! doc blob: ends when a non-!! non-blank line appears ──
        if in_scope and not doc_blob_done:
            if FORD_DOC_RE.match(stripped):
                in_doc_blob = True
                out.append(raw)
                i += 1
                continue

            if in_doc_blob:
                # First non-!! line after the doc blob
                doc_blob_done = True
                # Ensure exactly one blank line here before use/implicit
                if not BLANK_RE.match(stripped):
                    out.append('\n')
                # fall through to handle this line normally
            # else: haven't started a doc blob yet – fall through

        # ── IMPLICIT NONE: blank line before and after ───────────────────
        if IMPLICIT_RE.match(stripped):
            # blank line BEFORE if the previous output line isn't blank
            if out and not BLANK_RE.match(out[-1]):
                out.append('\n')
            out.append(raw)
            # blank line AFTER if next line isn't blank
            if i + 1 < n and not BLANK_RE.match(lines[i + 1]):
                out.append('\n')
            past_implicit  = True
            separator_done = False
            i += 1
            continue

        # ── separator between declarations and executable code ────────────
        if in_scope and past_implicit and not separator_done:
            if is_executable(stripped):
                # Remove trailing blank lines from output, then add separator
                while out and BLANK_RE.match(out[-1]):
                    out.pop()
                out.append('\n')
                out.append(SEPARATOR)
                separator_done = True
                # fall through to append the executable line itself

        out.append(raw)
        i += 1

    return out


def process_file(path):
    path   = Path(path)
    text   = path.read_text(encoding='utf-8', errors='replace')
    lines  = text.splitlines(keepends=True)
    result = convert(lines)
    new    = ''.join(result)
    if new != text:
        path.write_text(new, encoding='utf-8')
        return True
    return False


if __name__ == '__main__':
    if len(sys.argv) < 2:
        base  = Path(__file__).parent
        files = list(base.rglob('*.F90'))
    else:
        files = []
        for pat in sys.argv[1:]:
            files.extend(Path('.').glob(pat))

    changed = 0
    for f in sorted(files):
        try:
            if process_file(f):
                print(f'  polished: {f}')
                changed += 1
            else:
                print(f'  skipped:  {f}')
        except Exception as e:
            print(f'  ERROR {f}: {e}', file=sys.stderr)
            import traceback; traceback.print_exc()

    print(f'\nDone. {changed}/{len(files)} files polished.')
