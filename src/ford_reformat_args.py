#!/usr/bin/env python3
"""
Reformat FORD argument documentation from inline !! comments to
the canonical next-line format, and split multi-variable declarations
into individual ones.

Transforms:
    integer, intent(in) :: nlev !! Number of vertical layers

Into:
    integer, intent(in) :: nlev
        !! Number of vertical layers

And for multi-variable declarations with per-variable descriptions:
    REALTYPE, intent(in) :: sst,airt !! `sst`: Sea surface temp; `airt`: Air temp

Into:
    REALTYPE, intent(in) :: sst
        !! Sea surface temperature (degC)
    REALTYPE, intent(in) :: airt
        !! Air temperature (degC)

Also adds a "! Arguments" section comment before the first argument block
in each subroutine/function.
"""

import re
import sys
from pathlib import Path

INTENT_RE  = re.compile(r'intent\s*\(', re.IGNORECASE)
IMPLICIT_RE = re.compile(r'^\s*IMPLICIT\s+NONE\s*$', re.IGNORECASE)
SUB_RE     = re.compile(r'^\s*(subroutine|function|program)\s+\w+', re.IGNORECASE)
END_SUB_RE = re.compile(r'^\s*end\s+(subroutine|function|program)\b', re.IGNORECASE)
MODULE_RE  = re.compile(r'^\s*module\s+\w+', re.IGNORECASE)


# ── helpers ──────────────────────────────────────────────────────────────────

def declaration_indent(line):
    """Return leading whitespace of a line as a string."""
    return ' ' * (len(line) - len(line.lstrip()))


def doc_indent(decl_indent):
    """Indentation for the !! line: 3 extra spaces beyond the declaration."""
    return decl_indent + '   '


def split_rhs_tokens(rhs):
    """
    Split the RHS of a :: declaration on commas, respecting parentheses.
    Returns list of raw tokens, e.g. ['NN(0:nlev)', 'SS(0:nlev)'].
    """
    tokens = []
    depth = 0
    current = []
    for ch in rhs:
        if ch == '(':
            depth += 1
            current.append(ch)
        elif ch == ')':
            depth -= 1
            current.append(ch)
        elif ch == ',' and depth == 0:
            tok = ''.join(current).strip()
            if tok:
                tokens.append(tok)
            current = []
        else:
            current.append(ch)
    tok = ''.join(current).strip()
    if tok:
        tokens.append(tok)
    return tokens


def base_name(token):
    """Strip array dimensions / initialiser from a variable token."""
    return re.sub(r'\s*[=(].*', '', token).strip()


def parse_per_var_desc(text):
    """
    Parse compound per-variable descriptions of the form:
        `var1`: description; `var2`: description; ...
    Returns list of (varname, description) or None if not in that format.
    """
    # Must start with a backtick-quoted variable name
    if not re.match(r'\s*`\w+`\s*:', text):
        return None
    entries = re.findall(r'`(\w+)`\s*:\s*([^;`]+?)(?=\s*;|\s*`\w+`\s*:|\s*$)', text)
    if not entries:
        return None
    return [(name.strip(), desc.strip()) for name, desc in entries]


def parse_intent(line):
    """Return (type_attrs, rhs, inline_doc, raw_indent) or None if no match."""
    stripped = line.rstrip()

    if not INTENT_RE.search(stripped):
        return None

    # Find the !! marker (must not be inside a string or at line start)
    # Look for the last '!!' that follows a :: or the declaration body
    m = re.match(r'^(\s*)(.*?::\s*.+?)\s{1,}!!\s*(.*?)\s*$', stripped)
    if not m:
        return None

    raw_indent  = m.group(1)
    decl_body   = m.group(2).rstrip()
    inline_doc  = m.group(3).strip()

    return raw_indent, decl_body, inline_doc


# ── declaration transformation ────────────────────────────────────────────────

