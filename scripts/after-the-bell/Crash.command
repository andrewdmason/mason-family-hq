#!/bin/bash
set -eu
exec "$(dirname "$0")/Preview.command" --crash
