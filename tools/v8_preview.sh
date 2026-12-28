#!/usr/bin/env bash
# The GOTM 8 preview: the documentation of the branch pre-v8 of gotm-model/gotm-v8 (a
# private repository), built into DEST (docs/_build/html/v8 in the Documentation workflow,
# i.e. https://gotm.net/gotm/v8/). It is not in any navigation or search index: the only
# link is the banner of the GOTM 7 documentation, and its pages say "noindex".
#
#   tools/v8_preview.sh DEST
#
# Needs the read-only deploy keys of gotm-v8 and externals in GOTM_V8_KEY and
# GOTM_EXTERNALS_KEY (secrets of gotm-model/gotm); without them it does nothing.
# The add-ons' pages and chapters (docs/Makefile: the externals repository's
# tools/addon_docs.py) fetch the add-ons from https://github.com/gotm-model/<name>; while
# they are private, GOTM_ADDON_KEYS (a secret too) holds a read-only deploy key for each
# (see below). Without it the preview is built without them.
set -euo pipefail
dest=$(realpath -m "$1")
if [ -z "${GOTM_V8_KEY:-}" ] || [ -z "${GOTM_EXTERNALS_KEY:-}" ]; then
  echo "no deploy keys: no GOTM 8 preview"
  exit 0
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' "$GOTM_V8_KEY" > "$work/v8.key"
printf '%s\n' "$GOTM_EXTERNALS_KEY" > "$work/ext.key"
chmod 600 "$work"/*.key
ssh_cmd() { echo "ssh -i $work/$1 -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"; }

GIT_SSH_COMMAND=$(ssh_cmd v8.key) git clone -q --branch pre-v8 git@github.com:gotm-model/gotm-v8.git "$work/v8"
git -C "$work/v8" fetch -q --no-recurse-submodules https://github.com/gotm-model/gotm.git 'refs/tags/v*:refs/tags/v*' || true
# the externals pin: set(GOTM_EXTERNALS_COMMIT <sha>), else a literal GIT_TAG <sha>
pin=$(sed -n 's/^ *set(GOTM_EXTERNALS_COMMIT *\([0-9a-f]\{7,\}\).*/\1/p' "$work/v8/CMakeLists.txt" | head -1)
if [ -z "$pin" ]; then
  pin=$(grep -A2 'FetchContent_Declare.externals' "$work/v8/CMakeLists.txt" | sed -n 's/.*GIT_TAG *\([0-9a-f]\{7,\}\).*/\1/p' | head -1)
fi
if [ -z "$pin" ]; then
  echo "v8_preview.sh: no externals pin found in pre-v8's CMakeLists.txt" >&2
  exit 1
fi
GIT_SSH_COMMAND=$(ssh_cmd ext.key) git clone -q git@github.com:gotm-model/externals.git "$work/v8/docs/_externals"
git -C "$work/v8/docs/_externals" checkout -q "$pin"

export GIT_TERMINAL_PROMPT=0        # never wait for a password
# The private add-ons: one read-only deploy key each, all in GOTM_ADDON_KEYS as blocks
# "### <repository>" followed by the private key. https://github.com/gotm-model/<repository>
# is then cloned over ssh with that key (an ssh host alias per add-on).
if [ -n "${GOTM_ADDON_KEYS:-}" ]; then
  export GIT_CONFIG_GLOBAL="$work/gitconfig"
  : > "$work/ssh_config"
  printf '%s\n' "$GOTM_ADDON_KEYS" | awk -v dir="$work" '
    /^### /{name=$2; file=dir "/addon-" name ".key"; print name > (dir "/addons.txt"); next}
    name{print > file}'
  while read -r r; do
    chmod 600 "$work/addon-$r.key"
    printf 'Host gotm-addon-%s\n  HostName github.com\n  User git\n  IdentityFile %s\n  IdentitiesOnly yes\n  StrictHostKeyChecking accept-new\n' \
      "$r" "$work/addon-$r.key" >> "$work/ssh_config"
    git config --file "$GIT_CONFIG_GLOBAL" \
      url."gotm-addon-$r:gotm-model/$r".insteadOf "https://github.com/gotm-model/$r"
  done < "$work/addons.txt"
  export GIT_SSH_COMMAND="ssh -F $work/ssh_config"
  while read -r r; do
    if out=$(git ls-remote "https://github.com/gotm-model/$r.git" HEAD 2>&1); then
      echo "add-on keys: can read gotm-model/$r"
    else
      echo "add-on keys: cannot read gotm-model/$r: $(echo "$out" | tail -1)"
    fi
  done < "$work/addons.txt"
else
  echo "no GOTM_ADDON_KEYS: the private add-ons are left out of the GOTM 8 preview"
fi
make -C "$work/v8/docs" html
rm -rf "$dest"
mv "$work/v8/docs/_build/html" "$dest"

commit=$(git -C "$work/v8" rev-parse --short=8 HEAD)
python3 - "$dest" "$commit" <<'EOF'
import re, sys
from pathlib import Path
dest, commit = Path(sys.argv[1]), sys.argv[2]
text = (f'<strong>Work in progress &ndash; do not use.</strong> Preview of GOTM 8 (branch pre-v8, '
        f'<code>{commit}</code>): in development, not released, changes without notice. Please do not use '
        'it for your work and do not open issues against it. Use the released GOTM '
        '(<a href="https://github.com/gotm-model/gotm/releases">releases</a>, currently 6.0.8).')
banner = ('<div style="background:#f0a000;color:#000;text-align:center;padding:0.4rem;'
          f'font-size:0.9rem">{text}</div>')
for f in dest.rglob("*.html"):
    s = f.read_text(errors="replace")
    s = s.replace("<head>", '<head>\n<meta name="robots" content="noindex, nofollow">', 1)
    # the title (html_title, "GOTM <version of CMakeLists.txt>") in the tab and the left column
    s = re.sub(r'(<title>[^<]*?|<div class="brand">|<span class="sidebar-brand-text">)GOTM [0-9.]+',
               r'\g<1>GOTM 8 (preview)', s)
    s, n = re.subn(r'(<aside class="announcement-content">).*?(</aside>)', rf'\g<1>{text}\g<2>', s, count=1, flags=re.S)
    if not n:
        s = re.sub(r"(<body[^>]*>)", rf"\g<1>{banner}", s, count=1)
    f.write_text(s)
EOF
echo "GOTM 8 preview ($commit) in $dest"
