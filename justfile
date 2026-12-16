BIN := "a_cli"
SRC := "a-cli"

default:
    @just --list

build:
    v -prod -o {{BIN}} {{SRC}}/

run +args="": build
    ./{{BIN}} {{args}}

top: build
    ./{{BIN}} top

top-once: build
    ./{{BIN}} top --once

fmt:
    v fmt -w {{SRC}}/

vet:
    v vet {{SRC}}/

test:
    v test {{SRC}}/

check: vet test

build-static:
    v -prod -cc musl-gcc -cflags "-static" -o {{BIN}} {{SRC}}/

clean:
    rm -f {{BIN}} a
