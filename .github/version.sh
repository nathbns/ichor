#!/bin/sh
# Writes the version in the four files that tell it: sh .github/version.sh 1.2.3
# With no number, only checks that they agree, and prints it.
set -eu
cd "$(dirname "$0")/.."
stop() { echo "::error file=$1::$2" >&2; exit 1; }
one='[0-9]+\.[0-9]+\.[0-9]+'

if [ $# -gt 0 ]; then
    echo "$1" | grep -Eqx "$one" || stop app/main.blood "$1 is not a version"
    V=$1 perl -pi -e 's/^(pub const VERSION: str = ")[^"]*(")/$1$ENV{V}$2/' app/main.blood
    V=$1 perl -pi -e 's/^(    version: ")[^"]*(")/$1$ENV{V}$2/' app/package.blood tools/package.blood
    V=$1 perl -pi -e 's/(<span class="version">)[^<]*(<)/$1$ENV{V}$2/' docs/index.html
fi

v=$(sed -n 's/^pub const VERSION: str = "\(.*\)"$/\1/p' app/main.blood)
echo "$v" | grep -Eqx "$one" || stop app/main.blood "no version was found"
[ $# -eq 0 ] || [ "$v" = "$1" ] || stop app/main.blood "the version could not be written"
says() { grep -qF "$2" "$1" || stop "$1" "it does not say $v, as app/main.blood does"; }
says app/package.blood "version: \"$v\""
says tools/package.blood "version: \"$v\""
says docs/index.html "<span class=\"version\">$v</span>"
echo "$v"
