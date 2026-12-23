#!/usr/bin/env bash
# `check`: no rule of SAFETY.md is broken, and the rule check still catches every slip it should. Needs no Mac; needs GNU grep and sed (Linux).
cd "$(dirname "$0")/.." && mkdir -p app/Icons && tools/check-rules.sh && tools/check-rules-test.sh
