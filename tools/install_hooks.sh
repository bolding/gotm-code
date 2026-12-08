#!/bin/bash
# Install GOTM's git hooks (tools/hooks) into this repository: a link per hook, so that
# they stay up to date with the checkout. Currently: pre-push (configuration format check,
# see tools/hooks/pre-push). Remove with: rm "$(git rev-parse --git-common-dir)/hooks/pre-push"
set -eu
top=$(git rev-parse --show-toplevel)
hooks=$(git rev-parse --path-format=absolute --git-common-dir)/hooks
mkdir -p "$hooks"
for h in "$top"/tools/hooks/*; do
  name=$(basename "$h")
  if [ -e "$hooks/$name" ] && [ ! -L "$hooks/$name" ]; then
    echo "$hooks/$name exists and is not a link: left alone"
    continue
  fi
  ln -sf "$h" "$hooks/$name"
  echo "installed $name -> $h"
done
