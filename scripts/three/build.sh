#!/bin/zsh
# Rebuilds site/vendor/three.js: only the parts of three.js the website uses, in one file.
# Needs Node. Works in a temporary folder and changes nothing else.
set -e; here=${0:A:h}; site=$here/../../site/vendor; tmp=$(mktemp -d); cp $here/entry.js $tmp; cd $tmp
npm init -y >/dev/null; npm i --silent three@0.188.0 esbuild@0.28.2
npx esbuild entry.js --bundle --format=esm --minify --legal-comments=none --outfile=$site/three.js
cp node_modules/three/LICENSE $site/three-LICENSE.txt; rm -rf $tmp
