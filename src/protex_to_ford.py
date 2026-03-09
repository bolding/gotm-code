#!/usr/bin/env python3
"""Convert protex pragmas in GOTM Fortran files to FORD documentation format.

Removes:
  - !BOP, !EOP, !BOC, !EOC markers
  - !--- separator lines
  - ! !KEYWORD: pragma section headers

Converts:
  - ! !MODULE/ROUTINE/IROUTINE: title  -> !! title  (after declaration)
  - ! !DESCRIPTION: content            -> !! content (after declaration)
  - ! !INPUT/OUTPUT PARAMETERS: with preceding ! comments -> inline !! trailing comments
  - ! !REVISION HISTORY:               -> ## Authors section in FORD doc

Keeps as-is:
  - Actual Fortran code lines
  - Copyright comments
  - Regular ! inline code comments
"""

import re
import sys
from pathlib import Path


PRAGMA_RE = re.compile(
    r'^! !(MODULE|ROUTINE|IROUTINE|INTERFACE|DESCRIPTION|USES|'
    r'INPUT[/ ]*OUTPUT PARAMETERS|INPUT PARAMETERS|OUTPUT PARAMETERS|LOCAL VARIABLES|'
    r'DEFINED PARAMETERS|LOCAL PARAMETERS|REVISION HISTORY|'
    r'PUBLIC MEMBER FUNCTIONS|PUBLIC DATA MEMBERS|RETURN VALUE):(.*)',
    re.IGNORECASE
)

SEPARATOR_RE = re.compile(r'^!-{10,}\s*$')


def clean_latex(text):
    """Convert common LaTeX markup to plain text/Markdown for FORD."""
    # Remove \label{...}
    text = re.sub(r'\\label\{[^}]*\}', '', text)
    # \cite{...} -> [@...]
    text = re.sub(r'\\cite\{([^}]*)\}', r'[@\1]', text)
    # {\tt text} -> `text`
    text = re.sub(r'\{\\tt\s+([^}]*?)\}', r'`\1`', text)
    # {\em text} -> *text*
    text = re.sub(r'\{\\em\s+([^}]*?)\}', r'*\1*', text)
    # \vspace{...} -> remove
    text = re.sub(r'\\vspace\{[^}]*\}', '', text)
    # \pageref{...} -> remove
    text = re.sub(r'\\pageref\{[^}]*\}', '', text)
    # \ref{...} -> label text
    text = re.sub(r'\\ref\{([^}]*)\}', r'\1', text)
    # \eq{...} -> Eq. (...)
    text = re.sub(r'\\eq\{([^}]*)\}', r'Eq. (\1)', text)
    # \sect{...} -> Sec. ...
    text = re.sub(r'\\sect\{([^}]*)\}', r'Sec. \1', text)
    # \point -> period
    text = re.sub(r'\\point\b', '.', text)
    # \comma -> comma
    text = re.sub(r'\\comma\b', ',', text)
    # \mean{...} -> <...>
    text = re.sub(r'\\mean\{([^}]*)\}', r'<\1>', text)
    # \frstder{x} -> d/dx
    text = re.sub(r'\\frstder\{([^}]*)\}', r'd/d\1', text)
    # \partder{f}{x} -> df/dx
    text = re.sub(r'\\partder\{([^}]*)\}\{([^}]*)\}', r'd\1/d\2', text)
    # \ldots -> ...
    text = text.replace(r'\ldots', '...')
    # \_ -> _ (LaTeX escaped underscore to plain underscore)
    text = text.replace(r'\_', '_')
    # \  (backslash-space) -> space
    text = re.sub(r'\\ ', ' ', text)
    # \tt, \em, \bf without braces (residual) -> remove
    text = re.sub(r'\\(tt|em|bf|rm)\b', '', text)
    # `text' (LaTeX style quotes) -> "text"
    text = re.sub(r"`([^']*)'", r'"\1"', text)
    return text.strip()


