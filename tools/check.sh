#!/usr/bin/env bash
# `check`: no rule of SAFETY.md is broken, and the rule check still catches every slip it should. The half in Safari is tried
# against a pretend one, the install with pretend commands. Needs no Mac; needs GNU grep and sed (Linux), and Node.
cd "$(dirname "$0")/.." && mkdir -p app/Icons && tools/check-rules.sh && node tests/extension-test.mjs && tests/install-test.sh && tools/check-rules-test.sh
