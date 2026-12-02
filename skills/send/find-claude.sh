#!/usr/bin/env bash
# Prints the claude binary to run: the one on PATH, else the installer's location
# ~/.local/bin/claude. A background session's shell has no ~/.local/bin on its PATH.
# With neither it still prints the installer's path, so a caller's run fails there.
command -v claude || echo "$HOME/.local/bin/claude"
