#!/bin/bash
# Bou die beheerpaneel vir die sender-argitekture. Loop ná elke verandering
# aan main.go en commit bin/ saam: die installer bou nie self nie (geen Go op
# die sender nie). Sonder Go hier: podman run --rm -v "$PWD":/src:Z -w /src
# docker.io/library/golang:1.24 ./build.sh
set -e
cd "$(dirname "${BASH_SOURCE[0]}")"
for arch in amd64 arm64; do
    GOOS=linux GOARCH=$arch CGO_ENABLED=0 go build -trimpath -ldflags=-s -o "bin/radio-dash-$arch" .
done
