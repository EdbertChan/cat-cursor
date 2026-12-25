#!/bin/zsh
# Compiles the promo renderer to the given path.
cd "$(dirname "$0")/../Sources" && swiftc -O -wmo -o "$1" Style.swift Pose.swift Rig.swift Renderer.swift Effects.swift Still.swift Follower.swift ../promo/main.swift