def transform_declaration(line):
    """
    Convert one intent() line with an inline !! doc to next-line format,
    splitting multi-variable declarations when per-variable descriptions exist.

    Returns a list of output lines.
    """
    parsed = parse_intent(line)
    if parsed is None:
        return [line]

    raw_indent, decl_body, inline_doc = parsed
    d_indent = raw_indent            # declaration indentation
    c_indent = doc_indent(d_indent)  # !! comment indentation

    # Find :: separator in decl_body
    dc_match = re.search(r'::', decl_body)
    if not dc_match:
        # No :: – unusual, just move doc to next line
        return [decl_body + '\n', f'{c_indent}!! {inline_doc}\n']

    type_attrs = decl_body[:dc_match.start()].rstrip()
    rhs        = decl_body[dc_match.end():].strip()

    # Try to split multi-variable declarations
    tokens = split_rhs_tokens(rhs)

    if len(tokens) > 1:
        per_var = parse_per_var_desc(inline_doc)
        if per_var:
            # Build name→description mapping
            desc_map = {name.lower(): desc for name, desc in per_var}
            result = []
            for tok in tokens:
                bname = base_name(tok).lower()
                desc  = desc_map.get(bname, f'TODO: describe `{bname}`')
                result.append(f'{d_indent}{type_attrs} :: {tok}\n')
                result.append(f'{c_indent}!! {desc}\n')
            return result

        # Combined description (not per-variable) – keep together, move doc down
        return [
            f'{d_indent}{type_attrs} :: {rhs}\n',
            f'{c_indent}!! {inline_doc}\n',
        ]

    # Single variable: just move doc to next line
    return [
        f'{d_indent}{type_attrs} :: {rhs}\n',
        f'{c_indent}!! {inline_doc}\n',
    ]


# ── file-level processing ─────────────────────────────────────────────────────

def convert_file(content):
    lines = content.splitlines(keepends=True)
    output = []
    i = 0

    in_subprogram = False         # inside subroutine/function/program
    args_header_added = False     # have we added "! Arguments" yet?
    prev_was_intent = False       # was the previous meaningful line an intent decl?

    while i < len(lines):
        line  = lines[i]
        stripped = line.rstrip()

        # ── track subroutine / function scope ────────────────────────────
        if SUB_RE.match(stripped):
            in_subprogram      = True
            args_header_added  = False
            prev_was_intent    = False
            output.append(line)
            i += 1
            continue

        if END_SUB_RE.match(stripped):
            in_subprogram     = False
            args_header_added = False
            prev_was_intent   = False
            output.append(line)
            i += 1
            continue

        # ── transform intent() declarations with inline !! docs ───────────
        if INTENT_RE.search(stripped) and '!!' in stripped:
            # Add "! Arguments" section header on transition into arg block
            if in_subprogram and not args_header_added and not prev_was_intent:
                d_ind = declaration_indent(line)
                output.append(f'{d_ind}! Arguments\n')
                args_header_added = True

            transformed = transform_declaration(line)
            output.extend(transformed)
            prev_was_intent = True
            i += 1
            continue

        # ── intent() declaration WITHOUT inline doc (shouldn't happen, but safe) ──
        if INTENT_RE.search(stripped) and '!!' not in stripped:
            if in_subprogram and not args_header_added and not prev_was_intent:
                d_ind = declaration_indent(line)
                output.append(f'{d_ind}! Arguments\n')
                args_header_added = True
            prev_was_intent = True
            output.append(line)
            i += 1
            continue

        # ── everything else ───────────────────────────────────────────────
        # Only reset prev_was_intent on non-blank, non-comment lines
        if stripped and not stripped.startswith('!'):
            prev_was_intent = False

        output.append(line)
        i += 1

    return ''.join(output)


def process_file(filepath):
    path = Path(filepath)
    content = path.read_text(encoding='utf-8', errors='replace')

    # Quick check: any intent() + inline !!?
    if 'intent(' not in content.lower():
        return False

    new_content = convert_file(content)
    if new_content != content:
        path.write_text(new_content, encoding='utf-8')
        return True
    return False


if __name__ == '__main__':
    if len(sys.argv) < 2:
        base  = Path(__file__).parent
        files = list(base.rglob('*.F90'))
    else:
        files = []
        for pattern in sys.argv[1:]:
            files.extend(Path('.').glob(pattern))

    changed = 0
    for f in sorted(files):
        try:
            if process_file(f):
                print(f'  reformatted: {f}')
                changed += 1
            else:
                print(f'  skipped:     {f}')
        except Exception as e:
            print(f'  ERROR {f}: {e}', file=sys.stderr)
            import traceback; traceback.print_exc()

    print(f'\nDone. {changed}/{len(files)} files reformatted.')