def get_comment_text(line):
    """Extract text from a ! comment line. Returns None if not a comment."""
    s = line.rstrip()
    if s == '!':
        return ''
    if s.startswith('!  '):   # two spaces
        return s[3:]
    if s.startswith('! '):    # one space
        return s[2:]
    if s.startswith('!'):     # no space (pragmas etc.)
        return s[1:]
    return None


def build_ford_doc(title, description, revision, indent=''):
    """Build a list of FORD !! doc comment lines."""
    lines = []

    if title:
        lines.append(f'{indent}!! {clean_latex(title)}\n')

    # Clean up description: strip leading/trailing blank lines
    desc = [clean_latex(d) if d else '' for d in description]
    while desc and desc[0] == '':
        desc.pop(0)
    while desc and desc[-1] == '':
        desc.pop()

    if desc:
        if title:
            lines.append(f'{indent}!!\n')
        for d in desc:
            if d:
                lines.append(f'{indent}!! {d}\n')
            else:
                lines.append(f'{indent}!!\n')

    # Clean up revision: strip empty entries
    rev = [r for r in revision if r.strip()]
    if rev:
        lines.append(f'{indent}!!\n')
        lines.append(f'{indent}!! ### Authors\n')
        for r in rev:
            lines.append(f'{indent}!! - {r.strip()}\n')

    return lines


