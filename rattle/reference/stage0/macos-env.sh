# SPDX-License-Identifier: Apache-2.0
# Sourced by the Stage 0 and Stage 1 Apple Silicon drivers.
if [[ $(uname -sm) != 'Darwin arm64' ]]; then
  echo "run this driver on an Apple silicon Mac" >&2
  exit 1
fi
here=$(cd "$(dirname "$0")" && pwd -P)
export ANTT=${ANTT:-"$here/../../../antt/target/release/antt"}
if [[ $ANTT != /* || ! -x $ANTT ]]; then
  echo "set ANTT to the absolute path of the release executable" >&2
  exit 1
fi
if command -v brew >/dev/null; then
  prefix=$(brew --prefix)
  export PATH="$prefix/opt/bash/bin:$prefix/opt/coreutils/libexec/gnubin:$prefix/opt/gnu-sed/libexec/gnubin:$prefix/opt/findutils/libexec/gnubin:$PATH"
fi
if ! bash -c '((BASH_VERSINFO[0] >= 5))' ||
   ! sed --version 2>/dev/null | grep -q 'GNU sed' ||
   ! find --version 2>/dev/null | grep -q 'GNU findutils' ||
   ! realpath --version 2>/dev/null | grep -q 'GNU coreutils'; then
  echo "install Stage 0 tools with brew install bash coreutils gnu-sed findutils" >&2
  exit 1
fi
