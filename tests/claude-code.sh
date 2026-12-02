#!/usr/bin/env bash
# Compatibility entry point for the selected-agent suite.
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/agent.sh" claude-code