def collect_bop_block(lines, start_i):
    """
    Collect and parse a BOP block.
    Returns (parsed_data, next_index).
    next_index points to the line after !EOP (or end of file).
    """
    data = {
        'title': '',
        'interface': [],       # Fortran declaration lines
        'description': [],     # description text lines
        'revision': [],        # revision/author lines
        'uses': [],            # use statements + IMPLICIT NONE
        'public': [],          # public statement lines
        'defined': [],         # defined parameter lines
        'param_sections': [],  # list of {'type', 'params': [(comments, line), ...]}
        'local_vars': [],      # local variable lines (if in BOP before EOP)
    }

    i = start_i + 1  # skip !BOP
    current_section = None
    current_param_comments = []

    while i < len(lines):
        line = lines[i]
        stripped = line.rstrip()

        if stripped == '!EOP':
            i += 1
            break

        # Blank comment line
        if stripped == '!':
            if current_section == 'description':
                data['description'].append('')
            elif current_section == 'params':
                current_param_comments = []  # reset between params
            i += 1
            continue

        # Pragma section header
        m = PRAGMA_RE.match(stripped)
        if m:
            ptype = m.group(1).upper()
            pcontent = m.group(2).strip()

            if ptype in ('MODULE', 'ROUTINE', 'IROUTINE'):
                raw = re.sub(r'\\label\{[^}]*\}', '', pcontent).strip()
                data['title'] = raw.strip(' -')
                current_section = 'title'

            elif ptype == 'INTERFACE':
                current_section = 'interface'

            elif ptype == 'DESCRIPTION':
                current_section = 'description'

            elif ptype == 'USES':
                current_section = 'uses'

            elif re.match(r'INPUT[/ ]*OUTPUT PARAMETERS|INPUT PARAMETERS|OUTPUT PARAMETERS|'
                          r'DEFINED PARAMETERS|LOCAL PARAMETERS', ptype, re.IGNORECASE):
                current_section = 'params'
                current_param_comments = []
                data['param_sections'].append({'type': ptype, 'params': []})

            elif ptype == 'REVISION HISTORY':
                current_section = 'revision'

            elif ptype == 'LOCAL VARIABLES':
                current_section = 'local_vars'

            elif ptype == 'PUBLIC MEMBER FUNCTIONS':
                current_section = 'public_funcs'

            elif ptype == 'PUBLIC DATA MEMBERS':
                current_section = 'public_data'
                current_param_comments = []

            elif ptype == 'RETURN VALUE':
                current_section = 'return_value'

            i += 1
            continue

        # Content lines
        if current_section == 'interface':
            if not stripped.startswith('!'):
                data['interface'].append(line)

        elif current_section == 'description':
            txt = get_comment_text(line)
            if txt is not None:
                data['description'].append(txt)

        elif current_section == 'revision':
            txt = get_comment_text(line)
            if txt is not None and txt.strip():
                # Skip lines that look like commented-out code or section labels
                if ('::' in txt
                        or re.match(r'\s*(integer|real|logical|character|type)\b', txt, re.IGNORECASE)
                        or re.match(r'\s*local\s+variables?\s*$', txt, re.IGNORECASE)):
                    pass
                # Detect continuation lines (highly indented = continuation of prev entry)
                elif data['revision'] and txt.startswith('  '):
                    # Join with previous revision line
                    data['revision'][-1] = data['revision'][-1].rstrip() + ' ' + txt.strip()
                else:
                    data['revision'].append(txt.strip())

        elif current_section == 'params':
            if stripped.startswith('!'):
                txt = get_comment_text(line)
                if txt is not None:
                    # Skip commented-out Fortran declarations (e.g. "!  REALTYPE :: foo")
                    if re.match(r'\s*(REALTYPE|integer|real|character|logical|complex|type\s*\()',
                                txt, re.IGNORECASE):
                        pass  # ignore commented-out code
                    else:
                        current_param_comments.append(txt)
            elif stripped:
                # Declaration line
                if data['param_sections']:
                    data['param_sections'][-1]['params'].append(
                        (list(current_param_comments), line)
                    )
                current_param_comments = []

        elif current_section == 'uses':
            if not stripped.startswith('!'):
                data['uses'].append(line)

        elif current_section == 'public_funcs':
            # Public function statements - keep as-is
            if not stripped.startswith('!'):
                data['public'].append(line)

        elif current_section == 'public_data':
            # Public data members - associate comments with declarations
            if stripped.startswith('!'):
                txt = get_comment_text(line)
                if txt is not None:
                    if txt.strip():
                        current_param_comments.append(txt.strip())
            elif stripped:
                # Declaration line - store with associated comments
                data['param_sections'].append({
                    'type': 'PUBLIC DATA MEMBERS',
                    'params': [(list(current_param_comments), line)]
                })
                current_param_comments = []

        elif current_section == 'local_vars':
            # Keep local var declarations in BOP block as-is
            if not stripped.startswith('!') and stripped:
                data['local_vars'].append(line)

        i += 1

    return data, i


def emit_bop_block(data):
    """Emit FORD-formatted lines for a parsed BOP block."""
    output = []

    # 1. Emit interface (declaration) lines
    for il in data['interface']:
        output.append(il)

    # Determine indentation from first interface line
    indent = ''
    if data['interface']:
        first = data['interface'][0]
        indent = ' ' * (len(first) - len(first.lstrip()))

    # 2. FORD doc block immediately after declaration
    ford = build_ford_doc(data['title'], data['description'], data['revision'], indent)
    output.extend(ford)

    # 3. Uses lines
    for ul in data['uses']:
        output.append(ul)

    # 4. Public statements (public ::, public function declarations)
    for pl in data['public']:
        output.append(pl)

    # 5. Parameter sections with inline !! comments
    for psec in data['param_sections']:
        for (comments, decl_line) in psec['params']:
            if comments:
                comment_text = ' '.join(c for c in comments if c.strip())
                comment_text = clean_latex(comment_text)
                output.append(f'{decl_line.rstrip()} !! {comment_text}\n')
            else:
                output.append(decl_line)

    # 6. Local vars in BOP block
    for lv in data['local_vars']:
        output.append(lv)

    return output


def convert_file(content):
    """Convert a Fortran file's protex pragmas to FORD documentation."""
    lines = content.splitlines(keepends=True)
    output = []
    i = 0

    # Track state for content between BOP blocks
    current_section = None  # for pragmas outside BOP blocks
    current_param_comments = []

    while i < len(lines):
        line = lines[i]
        stripped = line.rstrip()

        # Skip separator lines entirely
        if SEPARATOR_RE.match(stripped):
            i += 1
            continue

        # Handle BOP block
        if stripped == '!BOP':
            data, i = collect_bop_block(lines, i)
            output.extend(emit_bop_block(data))
            current_section = None
            current_param_comments = []
            continue

        # Skip BOC/EOC/orphan EOP markers
        if stripped in ('!BOC', '!EOC', '!EOP'):
            i += 1
            continue

        # Handle pragmas OUTSIDE BOP blocks
        m = PRAGMA_RE.match(stripped)
        # Implicit BOP: if we see !ROUTINE:/!MODULE:/!IROUTINE: without prior !BOP
        if m and m.group(1).upper() in ('MODULE', 'ROUTINE', 'IROUTINE'):
            # Treat this as the start of an implicit BOP block; back up to include this line
            data, i = collect_bop_block(lines, i - 1)  # i-1 so we fake a !BOP line
            output.extend(emit_bop_block(data))
            current_section = None
            current_param_comments = []
            continue

        if m:
            ptype = m.group(1).upper()
            if ptype == 'LOCAL VARIABLES':
                current_section = 'local_vars'
                current_param_comments = []
            elif ptype in ('INPUT PARAMETERS', 'OUTPUT PARAMETERS',
                           'DEFINED PARAMETERS', 'LOCAL PARAMETERS'):
                current_section = 'params_outside'
                current_param_comments = []
            else:
                current_section = None
            i += 1
            continue

        # Handle content of sections outside BOP
        if current_section == 'local_vars':
            if stripped == '!':
                # blank comment - skip
                pass
            elif stripped.startswith('!'):
                # Comment in local vars - keep as regular comment
                output.append(line)
            elif stripped:
                output.append(line)
            else:
                output.append(line)
            i += 1
            continue

        if current_section == 'params_outside':
            if stripped == '!':
                current_param_comments = []
            elif stripped.startswith('!'):
                txt = get_comment_text(line)
                if txt is not None:
                    current_param_comments.append(txt)
            elif stripped:
                if current_param_comments:
                    comment_text = ' '.join(c for c in current_param_comments if c.strip())
                    comment_text = clean_latex(comment_text)
                    output.append(f'{line.rstrip()} !! {comment_text}\n')
                else:
                    output.append(line)
                current_param_comments = []
            else:
                output.append(line)
            i += 1
            continue

        # Default: emit line as-is
        output.append(line)
        i += 1

    return ''.join(output)


def process_file(filepath):
    """Process a single Fortran file in-place."""
    path = Path(filepath)
    content = path.read_text(encoding='utf-8', errors='replace')

    # Quick check: does this file have any protex pragmas?
    markers = ('!BOP', '!EOP', '!BOC', '!EOC', '! !')
    if not any(m in content for m in markers):
        return False

    new_content = convert_file(content)

    if new_content != content:
        path.write_text(new_content, encoding='utf-8')
        return True
    return False


if __name__ == '__main__':
    import glob as glob_module

    if len(sys.argv) < 2:
        # Default: process all F90 files under src/
        base = Path(__file__).parent
        files = list(base.rglob('*.F90'))
    else:
        files = []
        for pattern in sys.argv[1:]:
            files.extend(Path('.').glob(pattern))

    changed = 0
    for f in sorted(files):
        try:
            if process_file(f):
                print(f'  converted: {f}')
                changed += 1
            else:
                print(f'  skipped:   {f}')
        except Exception as e:
            print(f'  ERROR {f}: {e}', file=sys.stderr)
            import traceback
            traceback.print_exc()

    print(f'\nDone. {changed}/{len(files)} files modified.')
